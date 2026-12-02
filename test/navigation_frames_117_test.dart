import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rial_flutter/main.dart';

import 'credit_cards_test.dart' as cards;

final captureFrames = Platform.environment['CAPTURE_DESIGN'] == '1';

Future<void> pumpFrames(WidgetTester tester, int milliseconds) async {
  // Use intervening frames so a staged animation can enter its next phase.
  while (milliseconds > 0) {
    final step = milliseconds > 16 ? 16 : milliseconds;
    await tester.pump(Duration(milliseconds: step));
    milliseconds -= step;
  }
}

Future<Set<int>> frame(
  WidgetTester tester,
  GlobalKey key,
  String name, {
  bool inspectChannels = false,
}) async {
  final channels = <int>{};
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    try {
      if (captureFrames) {
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        await Directory('build/design-117/navigation').create(recursive: true);
        await File('build/design-117/navigation/$name.png')
            .writeAsBytes(png!.buffer.asUint8List());
      }
      if (inspectChannels) {
        final rgba = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!.buffer.asUint8List();
        for (var i = 0; i < rgba.length; i += 4) {
          for (var color = 0; color < 3; color++) {
            if (rgba[i + color] > 12 &&
                rgba[i + color] > 3 * rgba[i + (color + 1) % 3] &&
                rgba[i + color] > 3 * rgba[i + (color + 2) % 3]) {
              channels.add(color);
            }
          }
        }
      }
    } finally {
      image.dispose();
    }
  });
  return channels;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (!captureFrames) return;
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final family in manifest.cast<Map>()) {
      final loader = FontLoader(family['family'] as String);
      for (final font in (family['fonts'] as List).cast<Map>()) {
        loader.addFont(rootBundle.load(font['asset'] as String));
      }
      await loader.load();
    }
    final bytes = ByteData.sublistView(
      await File('C:/Windows/Fonts/segoeui.ttf').readAsBytes(),
    );
    for (final family in [
      'CupertinoSystemText',
      'CupertinoSystemDisplay',
      '.SF Pro Text',
      '.SF Pro Display',
      'Roboto',
    ]) {
      await (FontLoader(family)..addFont(Future.value(bytes))).load();
    }
  });
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('rial/native_state'),
          (call) async => call.method == 'scheduleRateUpdate' ? true : null,
        );
  });

  testWidgets(
    'Every tab frame paints at most one page, including rapid reversal',
    (tester) async {
      final capture = GlobalKey();
      var index = 0;
      late StateSetter update;
      await tester.pumpWidget(
        CupertinoApp(
          home: Center(
            child: SizedBox.square(
              dimension: 256,
              child: RepaintBoundary(
                key: capture,
                child: ColoredBox(
                  color: CupertinoColors.black,
                  child: StatefulBuilder(
                    builder: (context, setState) {
                      update = setState;
                      return RetainedTabTransition(
                        index: index,
                        children: [
                          for (var i = 0; i < 3; i++)
                            ColoredBox(
                              color: CupertinoColors.black,
                              child: Center(
                                child: Text(
                                  ['INICIO', 'PLAN', 'MENÚ'][i],
                                  style: TextStyle(
                                    fontSize: 36,
                                    color: [
                                      const Color(0xffff0000),
                                      const Color(0xff00ff00),
                                      const Color(0xff0000ff),
                                    ][i],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      for (final next in [1, 2, 0]) {
        update(() => index = next);
        await tester.pump();
        var elapsed = 0;
        for (final time in [0, 24, 48, 72, 100, 168, 240]) {
          await pumpFrames(tester, time - elapsed);
          elapsed = time;
          final colors = await frame(
            tester,
            capture,
            'marker-$next-$time',
            inspectChannels: true,
          );
          expect(
            colors.length,
            lessThanOrEqualTo(1),
            reason: 'Two page texts were painted together at $time ms',
          );
        }
        await tester.pumpAndSettle();
        expect(
          await frame(
            tester,
            capture,
            'marker-$next-final',
            inspectChannels: true,
          ),
          {next},
        );
      }
      for (final next in [2, 1, 0, 2, 0]) {
        update(() => index = next);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 20));
        final colors = await frame(
          tester,
          capture,
          'marker-rapid-$next',
          inspectChannels: true,
        );
        expect(colors.length, lessThanOrEqualTo(1));
      }
      await tester.pumpAndSettle();
      expect(
        await frame(
          tester,
          capture,
          'marker-rapid-final',
          inspectChannels: true,
        ),
        {0},
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Native page push starts offscreen and supports cancel and complete back swipes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        CupertinoApp(
          navigatorKey: navigator,
          home: const CupertinoPageScaffold(
            child: Center(child: Text('Origen')),
          ),
        ),
      );
      final route = FluidPageRoute<void>(
        builder: (_) => const CupertinoPageScaffold(
          key: ValueKey('native-destination'),
          child: Center(child: Text('Destino')),
        ),
      );
      navigator.currentState!.push(route);
      await tester.pump();
      // Cupertino first lays out its hero candidates offstage. Flush that
      // zero-time frame before measuring the first painted transition frame.
      await tester.pump();
      final destination = find.byKey(const ValueKey('native-destination'));
      expect(tester.getTopLeft(destination).dx, greaterThanOrEqualTo(389));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.getTopLeft(destination).dx, inExclusiveRange(0, 390));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(destination).dx, closeTo(0, .01));
      expect(route.popGestureEnabled, true);

      final cancel = await tester.startGesture(const Offset(1, 420));
      await cancel.moveBy(const Offset(80, 0));
      await tester.pump(const Duration(milliseconds: 100));
      expect(route.popGestureInProgress, true);
      expect(tester.getTopLeft(destination).dx, closeTo(80, 2));
      await cancel.up();
      await tester.pumpAndSettle();
      expect(destination, findsOneWidget);
      expect(tester.getTopLeft(destination).dx, closeTo(0, .01));

      final complete = await tester.startGesture(const Offset(1, 420));
      await complete.moveBy(const Offset(280, 0));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.getTopLeft(destination).dx, closeTo(280, 2));
      await complete.up();
      await tester.pumpAndSettle();
      expect(destination, findsNothing);
      expect(find.text('Origen'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Reduced motion displays the destination immediately and Android Back still works',
    (tester) async {
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        CupertinoApp(
          navigatorKey: navigator,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: const CupertinoPageScaffold(
            child: Center(child: Text('Origen')),
          ),
        ),
      );
      navigator.currentState!.push(
        FluidPageRoute<void>(
          builder: (_) => const CupertinoPageScaffold(
            key: ValueKey('reduced-destination'),
            child: Center(child: Text('Destino')),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('reduced-destination'))).dx,
        0,
      );
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Origen'), findsOneWidget);
      expect(find.text('Destino'), findsNothing);
    },
  );

  testWidgets('Real app menu, home and card detail frames remain separate', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final capture = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: capture,
        child: RialApp(
          initialState: defaultState()
            ..addAll({
              'onboardingComplete': true,
              'securitySetupComplete': true,
              'userName': 'Arturo',
              'darkMode': true,
              'themeColor': 'cyan',
              'rate': 1000.0,
              'rateEffectiveDate': expectedRateDateKey(DateTime.now()),
              'accounts': [
                cards.card(currency: 'VES')..addAll({
                  'provider': '0172',
                  'label': 'Bancamiga',
                  'cardNetwork': 'mastercard',
                  'creditLimit': 50000.0,
                  'balance': -12000.0,
                }),
              ],
            }),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final dynamic app = tester.state(find.byType(RialApp));
    app.setTab(1);
    await tester.pumpAndSettle();
    await frame(tester, capture, 'app-plan-start');
    for (final next in [2, 0]) {
      app.setTab(next);
      await tester.pump();
      var elapsed = 0;
      for (final time in [0, 24, 48, 72, 100, 168, 240]) {
        await pumpFrames(tester, time - elapsed);
        elapsed = time;
        expect(
          [
            find.byType(HomePage),
            find.byType(BudgetPage),
            find.byType(MenuPage),
          ].where((finder) => finder.evaluate().isNotEmpty).length,
          1,
        );
        await frame(tester, capture, 'app-tab-$next-$time');
      }
      await tester.pumpAndSettle();
    }
    app.pushPage(
      tester.element(find.byType(HomePage)),
      (_) => CreditCardDetailPage(app: app, cardId: 'credit'),
    );
    await tester.pump();
    var elapsed = 0;
    for (final time in [0, 40, 100, 180, 300, 500]) {
      await pumpFrames(tester, time - elapsed);
      elapsed = time;
      await frame(tester, capture, 'app-card-push-$time');
    }
    await tester.pumpAndSettle();
    app.rootNavigatorKey.currentState.pop();
    await tester.pump();
    elapsed = 0;
    for (final time in [0, 40, 100, 180, 300, 500]) {
      await pumpFrames(tester, time - elapsed);
      elapsed = time;
      await frame(tester, capture, 'app-card-pop-$time');
    }
    await tester.pumpAndSettle();
    app.showQuickActions(tester.element(find.byType(HomePage)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cobrar/Pagar'));
    await tester.pump();
    for (final time in [0, 30, 60, 90]) {
      await tester.pump(const Duration(milliseconds: 30));
      expect(find.text('Nuevo movimiento'), findsNothing);
      expect(find.text('Presté dinero'), findsOneWidget);
      await frame(tester, capture, 'app-submenu-$time');
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
