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

Finder detailScroll() => find
    .descendant(
      of: find.byType(CreditCardDetailPage),
      matching: find.byType(Scrollable),
    )
    .first;

Future<void> reveal(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 160, scrollable: detailScroll());
  await Scrollable.ensureVisible(tester.element(target), alignment: .05);
  await tester.pumpAndSettle();
}

Future<void> expand(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Opciones de tarjeta'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Detalles y ajustes'));
  await tester.pumpAndSettle();
}

Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
  if (Platform.environment['CAPTURE_CREDIT117'] != '1') return;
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
    await Directory('build/credit-117-qa').create(recursive: true);
    await File('build/credit-117-qa/$name.png')
        .writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

Future<dynamic> openCard(
  WidgetTester tester, {
  required String basis,
  double width = 390,
  double scale = 1,
  GlobalKey? captureKey,
}) async {
  final dynamic app = await fixtures.fixture(tester);
  tester.view.physicalSize = Size(width, 844);
  final now = DateTime.now();
  final quoteDay = creditIndexDay(now).toIso8601String();
  app.mutate(() {
    app.state['creditIndexQuotes'] = [
      {'index': '4.55692153', 'date': quoteDay},
    ];
    app.state['creditIndexCheckedAt'] = now.toIso8601String();
    app.state['creditIndexFetchStatus'] = 'ok';
  });
  app.saveAccount(wallet.bank());
  app.saveAccount(
    cards.card(currency: basis == 'legacy' ? 'USD' : 'VES')..addAll({
      'label': '',
      'provider': basis == 'indexed' ? '0172' : '0102',
      'creditLimit': 14000.0,
      'balance': basis == 'legacy' ? 0.0 : -4556.92,
      'creditMinimumDue': basis == 'legacy' ? 0.0 : 455.69,
      'creditPaymentAccountId': 'payment-bank',
      if (basis == 'indexed') ...{
        'creditBasis': 'uvc',
        'creditIndex': '4.55692153',
        'creditIndexDate': quoteDay,
        'creditIndexSource': 'BCV',
        'creditUnits': '-1000',
      },
    }),
    unitsProvided: basis == 'indexed',
  );
  if (basis == 'indexed') {
    // Start from the same normalized official cache the editor reads on entry.
    app.mutate(() {
      applyOfficialCreditIndex(app.accountById('credit'), [
        {'index': '4.55692153', 'date': quoteDay},
      ], creditIndexDay(now));
    });
  }
  app.pushPage(
    tester.element(find.byType(HomePage)),
    (BuildContext context) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: RepaintBoundary(
        key: captureKey,
        child: CreditCardDetailPage(app: app, cardId: 'credit'),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return app;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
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

  for (final basis in ['indexed', 'nominal', 'legacy']) {
    for (final width in [320.0, 390.0]) {
      for (final scale in [1.0, 1.3]) {
        testWidgets(
          'Expanded $basis details remain separated at $width scale $scale',
          (tester) async {
            final boundary = GlobalKey();
            final dynamic app = await openCard(
              tester,
              basis: basis,
              width: width,
              scale: scale,
              captureKey: boundary,
            );
            final before = jsonEncode(app.maps('accounts'));
            await expand(tester);
            final hide = find.byKey(const ValueKey('credit-detail-hide'));
            final limitAction = find.byKey(
              const ValueKey('credit-detail-change-limit'),
            );
            final advance = find.byKey(const ValueKey('credit-detail-advance'));
            await reveal(tester, hide);
            final hideRect = tester.getRect(hide);
            final limitRect = tester.getRect(limitAction);
            final advanceRect = tester.getRect(advance);
            expect(limitRect.top - hideRect.bottom, greaterThanOrEqualTo(16));
            if (width == 320 || scale > 1) {
              expect(advanceRect.top, greaterThanOrEqualTo(limitRect.bottom));
              expect(advanceRect.width, closeTo(limitRect.width, .1));
            } else {
              expect(advanceRect.top, closeTo(limitRect.top, .1));
              expect(
                advanceRect.left - limitRect.right,
                greaterThanOrEqualTo(12),
              );
            }
            for (final label in ['Actualizar límite', 'Recarga / avance']) {
              final paragraph = tester.renderObject<RenderParagraph>(
                find.text(label),
              );
              expect(paragraph.didExceedMaxLines, isFalse);
            }
            expect(tester.takeException(), isNull);
            await capture(
              tester,
              boundary,
              '$basis-${width.toInt()}-$scale-actions',
            );
            if (basis == 'indexed') {
              final statement = find.byKey(
                const ValueKey('credit-detail-update-statement'),
              );
              await reveal(tester, statement);
              final note = find.byKey(
                const ValueKey('credit-detail-valuation-note'),
              );
              final limit = find.byKey(const ValueKey('credit-detail-limit'));
              expect(
                tester.getRect(statement).top - tester.getRect(note).bottom,
                greaterThanOrEqualTo(16),
              );
              expect(
                tester.getRect(limit).top - tester.getRect(statement).bottom,
                greaterThanOrEqualTo(20),
              );
              await capture(
                tester,
                boundary,
                '$basis-${width.toInt()}-$scale-summary',
              );
            } else {
              expect(
                find.byKey(const ValueKey('credit-detail-update-statement')),
                findsNothing,
              );
            }
            await reveal(tester, find.byType(BankShortcutButton));
            expect(tester.takeException(), isNull);
            expect(jsonEncode(app.maps('accounts')), before);
            await tester.drag(detailScroll(), const Offset(0, 1800));
            await tester.pumpAndSettle();
            await reveal(tester, hide);
            await tester.tap(hide);
            await tester.pumpAndSettle();
            expect(hide, findsNothing);
            expect(jsonEncode(app.maps('accounts')), before);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Home credit viewport uses screen edges at $width', (
      tester,
    ) async {
      final dynamic app = await fixtures.fixture(tester);
      tester.view.physicalSize = Size(width, 844);
      for (var i = 0; i < 3; i++) {
        app.saveAccount(
          cards.card(currency: 'VES')..addAll({
            'id': 'card$i',
            'provider': ['0102', '0114', '0172'][i],
            'label': '',
          }),
        );
      }
      final boundary = GlobalKey();
      app.pushPage(
        tester.element(find.byType(HomePage)),
        (_) => CupertinoPageScaffold(
          backgroundColor: app.theme.bg,
          child: SafeArea(
            child: RepaintBoundary(
              key: boundary,
              child: HomeCreditCardsSection(app: app, edgeToEdge: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final section = find.byType(HomeCreditCardsSection).last;
      final scroll = find.descendant(
        of: section,
        matching: find.byType(SingleChildScrollView),
      );
      final firstCard = find.descendant(
        of: section,
        matching: find.byKey(const ValueKey('home-credit-card0')),
      );
      final lastCard = find.descendant(
        of: section,
        matching: find.byKey(const ValueKey('home-credit-card2')),
      );
      expect(tester.getSize(scroll).width, width);
      expect(tester.getRect(firstCard).left, 18);
      expect(
        tester.getSize(firstCard).width,
        closeTo(width == 320 ? 221.52 : 268, .01),
      );
      expect(tester.getSize(firstCard).height, lessThan(220));
      await capture(tester, boundary, 'home-credit-${width.toInt()}-start');
      final scrollState = tester.state<ScrollableState>(
        find.descendant(of: scroll, matching: find.byType(Scrollable)),
      );
      scrollState.position.jumpTo(scrollState.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(tester.getRect(lastCard).right, closeTo(width - 18, .01));
      await capture(tester, boundary, 'home-credit-${width.toInt()}-end');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Expanded actions retain routes and cancellation keeps ledger', (
    tester,
  ) async {
    final dynamic app = await openCard(
      tester,
      basis: 'indexed',
      width: 320,
      scale: 1.3,
    );
    final before = jsonEncode(app.maps('accounts'));
    await expand(tester);
    final limit = find.byKey(const ValueKey('credit-detail-change-limit'));
    await reveal(tester, limit);
    await tester.tap(limit);
    await tester.pumpAndSettle();
    expect(find.text('Nuevo límite aprobado'), findsOneWidget);
    await tester.tap(find.text('Cancelar').last);
    await tester.pumpAndSettle();
    expect(jsonEncode(app.maps('accounts')), before);

    final advance = find.byKey(const ValueKey('credit-detail-advance'));
    await reveal(tester, advance);
    await tester.tap(advance);
    await tester.pumpAndSettle();
    expect(find.text('Registrar dinero recibido'), findsOneWidget);
    await tester.tap(find.text(accountPrimaryName(wallet.bank())).last);
    await tester.pumpAndSettle();
    expect(find.byType(MovementEditor), findsOneWidget);
    final dynamic composer = tester.state(find.byType(MovementEditor));
    expect(composer.accountId, 'credit');
    expect(composer.targetId, 'payment-bank');
    Navigator.of(tester.element(find.byType(MovementEditor))).pop();
    await tester.pumpAndSettle();

    final statement = find.byKey(
      const ValueKey('credit-detail-update-statement'),
    );
    await reveal(tester, statement);
    await tester.tap(statement);
    await tester.pumpAndSettle();
    expect(
      tester.widget<CreditCardEditor>(find.byType(CreditCardEditor)).cardId,
      'credit',
    );
    Navigator.of(tester.element(find.byType(CreditCardEditor))).pop();
    await tester.pumpAndSettle();
    expect(jsonEncode(app.maps('accounts')), before);
    expect(app.maps('movements'), isEmpty);
    expect(tester.takeException(), isNull);
  });
}
