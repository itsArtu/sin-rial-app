import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rial_flutter/main.dart';

import 'finance_workflow_test.dart' as fixtures;

class _Headers implements HttpHeaders {
  final values = <String, Object>{};
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    values[name] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Response extends Stream<List<int>> implements HttpClientResponse {
  _Response(this.body, {this.statusCode = 200});
  final String body;
  @override
  final int statusCode;
  @override
  int get contentLength => utf8.encode(body).length;
  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream.value(utf8.encode(body)).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Request implements HttpClientRequest {
  _Request(this.response);
  final _Response response;
  @override
  final _Headers headers = _Headers();
  @override
  Future<HttpClientResponse> close() async => response;
  @override
  void write(Object? value) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Client implements HttpClient {
  _Client(this.body);
  String body;
  final urls = <Uri>[];
  _Request? readerRequest;
  @override
  Duration? connectionTimeout;
  @override
  Future<HttpClientRequest> getUrl(Uri uri) async {
    urls.add(uri);
    if (uri.toString() == creditIndexUrl)
      throw const HandshakeException('Test direct TLS failure');
    if (uri.toString() == creditIndexReaderUrl)
      return readerRequest = _Request(_Response(body));
    return _Request(_Response('{}', statusCode: 404));
  }

  @override
  Future<HttpClientRequest> postUrl(Uri uri) async =>
      _Request(_Response('{}', statusCode: 404));
  @override
  void close({bool force = false}) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Overrides extends HttpOverrides {
  _Overrides(this.client);
  final _Client client;
  @override
  HttpClient createHttpClient(SecurityContext? context) => client;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  String readerBody() =>
      File('android/app/src/test/resources/bcv-reader-index-2026-12-02.html')
          .readAsStringSync();
  _Client setupClient() {
    final client = _Client(readerBody());
    final previous = HttpOverrides.current;
    HttpOverrides.global = _Overrides(client);
    addTearDown(() => HttpOverrides.global = previous);
    return client;
  }

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('rial/native_state'),
          (call) async => call.method == 'scheduleRateUpdate' ? true : null,
        );
  });

  test(
    'Verified reader HTML has exactly the official table values and dates',
    () {
      final direct = parseCreditIndexTable(
        File('android/app/src/test/resources/bcv-index-2026-12-02.html')
            .readAsStringSync(),
      );
      expect(parseCreditIndexTable(readerBody()), direct);
    },
  );

  test('Direct TLS failure uses fixed HTTPS reader without losing publication date', () async {
    final client = setupClient();
    String? transport;
    final quotes = await fetchCreditIndex(
      onTransport: (value) => transport = value,
    );
    expect(transport, 'reader');
    expect(quotes.last, {
      'date': '2026-12-02T00:00:00.000',
      'index': '4.55692153',
    });
    expect(client.urls.map((url) => url.toString()), [
      creditIndexUrl,
      creditIndexReaderUrl,
    ]);
    expect(client.readerRequest!.headers.values['X-Respond-With'], 'html');
    expect(client.readerRequest!.headers.values['X-No-Cache'], 'true');
  });

  test(
    'Invalid reader payload reports both causes and never invents a quote',
    () async {
      final client = setupClient()..body = '<html>Unavailable</html>';
      await expectLater(
        fetchCreditIndex(),
        throwsA(
          isA<CreditIndexFetchException>().having(
            (error) => error.failures,
            'failures',
            ['direct:tls', 'reader:format'],
          ),
        ),
      );
      expect(client.urls, hasLength(2));
    },
  );

  for (final nativeResponds in [true, false])
    testWidgets(
      'Wallet promotes request and loads reader when native responds=$nativeResponds',
      (tester) async {
        setupClient();
        final dynamic app = await fixtures.fixture(tester);
        expect(app.state['creditIndexQuotes'], isNull);
        final nativeRead = Completer<String?>();
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('rial/native_state'),
              (call) async =>
                  call.method == 'readRateState' ? nativeRead.future : null,
            );
        app.unlockApp();
        await tester.pump();
        app.pushPage(
          tester.element(find.byType(HomePage)),
          (_) => CreditCardsPage(app: app),
        );
        await tester.pump();
        if (nativeResponds) {
          nativeRead.complete(null);
        } else {
          await tester.pump(const Duration(seconds: 2));
        }
        // The HTML parser runs in a real isolate. Let it finish, then pump the
        // fake-async widget zone where its continuation updates app state.
        for (
          var i = 0;
          i < 50 && app.state['creditIndexFetchStatus'] == null;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();
        expect(app.state['creditIndexFetchStatus'], 'ok');
        expect(app.state['creditIndexTransport'], 'reader');
        expect(app.state['creditIndexError'], '');
        expect(
          app.state['creditIndexQuotes'].last['date'],
          '2026-12-02T00:00:00.000',
        );
        expect(find.text('1 UVC = Bs. 4,55692153'), findsOneWidget);
        expect(find.text('Valor UVC no disponible'), findsNothing);
        expect(app.maps('movements'), isEmpty);
        expect(app.accountById('a')['balance'], 100);
        expect(app.accountById('b')['balance'], 100);
        expect(tester.takeException(), isNull);
        if (!nativeRead.isCompleted) nativeRead.complete(null);
      },
    );
}
