import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rial_flutter/main.dart';

// Entirely synthetic transport: no request can leave this benchmark process.
class _Headers implements HttpHeaders {
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Response extends Stream<List<int>> implements HttpClientResponse {
  _Response(this.body, this.statusCode);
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

class _SyntheticClient implements HttpClient {
  final requests = <String>[];
  @override
  Duration? connectionTimeout;
  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    requests.add('GET $url');
    return _Request(_Response('{}', 404));
  }

  @override
  Future<HttpClientRequest> postUrl(Uri url) async {
    requests.add('POST $url');
    return _Request(
      _Response(
        '{"data":{"getBinanceP2PAverages":'
        '{"sellAverage":1000,"buyAverage":1000}}}',
        200,
      ),
    );
  }

  @override
  void close({bool force = false}) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SyntheticTransport extends HttpOverrides {
  final client = _SyntheticClient();
  @override
  HttpClient createHttpClient(SecurityContext? context) => client;
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('117 isolated synthetic navigation smoke and frame timings', (
    tester,
  ) async {
    // Only the verified benchmark Activity, matching synthetic fixture privacy.
    await const MethodChannel('rial/native_state').invokeMethod<bool>(
      'setScreenPrivacy',
      {'locked': false, 'hideInBackground': false, 'suspended': false},
    );
    final hostAcks = <String, Completer<void>>{};
    developer.registerExtension('ext.benchmark117.ack', (_, params) async {
      final ack = hostAcks.remove(params['name']);
      if (ack != null) {
        final error = params['error'] ?? '';
        error.isEmpty ? ack.complete() : ack.completeError(StateError(error));
      }
      return developer.ServiceExtensionResponse.result('{"received":true}');
    });
    Future<void> hostAction(String action, String name, {String? text}) async {
      final ack = Completer<void>();
      hostAcks[name] = ack;
      developer.postEvent('benchmark117.action', {
        'action': action,
        'name': name,
        'text': text,
      });
      await ack.future.timeout(const Duration(seconds: 45));
    }

    final nativeCalls = <String, int>{};
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('rial/native_state'),
      (call) async {
        nativeCalls.update(
          call.method,
          (value) => value + 1,
          ifAbsent: () => 1,
        );
        return call.method == 'scheduleRateUpdate' ? true : null;
      },
    );
    // Connect the performance recorder to the local VM before intercepting
    // application HTTP. The app has not been mounted and cannot fetch data yet.
    await binding.enableTimeline();
    final transport = _SyntheticTransport();
    HttpOverrides.global = transport;
    final now = DateTime.now();
    final day = creditIndexDay(now);
    final today = isoDate(day);
    final accounts = <Map<String, dynamic>>[
      {
        'id': 'bank',
        'kind': 'national',
        'provider': '0172',
        'currency': 'VES',
        'accountType': 'current',
        'balance': 25000.0,
      },
      {
        'id': 'cash',
        'kind': 'cash',
        'provider': 'cash',
        'currency': 'VES',
        'balance': 5000.0,
      },
      {
        'id': 'usd',
        'kind': 'wallet',
        'provider': 'BINANCE',
        'currency': 'USD',
        'balance': 96.36,
      },
      {
        'id': 'credit',
        'kind': 'credit',
        'provider': '0172',
        'currency': 'VES',
        'cardNetwork': 'mastercard',
        'cardTier': 'Gold',
        'creditBasis': 'uvc',
        'creditLimit': 10000.0,
        'creditUnits': '-100',
        'creditIndex': '4.5',
        'creditIndexDate': day.toIso8601String(),
        'balance': -450.0,
        'creditMinimumDue': 30.0,
        'cutDay': 15,
        'dueDay': 30,
        'lastFour': '1234',
      },
    ];
    final state = defaultState()
      ..addAll({
        'onboardingComplete': true,
        'securitySetupComplete': true,
        'seenFeatureTour': currentFeatureTour,
        'userName': 'Prueba aislada',
        'darkMode': true,
        'rate': 1000.0,
        'eurRate': 1100.0,
        'usdtRate': 1000.0,
        'rateEffectiveDate': today,
        'lastRateMillis': now.millisecondsSinceEpoch,
        'rateLastAttemptMillis': now.millisecondsSinceEpoch,
        'rateLastFetchAttemptMillis': now.millisecondsSinceEpoch,
        'rateCheckedDate': today,
        'rateFetchStatus': 'ok',
        'creditIndexQuotes': [
          {'date': day.toIso8601String(), 'index': '4.5'},
        ],
        'creditIndexCheckedAt': now.toUtc().toIso8601String(),
        'creditIndexLastAttemptMillis': now.millisecondsSinceEpoch,
        'creditIndexFetchStatus': 'ok',
        'homeShortcutButtons': ['movement', 'calculator'],
        'homeSections': ['accounts', 'metrics', 'recent'],
        'accounts': accounts,
        'movements': List.generate(
          10000,
          (i) => <String, dynamic>{
            'id': 'synthetic-$i',
            'accountId': i % 4 == 0 ? 'credit' : 'bank',
            'type': i % 4 != 0 && i % 5 == 0 ? 'income' : 'expense',
            'currency': 'VES',
            'amount': (i % 25 + 1).toDouble(),
            'feeAmount': 0.0,
            'description': 'Compra sintética $i',
            'category': 'Otro',
            'date': formatDateTime(now.subtract(Duration(minutes: i * 5))),
          },
        ),
      });
    final results = <String, dynamic>{
      'package': 'com.lacaprichosa.benchmark',
      'device': 'emulator-5580',
      'data': 'synthetic; native state channel mocked; all HTTP intercepted',
      'movement_count': 10000,
      'steps': <String>[],
      'limitations':
          'Headless software-rendered emulator, not physical-device FPS.',
    };
    binding.reportData ??= {};
    binding.reportData!['measurements'] = results;
    final startup = Stopwatch()..start();
    await tester.pumpWidget(RialApp(initialState: state));
    await tester.pumpAndSettle();
    final dynamic app = tester.state(find.byType(RialApp));
    results['home_settled_ms'] = startup.elapsedMilliseconds;
    final steps = results['steps'] as List<String>;

    Future<void> settle(String label) async {
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: label);
      steps.add(label);
    }

    Future<void> tapTab(String label) async {
      await tester.tap(
        find.descendant(
          of: find.byType(BottomChrome),
          matching: find.text(label),
        ),
      );
      await settle('tab:$label');
    }

    Future<void> back() async {
      app.rootNavigatorKey.currentState.pop();
      await settle('route:back');
    }

    await binding.watchPerformance(() async {
      for (var i = 0; i < 3; i++) {
        await tapTab('Menú');
        expect(find.byType(ModernMenu), findsOneWidget);
        await tapTab('Plan');
        await tapTab('Inicio');
        expect(find.byType(HomePage), findsOneWidget);
      }
    }, reportKey: 'tab_transitions');

    await binding.watchPerformance(() async {
      await tapTab('Menú');
      await tester.tap(
        find.descendant(
          of: find.byType(ModernMenu),
          matching: find.text('Movimientos'),
        ),
      );
      await settle('menu:movements');
      expect(find.byType(MovementHistoryPage), findsOneWidget);
      final historyScroll = find.byKey(
        const ValueKey('movement-history-scroll'),
      );
      await tester.fling(historyScroll, const Offset(0, -450), 1100);
      await settle('movements:scroll');
      final width = MediaQuery.sizeOf(
        tester.element(find.byType(MovementHistoryPage)),
      ).width;
      await tester.timedDragFrom(
        const Offset(1, 200),
        Offset(width * .85, 0),
        const Duration(milliseconds: 400),
      );
      await settle('movements:swipe-back');
      expect(find.byType(MovementHistoryPage), findsNothing);
      await tester.tap(
        find.descendant(
          of: find.byType(ModernMenu),
          matching: find.text('Tarjetas de crédito'),
        ),
      );
      await settle('menu:wallet');
      expect(find.byType(CreditCardsPage), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const ValueKey('wallet-card-credit')),
      );
      await tester.tap(find.byKey(const ValueKey('wallet-card-credit')));
      await settle('wallet:detail');
      expect(find.byType(CreditCardDetailPage), findsOneWidget);
      await tester.tap(
        find.byWidgetPredicate(
          (widget) =>
              widget is CircleTool && widget.label == 'Opciones de tarjeta',
        ),
      );
      await settle('credit:menu');
      await tester.tap(find.text('Detalles y ajustes'));
      await settle('credit:expanded');
      expect(find.byKey(const ValueKey('credit-detail-hide')), findsOneWidget);
    }, reportKey: 'menu_route_transitions');

    await tester.pumpAndSettle();
    await hostAction('screenshot', '117-credit-details');
    await back();
    expect(find.byType(CreditCardsPage), findsOneWidget);
    await hostAction('screenshot', '117-wallet');
    await back();
    await tapTab('Inicio');
    final homeScroll = find
        .descendant(
          of: find.byType(HomePage),
          matching: find.byType(Scrollable),
        )
        .first;
    tester.state<ScrollableState>(homeScroll).position.jumpTo(0);
    await tester.pumpAndSettle();
    await hostAction('screenshot', '117-home');

    app.pushPage(
      tester.element(find.byType(HomePage)),
      (_) => MovementEditor(
        app: app,
        defaultType: 'transfer',
        defaultAccountId: 'bank',
        defaultTargetAccountId: 'cash',
        onSave: (_) {},
      ),
    );
    await settle('transfer:open');
    final description = find.byKey(const ValueKey('composer-description'));
    await tester.ensureVisible(description);
    await tester.tap(description);
    final imeWait = Stopwatch()..start();
    while (tester.view.viewInsets.bottom <= 0 &&
        imeWait.elapsed < const Duration(seconds: 15)) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.view.viewInsets.bottom, greaterThan(0));
    await hostAction(
      'input',
      'transfer-description',
      text: 'Descripcion de prueba',
    );
    final textWait = Stopwatch()..start();
    while (tester.widget<CupertinoTextField>(description).controller!.text !=
            'Descripcion de prueba' &&
        textWait.elapsed < const Duration(seconds: 10)) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await settle('transfer:description-focused');
    expect(
      tester.widget<CupertinoTextField>(description).focusNode!.hasFocus,
      isTrue,
    );
    expect(
      tester.widget<CupertinoTextField>(description).controller!.text,
      'Descripcion de prueba',
    );
    results['keyboard_inset'] =
        tester.view.viewInsets.bottom / tester.view.devicePixelRatio;
    await hostAction('screenshot', '117-transfer-description');
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      tester.widget<CupertinoTextField>(description).focusNode!.hasFocus,
      isTrue,
    );
    expect(
      tester.widget<CupertinoTextField>(description).controller!.text,
      'Descripcion de prueba',
    );
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.ensureVisible(find.byKey(const ValueKey('composer-date')));
    await tester.tap(find.byKey(const ValueKey('composer-date')));
    await settle('calendar:open');
    expect(find.byKey(const ValueKey('calendar-scroll')), findsOneWidget);
    final date = find.byKey(ValueKey('calendar-day-$today'));
    await tester.ensureVisible(date);
    await tester.tap(date);
    await settle('calendar:select-date');
    await hostAction('screenshot', '117-calendar');
    await tester.tap(find.text('Guardar'));
    await settle('calendar:confirm');
    expect(find.byKey(const ValueKey('calendar-scroll')), findsNothing);
    await back();
    results['rss_bytes'] = ProcessInfo.currentRss;
    results['native_mock_calls'] = nativeCalls;
    results['intercepted_http'] = transport.client.requests;
    expect(
      transport.client.requests.where((url) => url.startsWith('GET')),
      isEmpty,
    );
    expect(app.maps('movements').length, 10000);
    expect(app.accountById('bank')['balance'], 25000);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  }, timeout: const Timeout(Duration(minutes: 5)));
}
