import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rial_flutter/main.dart';

import 'credit_cards_test.dart' as cards;
import 'finance_workflow_test.dart' as fixtures;

Map<String, dynamic> bank() => {
  'id': 'payment-bank',
  'kind': 'national',
  'provider': '0172',
  'currency': 'VES',
  'balance': 8000.0,
  'label': 'Cuenta de pago',
  'bankAccountType': 'current',
};

Future<void> openWizard(
  WidgetTester tester,
  dynamic app, {
  String? cardId,
  GlobalKey? capture,
}) async {
  app.pushPage(
    tester.element(find.byType(HomePage)),
    (_) => RepaintBoundary(
      key: capture,
      child: CreditCardEditor(app: app, cardId: cardId),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> captureWizard(
  WidgetTester tester,
  GlobalKey key,
  String name,
) async {
  if (Platform.environment['CAPTURE_WALLET'] != '1') return;
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 120)),
  );
  await tester.pumpAndSettle();
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory('build/wallet-qa').create(recursive: true);
    await File('build/wallet-qa/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

Finder editorField(String label) => find.descendant(
  of: find.byKey(ValueKey('credit-input-$label')),
  matching: find.byType(CupertinoTextField),
);

Future<void> enter(WidgetTester tester, String label, String value) async {
  final field = editorField(label);
  final scroll = find
      .descendant(
        of: find.byType(CreditCardEditor),
        matching: find.byType(Scrollable),
      )
      .first;
  await tester.scrollUntilVisible(field, 180, scrollable: scroll);
  await tester.enterText(field, value);
  await tester.pump();
}

Future<void> nextStep(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.tap(find.byKey(const ValueKey('credit-wizard-next')));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (Platform.environment['CAPTURE_WALLET'] != '1') return;
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final item in manifest.cast<Map>()) {
      final loader = FontLoader(item['family'] as String);
      for (final font in (item['fonts'] as List).cast<Map>()) {
        loader.addFont(rootBundle.load(font['asset'] as String));
      }
      await loader.load();
    }
  });
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('rial/native_state'),
          (call) async => call.method == 'scheduleRateUpdate' ? true : null,
        );
  });

  test('Wallet sums nominal and indexed Bs but keeps USD independent', () {
    final nominal = cards.card(currency: 'VES');
    final indexed = cards.card(currency: 'VES')
      ..addAll({
        'id': 'uvc',
        'creditBasis': 'uvc',
        'creditLimit': 800.0,
        'balance': -200.0,
        'creditIndex': '4',
        'creditUnits': '-50',
      });
    final usd = cards.card()..['creditLimit'] = 2000.0;
    final totals = CreditWalletTotals([nominal, indexed, usd], 'VES');
    expect(totals.available, 1500);
    expect(totals.debt, 300);
    expect(totals.count, 2);
    expect(CreditWalletTotals([nominal, indexed, usd], 'USD').available, 1900);
    expect(usd['currency'], 'USD');
  });

  testWidgets(
    'New card requires explicit payment account and review before persistence',
    (tester) async {
      final dynamic app = await fixtures.fixture(tester);
      app.saveAccount(bank());
      final capture = GlobalKey();
      await openWizard(tester, app, capture: capture);
      await captureWizard(tester, capture, 'wizard-identity');
      expect(find.text('Dólares'), findsNothing);
      await nextStep(tester);
      await enter(tester, 'Límite de crédito en bolívares', '1000');
      await enter(tester, 'Deuda actual en bolívares', '100');
      await captureWizard(tester, capture, 'wizard-amounts');
      await nextStep(tester);
      await enter(tester, 'Nombre personalizado (opcional)', 'Compras');
      await enter(tester, 'Titular de la tarjeta (opcional)', 'Arturo');
      await enter(tester, 'Últimos 4 dígitos (opcional)', '1234');
      await nextStep(tester);
      expect(
        find.text('Elige la cuenta bancaria desde la que pagarás la tarjeta.'),
        findsOneWidget,
      );
      expect(app.maps('accounts').where(isCreditCard), isEmpty);
      // Dismiss the validation sheet without losing the draft.
      Navigator.of(
        tester.element(find.text('Revisa la tarjeta')),
        rootNavigator: true,
      ).pop();
      await tester.pumpAndSettle();
      final picker = find.byKey(const ValueKey('credit-payment-account'));
      final scroll = find
          .descendant(
            of: find.byType(CreditCardEditor),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(picker, 180, scrollable: scroll);
      await tester.tap(picker);
      await tester.pumpAndSettle();
      await tester.tap(find.text(accountPrimaryName(bank())).last);
      await tester.pumpAndSettle();
      await enter(tester, 'Mínimo pendiente en bolívares', '25');
      await nextStep(tester);
      expect(
        find.byKey(const ValueKey('credit-wizard-step-3')),
        findsOneWidget,
      );
      expect(app.maps('accounts').where(isCreditCard), isEmpty);
      final preview = tester.widget<CreditCardFace>(
        find.byType(CreditCardFace),
      );
      expect(preview.card['creditLimit'], 1000);
      expect(preview.card['balance'], -100);
      expect(preview.card['creditPaymentAccountId'], 'payment-bank');
      await captureWizard(tester, capture, 'wizard-review-top');
      if (Platform.environment['CAPTURE_WALLET'] == '1') {
        await tester.scrollUntilVisible(
          find.text('Mantenimiento bancario'),
          300,
          scrollable: scroll,
        );
        await captureWizard(tester, capture, 'wizard-review-bottom');
      }
      await tester.tap(find.byKey(const ValueKey('credit-wizard-confirm')));
      await tester.pumpAndSettle();
      final saved = app.maps('accounts').where(isCreditCard).single;
      expect(saved['currency'], 'VES');
      expect(saved['creditMinimumDue'], 25);
      expect(saved['lastFour'], '1234');
      expect(saved['cardholderName'], 'Arturo');
      expect(saved['creditPaymentAccountId'], 'payment-bank');
      expect(saved['maintenanceEnabled'], false);
      expect(app.accountById('payment-bank')['balance'], 8000);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Cancelling reviewed card leaves no account or movement', (
    tester,
  ) async {
    final dynamic app = await fixtures.fixture(tester);
    await openWizard(tester, app);
    final dynamic editor = tester.state(find.byType(CreditCardEditor));
    editor.limit.text = '1000';
    editor.debt.text = '100';
    editor.save();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('credit-wizard-confirm')), findsOneWidget);
    expect(editor.reviewDraft['creditPaymentAccountId'], '');
    Navigator.of(tester.element(find.byType(CreditCardEditor))).pop();
    await tester.pumpAndSettle();
    expect(app.maps('accounts').where(isCreditCard), isEmpty);
    expect(app.maps('movements'), isEmpty);
  });

  testWidgets(
    'UVC review preserves exact units, official date and separately approved limit',
    (tester) async {
      final dynamic app = await fixtures.fixture(tester);
      final today = DateTime.now();
      final date = DateTime(
        today.year,
        today.month,
        today.day,
      ).toIso8601String();
      app.mutate(
        () => app.state['creditIndexQuotes'] = [
          {'index': '4.55692153', 'date': date},
        ],
      );
      await openWizard(tester, app);
      final dynamic editor = tester.state(find.byType(CreditCardEditor));
      editor.basis = 'uvc';
      editor.index.text = '4.55692153';
      editor.indexDate = today;
      editor.uvcLimit.text = '1000.12345678';
      editor.uvcDebt.text = '100.12345678';
      editor.save();
      await tester.pumpAndSettle();
      expect(app.maps('accounts').where(isCreditCard), isEmpty);
      final reviewed = Map<String, dynamic>.from(editor.reviewDraft as Map);
      expect(reviewed['creditUnits'], '-100.12345678');
      expect(reviewed['creditIndex'], '4.55692153');
      expect(reviewed['creditIndexDate'], date);
      await tester.tap(find.byKey(const ValueKey('credit-wizard-confirm')));
      await tester.pumpAndSettle();
      final saved = app.maps('accounts').where(isCreditCard).single;
      expect(saved['creditUnits'], reviewed['creditUnits']);
      expect(saved['creditLimit'], reviewed['creditLimit']);
      expect(saved['currency'], 'VES');
      expect(saved['balance'], reviewed['balance']);
    },
  );

  testWidgets('Cosmetic edit keeps live nominal ledger and minimum', (
    tester,
  ) async {
    final dynamic app = await fixtures.fixture(tester);
    app.saveAccount(cards.card());
    await openWizard(tester, app, cardId: 'credit');
    final dynamic editor = tester.state(find.byType(CreditCardEditor));
    app.mutate(() {
      final live = app.accountById('credit');
      live['balance'] = -80.0;
      live['creditMinimumDue'] = 10.0;
      live['creditLimit'] = 1200.0;
    });
    editor.label.text = 'Nuevo nombre';
    editor.save();
    await tester.pumpAndSettle();
    final saved = app.accountById('credit');
    expect(saved['balance'], -80);
    expect(saved['creditMinimumDue'], 10);
    expect(saved['creditLimit'], 1200);
    expect(saved['currency'], 'USD');
  });

  for (final width in [320.0, 390.0]) {
    testWidgets(
      'Wallet selects stacked card and opens linked payment at $width',
      (tester) async {
        final dynamic app = await fixtures.fixture(tester);
        tester.view.physicalSize = Size(width, 844);
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final quoteDay = creditIndexDay(DateTime.now()).toIso8601String();
        app.mutate(() {
          app.state['creditIndexQuotes'] = [
            {'index': '4.55692153', 'date': quoteDay},
          ];
          app.state['creditIndexCheckedAt'] = DateTime.now().toIso8601String();
          app.state['creditIndexFetchStatus'] = 'ok';
        });
        app.saveAccount(bank());
        app.saveAccount(
          cards.card(currency: 'VES')..addAll({
            'id': 'nominal',
            'label': 'Compras',
            'creditPaymentAccountId': 'payment-bank',
          }),
        );
        app.saveAccount(
          cards.card(currency: 'VES')..addAll({
            'id': 'platinum',
            'provider': '0105',
            'label': 'Viajes',
            'cardNetwork': 'mastercard',
            'cardTier': 'Platinum',
            'creditPaymentAccountId': 'payment-bank',
          }),
        );
        app.saveAccount(
          cards.card(currency: 'VES')..addAll({
            'id': 'indexed',
            'provider': '0172',
            'label': 'Indexada',
            'creditBasis': 'uvc',
            'creditIndex': '4.55692153',
            'creditIndexDate': quoteDay,
            'creditUnits': '-25',
            'creditPaymentAccountId': 'payment-bank',
          }),
          unitsProvided: true,
        );
        app.saveAccount(cards.card()..['id'] = 'legacy-usd');
        final capture = GlobalKey();
        app.pushPage(
          tester.element(find.byType(HomePage)),
          (_) => RepaintBoundary(
            key: capture,
            child: CreditCardsPage(app: app),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('wallet-available-ves')))
              .data,
          app.secureMoney(
            CreditWalletTotals(
              app.maps('accounts').cast<Map<String, dynamic>>(),
              'VES',
            ).available,
            'VES',
          ),
        );
        expect(find.text('1 UVC = Bs. 4,55692153'), findsOneWidget);
        expect(
          tester.widget<BankCardFace>(find.byType(BankCardFace)).account['id'],
          'indexed',
        );
        if (Platform.environment['CAPTURE_WALLET'] == '1') {
          final boundary =
              capture.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 2);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            await Directory('build/wallet-qa').create(recursive: true);
            await File('build/wallet-qa/wallet-initial-${width.toInt()}.png')
                .writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
        final collapsed = find.byKey(const ValueKey('wallet-card-nominal'));
        await tester.ensureVisible(collapsed);
        await tester.tap(collapsed);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        expect(tester.takeException(), isNull);
        await tester.pumpAndSettle();
        expect(
          tester.widget<BankCardFace>(find.byType(BankCardFace)).account['id'],
          'nominal',
        );
        expect(tester.takeException(), isNull);
        if (Platform.environment['CAPTURE_WALLET'] == '1') {
          final scroll = find
              .descendant(
                of: find.byType(CreditWalletView),
                matching: find.byType(Scrollable),
              )
              .first;
          tester.state<ScrollableState>(scroll).position.jumpTo(0);
          await tester.pumpAndSettle();
          final boundary =
              capture.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 2);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            await Directory('build/wallet-qa').create(recursive: true);
            await File('build/wallet-qa/wallet-${width.toInt()}.png')
                .writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
        final pay = find.text('Pagar');
        await tester.ensureVisible(pay);
        await tester.tap(pay);
        await tester.pumpAndSettle();
        expect(find.byType(MovementEditor), findsOneWidget);
        final dynamic composer = tester.state(find.byType(MovementEditor));
        expect(composer.accountId, 'payment-bank');
        expect(composer.targetId, 'nominal');
        expect(app.accountById('legacy-usd')['currency'], 'USD');
        expect(app.accountById('payment-bank')['balance'], 8000);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
