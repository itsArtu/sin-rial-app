import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rial_flutter/main.dart';

import 'finance_workflow_test.dart' as fixtures;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final capture = Platform.environment['CAPTURE_BALANCES117'] == '1';

  setUpAll(() async {
    if (!capture) return;
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final family in manifest.cast<Map>()) {
      final loader = FontLoader(family['family'] as String);
      for (final font in (family['fonts'] as List).cast<Map>()) {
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
    for (final scale in [1.0, 1.4]) {
      for (final dark in [false, true]) {
        testWidgets(
          'Balances reach screen edge and USD swipes fully into view: $width/$scale/$dark',
          (tester) async {
            final dynamic original = await fixtures.fixture(tester);
            final state =
                Map<String, dynamic>.from(
                    jsonDecode(jsonEncode(original.state)) as Map,
                  )
                  ..['darkMode'] = dark
                  ..['userName'] = 'Arturo'
                  ..['homeSections'] = ['accounts', 'metrics', 'recent']
                  ..['accounts'] = [
                    {
                      'id': 'ves',
                      'kind': 'national',
                      'provider': '0172',
                      'currency': 'VES',
                      'balance': 511.77,
                      'accountType': 'current',
                    },
                    {
                      'id': 'usd',
                      'kind': 'wallet',
                      'provider': 'BINANCE',
                      'currency': 'USD',
                      'balance': 96.36,
                    },
                  ];
            await tester.pumpWidget(const SizedBox.shrink());
            tester.view.physicalSize = Size(width, 780);
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            final boundary = GlobalKey();
            await tester.pumpWidget(
              RepaintBoundary(
                key: boundary,
                child: RialApp(initialState: state),
              ),
            );
            await tester.pumpAndSettle();
            final carousel = find.byType(HomeBalancesCarousel);
            await Scrollable.ensureVisible(
              tester.element(carousel),
              alignment: .28,
            );
            await tester.pumpAndSettle();

            final viewport = find.descendant(
              of: carousel,
              matching: find.byType(SingleChildScrollView),
            );
            final viewportRect = tester.getRect(viewport);
            expect(viewportRect.left, closeTo(0, .01));
            expect(viewportRect.right, closeTo(width, .01));
            final ves = find.byKey(const ValueKey('balance-group-VES'));
            final usd = find.byKey(const ValueKey('balance-group-USD'));
            expect(tester.getRect(ves).left, closeTo(18, .01));
            expect(tester.getRect(usd).left, lessThan(width));
            expect(tester.getRect(usd).right, greaterThan(width));
            expect(tester.takeException(), isNull);

            Future<void> screenshot(String position) async {
              if (!capture) return;
              await tester.runAsync(() async {
                for (final element in find.byType(Image).evaluate()) {
                  await precacheImage((element.widget as Image).image, element);
                }
              });
              await tester.pumpAndSettle();
              final render =
                  boundary.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary;
              await tester.runAsync(() async {
                final image = await render.toImage(pixelRatio: 1.5);
                final bytes = await image.toByteData(
                  format: ui.ImageByteFormat.png,
                );
                await Directory('build/balances-117-qa')
                    .create(recursive: true);
                await File(
                  'build/balances-117-qa/$position-${width.toInt()}-$scale-${dark ? 'dark' : 'light'}.png',
                ).writeAsBytes(bytes!.buffer.asUint8List());
                image.dispose();
              });
            }

            await screenshot('ves');
            await tester.drag(viewport, Offset(-width, 0));
            await tester.pumpAndSettle();
            final usdRect = tester.getRect(usd);
            expect(usdRect.left, greaterThanOrEqualTo(18 - .01));
            expect(usdRect.right, closeTo(width - 18, .01));
            expect(usdRect.top, greaterThanOrEqualTo(viewportRect.top));
            expect(
              usdRect.bottom,
              lessThanOrEqualTo(viewportRect.bottom + .01),
            );
            expect(tester.takeException(), isNull);
            await screenshot('usd');

            await tester.tap(usd);
            await tester.pumpAndSettle();
            expect(find.byType(CurrencyAccountsPage), findsOneWidget);
            expect(
              tester
                  .widget<CurrencyAccountsPage>(
                    find.byType(CurrencyAccountsPage),
                  )
                  .currency,
              'USD',
            );
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }
}
