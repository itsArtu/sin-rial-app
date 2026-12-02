import 'dart:async';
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

Future<void> capture116(WidgetTester tester, GlobalKey key, String name) async {
  if (Platform.environment['CAPTURE_CREDIT116'] != '1') return;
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
    await Directory('build/credit-116-qa').create(recursive: true);
    await File('build/credit-116-qa/$name.png')
        .writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (Platform.environment['CAPTURE_CREDIT116'] != '1') return;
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
        'Home restores short card while wallet retains terms at $width scale $scale',
        (tester) async {
          final dynamic app = await fixtures.fixture(tester);
          tester.view.physicalSize = Size(width, 844);
          final card = cards.card(currency: 'VES')
            ..addAll({'label': '', 'provider': '0172', 'creditMinimumDue': 30});
          app.saveAccount(card);
          final boundary = GlobalKey();
          app.pushPage(
            tester.element(find.byType(HomePage)),
            (BuildContext context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: CupertinoPageScaffold(
                backgroundColor: app.theme.bg,
                child: SafeArea(
                  child: SingleChildScrollView(
                    child: RepaintBoundary(
                      key: boundary,
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            HomeCreditCardsSection(app: app),
                            const SizedBox(height: 26),
                            Text(
                              'Billetera',
                              style: TextStyle(
                                color: app.theme.ink,
                                fontSize: 18,
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: 268,
                              child: BankCardFace(
                                key: const ValueKey('wallet-preview'),
                                account: card,
                                app: app,
                                compact: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final home = find.descendant(
            of: find.byType(HomeCreditCardsSection),
            matching: find.byType(BankCardFace),
          );
          final wallet = find.byKey(const ValueKey('wallet-preview'));
          expect(
            find.descendant(of: home, matching: find.text('Pago mínimo')),
            findsNothing,
          );
          expect(
            find.descendant(
              of: home,
              matching: find.text('Crédito disponible'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: home,
              matching: find.text('Deuda ${app.secureMoney(100.0, 'VES')}'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(of: home, matching: find.text('Bancamiga')),
            findsOneWidget,
          );
          expect(
            find.descendant(of: wallet, matching: find.text('Pago mínimo')),
            findsOneWidget,
          );
          expect(
            find.descendant(of: wallet, matching: find.text('Día 15')),
            findsOneWidget,
          );
          expect(
            find.descendant(of: wallet, matching: find.text('Día 30')),
            findsOneWidget,
          );
          final homeHeight = tester.getSize(home).height;
          final walletHeight = tester.getSize(wallet).height;
          expect(homeHeight, lessThan(scale == 1 ? 220 : 270));
          expect(walletHeight - homeHeight, greaterThan(40));
          expect(app.accountById('credit')['creditMinimumDue'], 30);
          expect(tester.takeException(), isNull);
          await capture116(
            tester,
            boundary,
            'home-wallet-${width.toInt()}-$scale',
          );
        },
      );
    }
  }

  testWidgets(
    'Bancaribe artwork uses original transparent symbol without a circle',
    (tester) async {
      final dynamic app = await fixtures.fixture(tester);
      final card = cards.card(currency: 'VES')
        ..addAll({
          'provider': '0114',
          'label': '',
          'cardDesign': 'bancaribe',
          'cardNetwork': 'mastercard',
        });
      final boundary = GlobalKey();
      app.pushPage(
        tester.element(find.byType(HomePage)),
        (_) => CupertinoPageScaffold(
          backgroundColor: app.theme.bg,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: RepaintBoundary(
                key: boundary,
                child: BankCardFace(account: card, app: app),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final mark = find.byKey(const ValueKey('bancaribe-official-artwork'));
      expect(
        find.ancestor(of: mark, matching: find.byType(ClipOval)),
        findsNothing,
      );
      final image = tester.widget<Image>(mark);
      expect(
        ((image.image as ResizeImage).imageProvider as AssetImage).assetName,
        'assets/logos/bancaribe_official_wordmark.png',
      );
      await tester.runAsync(() async {
        final bytes = await rootBundle.load(
          'assets/logos/bancaribe_official_wordmark.png',
        );
        final codec = await ui.instantiateImageCodec(
          bytes.buffer.asUint8List(),
        );
        final frame = await codec.getNextFrame();
        final pixels = await frame.image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        expect(
          pixels!.getUint8(3),
          0,
          reason: 'Official artwork must have a transparent background',
        );
        frame.image.dispose();
        codec.dispose();
      });
      await capture116(tester, boundary, 'bancaribe-no-circle-390');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('UVC loading uses the app indicator', (tester) async {
    final dynamic app = await fixtures.fixture(tester);
    final pending = Completer<String?>();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('rial/native_state'), (
          call,
        ) async {
          if (call.method == 'readRateState') return pending.future;
          return null;
        });
    app.pushPage(
      tester.element(find.byType(HomePage)),
      (_) => CreditCardsPage(app: app),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final quote = find.byType(CreditWalletQuote);
    expect(
      find.descendant(of: quote, matching: find.byType(RialLoadingIndicator)),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: quote,
        matching: find.byType(CupertinoActivityIndicator),
      ),
      findsNothing,
    );
    pending.complete(null);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
