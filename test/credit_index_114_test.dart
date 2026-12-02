import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rial_flutter/main.dart';

import 'credit_index_refresh_test.dart' as fixtures;

class _Headers implements HttpHeaders {
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Response extends Stream<List<int>> implements HttpClientResponse {
  _Response(this.statusCode, this.body);
  @override
  final int statusCode;
  final String body;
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
  final Future<HttpClientResponse> response;
  @override
  final HttpHeaders headers = _Headers();
  @override
  void write(Object? value) {}
  @override
  Future<HttpClientResponse> close() => response;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Client implements HttpClient {
  int requests = 0;
  Completer<HttpClientResponse>? pending;
  @override
  Duration? connectionTimeout;
  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    if (url.toString() == creditIndexUrl) {
      requests++;
      return _Request(
        pending?.future ?? Future.value(_Response(503, 'Unavailable')),
      );
    }
    return _Request(Future.value(_Response(404, '{}')));
  }

  @override
  Future<HttpClientRequest> postUrl(Uri url) async =>
      _Request(Future.value(_Response(404, '{}')));

  @override
  void close({bool force = false}) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Overrides extends HttpOverrides {
  final client = _Client();
  @override
  HttpClient createHttpClient(SecurityContext? context) => client;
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

  test(
    'Actual Dec 2 BCV response parses 50 quotes and the precise current IDI',
    () {
      final source = File(
        'android/app/src/test/resources/bcv-index-2026-12-02.html',
      ).readAsStringSync();
      final quotes = parseCreditIndexTable(source);
      expect(quotes, hasLength(50));
      expect(
        creditIndexForDate(quotes, DateTime(2026, 12, 2))!['index'],
        '4.55692153',
      );
      expect(
        creditIndexForDate(quotes, DateTime(2026, 12, 1))!['index'],
        '4.54673687',
      );
      expect(quotes.last['date'], '2026-12-02T00:00:00.000');
    },
  );

  test(
    'Caracas publication day prevents a UTC midnight from applying tomorrow',
    () {
      final quotes = [
        fixtures.quote(DateTime(2026, 12, 1), '4'),
        fixtures.quote(DateTime(2026, 12, 2), '5'),
      ];
      expect(
        creditIndexForDate(
          quotes,
          creditIndexDay(DateTime.utc(2026, 12, 2, 3, 59)),
        )!['index'],
        '4',
      );
      expect(
        creditIndexForDate(
          quotes,
          creditIndexDay(DateTime.utc(2026, 12, 2, 4)),
        )!['index'],
        '5',
      );
      expect(
        shouldFetchCreditIndex(
          now: DateTime.utc(2026, 12, 2, 3, 59),
          quotes: quotes,
          checkedAt: DateTime.utc(2026, 12, 1, 20),
        ),
        isFalse,
      );
      expect(
        shouldFetchCreditIndex(
          now: DateTime.utc(2026, 12, 2, 4),
          quotes: quotes,
          checkedAt: DateTime.utc(2026, 12, 1, 20),
        ),
        isTrue,
      );
    },
  );

  test(
    'Older endpoint payload keeps latest cache and rejects malformed days',
    () {
      final quotes = mergeCreditIndexQuotes([
        fixtures.quote(DateTime(2026, 12, 2), '4.55692153'),
        fixtures.quote(DateTime(2026, 12, 1), '4.54673687'),
        {'date': '2026-02-30', 'index': '9'},
        {'date': '2026-12-02', 'index': '-1'},
      ]);
      expect(quotes, hasLength(2));
      expect(
        creditIndexForDate(quotes, DateTime(2026, 12, 2))!['index'],
        '4.55692153',
      );
    },
  );

  testWidgets(
    'Resume uses background cache even without a changed UI revision',
    (tester) async {
      final dynamic app = await fixtures.fixture(tester, index: '2');
      final now = DateTime.now();
      final native = {
        'creditIndexQuotes': [fixtures.quote(creditIndexDay(now), '3')],
        'creditIndexCheckedAt': now.toUtc().toIso8601String(),
        'creditIndexLastAttemptMillis': now.millisecondsSinceEpoch,
        'creditIndexFetchStatus': 'ok',
      };
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('rial/native_state'),
            (call) async =>
                call.method == 'readRateState' ? jsonEncode(native) : false,
          );
      app.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(app.accountById('credit')['creditUnits'], '-50');
      expect(app.accountById('credit')['balance'], -150);
      expect(app.accountById('credit')['creditLimit'], 1000);
      expect(app.accountById('bank')['balance'], 500);
      expect(app.maps('movements'), isEmpty);
      expect(app.state['creditIndexFetchStatus'], 'ok');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Concurrent unlocks preserve offline data, report error and retry after cooldown',
    (tester) async {
      final previous = HttpOverrides.current;
      final overrides = _Overrides();
      HttpOverrides.global = overrides;
      addTearDown(() => HttpOverrides.global = previous);
      final dynamic app = await fixtures.fixture(tester, index: '2');
      final yesterday = creditIndexDay(DateTime.now())
          .subtract(const Duration(days: 1));
      app.state['creditIndexQuotes'] = [fixtures.quote(yesterday, '2')];
      final before = jsonEncode(app.accountById('credit'));
      overrides.client.pending = Completer<HttpClientResponse>();
      app.unlockApp();
      app.unlockApp();
      await tester.pump();
      expect(overrides.client.requests, 1);
      overrides.client.pending!.complete(_Response(503, 'Unavailable'));
      await tester.pumpAndSettle();
      expect(app.state['creditIndexFetchStatus'], 'error');
      expect(
        app.state['creditIndexQuotes'].single['date'],
        yesterday.toIso8601String(),
      );
      expect(jsonEncode(app.accountById('credit')), before);
      expect(app.accountById('bank')['balance'], 500);
      expect(app.maps('movements'), isEmpty);
      app.unlockApp();
      await tester.pumpAndSettle();
      expect(overrides.client.requests, 1);
      overrides.client.pending = null;
      app.state['creditIndexLastAttemptMillis'] = DateTime.now()
          .subtract(const Duration(minutes: 6))
          .millisecondsSinceEpoch;
      app.unlockApp();
      await tester.pumpAndSettle();
      expect(overrides.client.requests, 2);
      expect(tester.takeException(), isNull);
    },
  );
}
