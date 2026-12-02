import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rial_flutter/main.dart';

import 'credit_index_refresh_test.dart' as indexed;
import 'finance_workflow_test.dart' as fixtures;

class _Headers implements HttpHeaders {
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}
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
  final HttpHeaders headers = _Headers();
  @override
  Future<HttpClientResponse> close() async => response;
  @override
  void write(Object? value) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Client implements HttpClient {
  final urls = <Uri>[];
  final bcvStarted = Completer<void>();
  final uvcStarted = Completer<void>();
  Completer<void>? bcvGate;
  Completer<void>? uvcGate;
  bool bcvFails = false;
  bool uvcFails = false;
  @override
  Duration? connectionTimeout;

  int get bcvRequests =>
      urls.where((u) => u.path.endsWith('/rate.json')).length;
  int get uvcRequests =>
      urls.where((u) => u.toString() == creditIndexUrl).length;

  @override
  Future<HttpClientRequest> getUrl(Uri uri) async {
    urls.add(uri);
    if (uri.toString() == creditIndexUrl ||
        uri.toString() == creditIndexReaderUrl) {
      if (!uvcStarted.isCompleted) uvcStarted.complete();
      await uvcGate?.future;
      if (uvcFails) throw const SocketException('UVC offline');
      return _Request(
        _Response(
          File('android/app/src/test/resources/bcv-index-2026-12-02.html')
              .readAsStringSync(),
        ),
      );
    }
    if (uri.path.endsWith('/rate.json')) {
      if (!bcvStarted.isCompleted) bcvStarted.complete();
      await bcvGate?.future;
      if (bcvFails) throw const SocketException('FX offline');
      return _Request(
        _Response(
          jsonEncode({
            'USD': 1200.0,
            'EUR': 1400.0,
            'effective_date': isoDate(caracasTime(DateTime.now())),
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          }),
        ),
      );
    }
    if (uri.path.endsWith('/history.json')) return _Request(_Response('[]'));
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

Future<void> waitFor(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 200 && !ready(); i++) {
    // Production HTML parsing uses compute: let its real isolate finish, then
    // advance the widget zone that owns the request and platform-channel reply.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 10));
  }
  expect(
    ready(),
    isTrue,
    reason: 'The refresh must settle within the test budget',
  );
}

Future<void> finish(WidgetTester tester, Future<void> request) async {
  var completed = false;
  request.then((_) => completed = true);
  await waitFor(tester, () => completed);
  await request;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('rial/native_state'),
          (call) async => call.method == 'scheduleRateUpdate' ? true : null,
        );
  });

  _Client useClient() {
    final client = _Client();
    final previous = HttpOverrides.current;
    HttpOverrides.global = _Overrides(client);
    addTearDown(() => HttpOverrides.global = previous);
    return client;
  }

  void cacheQuote(dynamic app, {bool stale = false, bool card = true}) {
    final now = DateTime.now();
    final day = creditIndexDay(now).subtract(Duration(days: stale ? 1 : 0));
    app.state['creditIndexQuotes'] = [indexed.quote(day, '2')];
    app.state['creditIndexCheckedAt'] = now
        .subtract(Duration(days: stale ? 1 : 0))
        .toUtc()
        .toIso8601String();
    app.state['creditIndexLastAttemptMillis'] = now
        .subtract(const Duration(minutes: 10))
        .millisecondsSinceEpoch;
    if (card) app.state['accounts'].add(indexed.indexedCard(day));
  }

  void freshBcv(dynamic app) {
    app.state['rateLastFetchAttemptMillis'] =
        DateTime.now().millisecondsSinceEpoch;
    app.state['rateCheckedDate'] = isoDate(caracasTime(DateTime.now()));
  }

  testWidgets('Manual BCV refresh forces UVC and waits for both sources', (
    tester,
  ) async {
    final dynamic app = await fixtures.fixture(tester);
    cacheQuote(app);
    final client = useClient()..uvcGate = Completer<void>();
    var completed = false;
    final Future<void> request = app.refreshRate(
      manual: true,
      checkForUpdates: false,
    );
    request.then((_) => completed = true);
    // BCV finishes independently while UVC is deliberately held in flight.
    await waitFor(
      tester,
      () =>
          client.uvcStarted.isCompleted && app.state['rateFetchStatus'] == 'ok',
    );
    expect(app.rateLoading, isTrue);
    expect(completed, isFalse);
    client.uvcGate!.complete();
    await finish(tester, request);
    expect(app.rateLoading, isFalse);
    await tester.pumpAndSettle();
    expect(client.bcvRequests, 1);
    expect(client.uvcRequests, 1);
    expect(app.state['creditIndexFetchStatus'], 'ok');
    final card = app.maps('accounts').firstWhere(isIndexedCredit);
    expect(card['creditIndex'], '4.55692153');
    expect(card['creditUnits'], '-50');
    expect(card['creditLimit'], 1000);
    // Keep the app's established truncation policy for genuine cent fractions.
    expect(card['balance'], -227.84);
    expect(app.accountById('b')['balance'], 100);
    expect(app.maps('movements'), isEmpty);
  });

  testWidgets(
    'Concurrent manual and automatic refreshes share one request per source',
    (tester) async {
      final dynamic app = await fixtures.fixture(tester);
      cacheQuote(app);
      final client = useClient()
        ..bcvGate = Completer<void>()
        ..uvcGate = Completer<void>();
      // The manual request promotes the still-pending automatic UVC cache read.
      final Future<void> first = app.refreshRate(checkForUpdates: false);
      final Future<void> manual = app.refreshRate(
        manual: true,
        checkForUpdates: false,
      );
      final Future<void> automatic = app.refreshRate(checkForUpdates: false);
      final Future<void> periodic = app.refreshRateIfNeeded(
        checkForUpdates: false,
      );
      expect(identical(first, manual), isTrue);
      expect(identical(first, automatic), isTrue);
      await waitFor(
        tester,
        () => client.bcvStarted.isCompleted && client.uvcStarted.isCompleted,
      );
      client.bcvGate!.complete();
      client.uvcGate!.complete();
      await finish(tester, Future.wait([first, manual, automatic, periodic]));
      await tester.pumpAndSettle();
      expect(client.bcvRequests, 1);
      expect(client.uvcRequests, 1);
      expect(app.rateLoading, isFalse);
      expect(app.state['creditIndexFetchStatus'], 'ok');
    },
  );

  testWidgets(
    'A second tap after UVC finishes still joins the pending BCV cycle',
    (tester) async {
      final dynamic app = await fixtures.fixture(tester);
      cacheQuote(app, stale: true);
      final client = useClient()..bcvGate = Completer<void>();
      final Future<void> first = app.refreshRate(
        manual: true,
        checkForUpdates: false,
      );
      await waitFor(tester, () => app.state['creditIndexFetchStatus'] == 'ok');
      // waitFor pumps the completed UVC request, including its finally block.
      expect(app.rateLoading, isTrue);
      final Future<void> repeated = app.refreshRate(
        manual: true,
        checkForUpdates: false,
      );
      expect(identical(first, repeated), isTrue);
      client.bcvGate!.complete();
      await finish(tester, first);
      await tester.pumpAndSettle();
      expect(client.bcvRequests, 1);
      expect(client.uvcRequests, 1);
      expect(app.rateLoading, isFalse);
    },
  );

  for (final hasIndexedCard in [true, false]) {
    testWidgets(
      'Fresh BCV still checks stale UVC; indexed card=$hasIndexedCard',
      (tester) async {
        final dynamic app = await fixtures.fixture(tester);
        cacheQuote(app, stale: true, card: hasIndexedCard);
        freshBcv(app);
        final client = useClient();
        await finish(tester, app.refreshRateIfNeeded(checkForUpdates: false));
        // Reopening/timers within the freshness period use both caches.
        await finish(tester, app.refreshRateIfNeeded(checkForUpdates: false));
        await tester.pumpAndSettle();
        expect(client.bcvRequests, 0);
        expect(client.uvcRequests, 1);
        expect(app.state['creditIndexFetchStatus'], 'ok');
        expect(
          app.state['creditIndexQuotes'].last['date'],
          '2026-12-02T00:00:00.000',
        );
        expect(app.maps('movements'), isEmpty);
      },
    );
  }

  for (final bcvFails in [true, false]) {
    testWidgets(
      'One source failing does not cancel the other; BCV fails=$bcvFails',
      (tester) async {
        final dynamic app = await fixtures.fixture(tester);
        cacheQuote(app, stale: true);
        final client = useClient()
          ..bcvFails = bcvFails
          ..uvcFails = !bcvFails;
        await finish(
          tester,
          app.refreshRate(manual: true, checkForUpdates: false),
        );
        await tester.pumpAndSettle();
        expect(app.state['rateFetchStatus'], bcvFails ? 'offline' : 'ok');
        expect(app.state['creditIndexFetchStatus'], bcvFails ? 'ok' : 'error');
        expect(
          app.state['creditIndexQuotes'].last['index'],
          bcvFails ? '4.55692153' : '2',
        );
        expect(client.bcvRequests, 1);
        expect(client.uvcRequests, 1);
        expect(app.rateLoading, isFalse);
        expect(app.maps('movements'), isEmpty);
      },
    );
  }
}
