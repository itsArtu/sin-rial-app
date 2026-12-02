import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rial_flutter/main.dart';

import 'credit_cards_test.dart' as cards;
import 'credit_wallet_114_test.dart' as wallet;
import 'finance_workflow_test.dart' as fixtures;

Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
  if (Platform.environment['CAPTURE_CREDIT115'] != '1') return;
  await tester.runAsync(() async {
    for (final element in find.byType(Image).evaluate()) {
      await precacheImage((element.widget as Image).image, element);
    }
  });
  await tester.pumpAndSettle();
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory('build/credit-115-qa').create(recursive: true);
    await File('build/credit-115-qa/$name.png')
        .writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (Platform.environment['CAPTURE_CREDIT115'] != '1') return;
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

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 1.3]) {
      testWidgets(
        'Every bank has equal full-card dimensions at $width scale $scale',
        (tester) async {
          final dynamic app = await fixtures.fixture(tester);
          tester.view.physicalSize = Size(width, 844);
          final current = ValueNotifier<Map<String, dynamic>>(
            cards.card(currency: 'VES'),
          );
          addTearDown(current.dispose);
          final boundary = GlobalKey();
          app.pushPage(
            tester.element(find.byType(HomePage)),
            (BuildContext context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: CupertinoPageScaffold(
                backgroundColor: app.theme.bg,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: RepaintBoundary(
                      key: boundary,
                      child: ValueListenableBuilder<Map<String, dynamic>>(
                        valueListenable: current,
                        builder: (_, account, __) =>
                            BankCardFace(app: app, account: account),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          double? expectedHeight;
          final designs = bankCardDesigns
              .where((d) => banks.any((bank) => bank.first == d.provider))
              .toList();
          for (final design in designs) {
            current.value = cards.card(currency: 'VES')
              ..addAll({
                'provider': design.provider,
                'cardDesign': design.id,
                'cardNetwork': design.network.isEmpty
                    ? 'mastercard'
                    : design.network,
                'label': 'Tarjeta principal',
                'creditLimit': 2000000.0,
                'balance': -5000.5,
                'creditMinimumDue': 234.56,
                'cardholderName': 'Arturo Pérez',
              });
            await tester.pumpAndSettle();
            final size = tester.getSize(
              find.byKey(const ValueKey('bank-card-face')),
            );
            expectedHeight ??= size.height;
            expect(
              size.height,
              closeTo(expectedHeight, .01),
              reason: design.id,
            );
            expect(size.width, width - 36, reason: design.id);
            expect(
              find.text(shortProviderName(design.provider)),
              findsOneWidget,
            );
            expect(find.textContaining('Tarjeta principal'), findsNothing);
            expect(current.value['label'], 'Tarjeta principal');
            expect(find.text('Pago mínimo'), findsOneWidget);
            expect(find.text('Día 15'), findsOneWidget);
            expect(find.text('Día 30'), findsOneWidget);
            expect(find.text('•••• 1234'), findsOneWidget);
            expect(find.byType(CardNetworkMark), findsOneWidget);
            final face = tester.getRect(
              find.byKey(const ValueKey('bank-card-face')),
            );
            for (final field in [
              'available',
              'debt',
              'minimum',
              'cut',
              'due',
            ]) {
              final bounds = tester.getRect(
                find
                    .ancestor(
                      of: find.byKey(ValueKey('credit-face-$field-credit')),
                      matching: find.byType(FittedBox),
                    )
                    .first,
              );
              expect(
                face.contains(bounds.topLeft),
                isTrue,
                reason: '${design.id}: $field',
              );
              expect(
                face.contains(bounds.bottomRight),
                isTrue,
                reason: '${design.id}: $field',
              );
            }
            if (design.id == 'bancaribe') {
              final artwork = tester.widget<Image>(
                find.byKey(const ValueKey('bancaribe-official-artwork')),
              );
              expect(
                (artwork.image as ResizeImage).imageProvider,
                isA<AssetImage>(),
              );
              expect(
                ((artwork.image as ResizeImage).imageProvider as AssetImage)
                    .assetName,
                'assets/logos/bancaribe_official_wordmark.png',
              );
            }
            expect(tester.takeException(), isNull, reason: design.id);
            if (scale == 1.3 &&
                ['venezuela', 'bancaribe', 'bancamiga'].contains(design.id)) {
              await capture(tester, boundary, '${design.id}-${width.toInt()}');
            }
          }
        },
      );
    }
  }

  testWidgets('Credit headers show only bank names while aliases stay saved', (
    tester,
  ) async {
    final dynamic app = await fixtures.fixture(tester);
    app.saveAccount(
      cards.card(currency: 'VES')
        ..addAll({'id': 'first', 'label': 'Mi tarjeta'}),
    );
    app.saveAccount(
      cards.card(currency: 'VES')..addAll({
        'id': 'second',
        'provider': '0172',
        'label': 'Tarjeta principal',
      }),
    );
    app.pushPage(
      tester.element(find.byType(HomePage)),
      (_) => CreditCardsPage(app: app),
    );
    await tester.pumpAndSettle();
    expect(find.text('Venezuela'), findsOneWidget);
    expect(find.text('Bancamiga'), findsOneWidget);
    expect(find.textContaining('Mi tarjeta'), findsNothing);
    expect(find.textContaining('Tarjeta principal'), findsNothing);
    expect(app.accountById('first')['label'], 'Mi tarjeta');
    expect(app.accountById('second')['label'], 'Tarjeta principal');
    final details = find.text('Detalles');
    await tester.ensureVisible(details);
    await tester.tap(details);
    await tester.pumpAndSettle();
    expect(find.text('Bancamiga'), findsNWidgets(2));
    expect(find.textContaining('Tarjeta principal'), findsNothing);
    expect(find.text('Tarjeta de crédito'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Card monthly totals and filter follow only its selected month', (
    tester,
  ) async {
    final dynamic app = await fixtures.fixture(tester);
    final current = DateTime.now();
    final previous = DateTime(current.year, current.month - 1, 12);
    app.saveAccount(wallet.bank());
    app.saveAccount(
      cards.card(currency: 'VES')..addAll({
        'cardDesign': 'venezuela',
        'label': '',
        'creditPaymentAccountId': 'payment-bank',
      }),
    );
    app.mutate(
      () => app.state['movements'] = [
        {
          ...fixtures.movement('expense', id: 'now', amount: 100),
          'accountId': 'credit',
          'currency': 'VES',
          'feeAmount': 0,
          'description': 'Compra este mes',
          'date': formatDateTime(current),
        },
        {
          ...fixtures.movement('transfer', id: 'pay', amount: 40),
          'accountId': 'payment-bank',
          'targetAccountId': 'credit',
          'currency': 'VES',
          'targetCurrency': 'VES',
          'targetAmount': 40,
          'feeAmount': 0,
          'description': 'Abono este mes',
          'date': formatDateTime(current),
        },
        {
          ...fixtures.movement('expense', id: 'previous', amount: 75),
          'accountId': 'credit',
          'currency': 'VES',
          'feeAmount': 0,
          'description': 'Compra mes anterior',
          'date': formatDateTime(previous),
        },
        {
          ...fixtures.movement('expense', id: 'unrelated', amount: 999),
          'accountId': 'payment-bank',
          'currency': 'VES',
          'feeAmount': 0,
          'description': 'Otra cuenta',
          'date': formatDateTime(current),
        },
      ],
    );
    final boundary = GlobalKey();
    app.pushPage(
      tester.element(find.byType(HomePage)),
      (_) => RepaintBoundary(
        key: boundary,
        child: CreditCardDetailPage(app: app, cardId: 'credit'),
      ),
    );
    await tester.pumpAndSettle();
    Finder total(String key, String text) => find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.text(text),
    );
    expect(
      total('credit-month-payments', app.secureMoney(40.0, 'VES')),
      findsOneWidget,
    );
    expect(
      total('credit-month-consumption', app.secureMoney(100.0, 'VES')),
      findsOneWidget,
    );
    await capture(tester, boundary, 'detail-current-390');
    final picker = find.byKey(const ValueKey('credit-month-picker'));
    await tester.ensureVisible(picker);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    await tester.tap(find.text(calendarMonthTitle(previous)).last);
    await tester.pumpAndSettle();
    expect(
      total('credit-month-payments', app.secureMoney(0.0, 'VES')),
      findsOneWidget,
    );
    expect(
      total('credit-month-consumption', app.secureMoney(75.0, 'VES')),
      findsOneWidget,
    );
    expect(find.text('Compra este mes'), findsNothing);
    expect(find.text('Compra mes anterior'), findsOneWidget);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byTooltip('Mes siguiente'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Sin movimientos este mes'), findsOneWidget);
    expect(
      total('credit-month-consumption', app.secureMoney(0.0, 'VES')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Three round actions preserve payment, consumption and edit routes',
    (tester) async {
      final dynamic app = await fixtures.fixture(tester);
      app.saveAccount(wallet.bank());
      app.saveAccount(
        cards.card(currency: 'VES')
          ..['creditPaymentAccountId'] = 'payment-bank',
      );
      final before = jsonEncode(app.maps('accounts'));
      app.pushPage(
        tester.element(find.byType(HomePage)),
        (_) => CreditCardDetailPage(app: app, cardId: 'credit'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('credit-action-pay')));
      await tester.pumpAndSettle();
      dynamic editor = tester.state(find.byType(MovementEditor));
      expect(editor.accountId, 'payment-bank');
      expect(editor.targetId, 'credit');
      Navigator.of(tester.element(find.byType(MovementEditor))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('credit-action-consume')));
      await tester.pumpAndSettle();
      editor = tester.state(find.byType(MovementEditor));
      expect(editor.accountId, 'credit');
      expect(editor.type, 'expense');
      Navigator.of(tester.element(find.byType(MovementEditor))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('credit-action-edit')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<CreditCardEditor>(find.byType(CreditCardEditor)).cardId,
        'credit',
      );
      Navigator.of(tester.element(find.byType(CreditCardEditor))).pop();
      await tester.pumpAndSettle();
      expect(jsonEncode(app.maps('accounts')), before);
      expect(tester.takeException(), isNull);
    },
  );
}
