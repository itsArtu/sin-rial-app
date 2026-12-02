import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rial_flutter/main.dart';

import 'finance_workflow_test.dart' as fixtures;
import 'security_test.dart' as security;

final captureDesign = Platform.environment['CAPTURE_DESIGN'] == '1';
var biometricAttempts = 0;

Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
  if (!captureDesign) return;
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
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory('build/design-114').create(recursive: true);
    await File('build/design-114/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 1.3;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetViewInsets);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Finder day(String date) => find.byKey(ValueKey('calendar-day-$date'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (!captureDesign) return;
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
    for (final name in [
      'CupertinoSystemText',
      'CupertinoSystemDisplay',
      '.SF Pro Text',
      '.SF Pro Display',
      'Roboto',
    ]) {
      await (FontLoader(name)..addFont(Future.value(bytes))).load();
    }
  });
  setUp(() {
    biometricAttempts = 0;
    NativeStateStore.persistenceError.value = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('rial/native_state'),
          (call) async => call.method == 'scheduleRateUpdate' ? true : null,
        );
    // The layout test keeps the screen locked after Android cancels its
    // automatic biometric prompt; no real platform dialog should remain open.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/local_auth'),
          (call) async {
            if (call.method == 'authenticate') {
              biometricAttempts++;
              return false;
            }
            if (call.method == 'getAvailableBiometrics') return ['fingerprint'];
            return true;
          },
        );
  });

  for (final size in [const Size(320, 640), const Size(390, 844)]) {
    for (final dark in [false, true]) {
      testWidgets(
        'Calendar last rows and month navigation fit $size dark=$dark',
        (tester) async {
          setViewport(tester, size);
          final boundary = GlobalKey();
          var initial = DateTime(2026, 11, 15);
          DateTime? result;
          await tester.pumpWidget(
            RepaintBoundary(
              key: boundary,
              child: CupertinoApp(
                debugShowCheckedModeBanner: false,
                home: Builder(
                  builder: (context) => CupertinoPageScaffold(
                    child: Center(
                      child: CupertinoButton(
                        onPressed: () async => result = await pickModernDate(
                          context: context,
                          theme: RTheme(dark, 'emerald'),
                          initial: initial,
                        ),
                        child: const Text('Abrir calendario'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Abrir calendario'));
          await tester.pumpAndSettle();
          final last = day('2026-11-30');
          expect(last.hitTestable(), findsOneWidget);
          expect(day('2026-11-31'), findsNothing);
          final lastRect = tester.getRect(last);
          final priorRect = tester.getRect(day('2026-11-23'));
          expect(lastRect.center.dx, closeTo(priorRect.center.dx, .1));
          expect(lastRect.top - priorRect.top, closeTo(44, .1));
          expect(lastRect.height, closeTo(44, .1));
          expect(
            lastRect.bottom,
            lessThanOrEqualTo(
              tester
                  .getRect(find.byKey(const ValueKey('calendar-scroll')))
                  .bottom,
            ),
          );
          await tester.tap(last);
          await tester.pumpAndSettle();
          await capture(
            tester,
            boundary,
            'calendar-november-${size.width.toInt()}-${dark ? 'dark' : 'light'}',
          );
          await tester.tap(find.text('Guardar'));
          await tester.pumpAndSettle();
          expect(result, DateTime(2026, 11, 30));

          // August starts on Saturday and needs six rows, including day 31.
          initial = DateTime(2026, 8, 15);
          await tester.tap(find.text('Abrir calendario'));
          await tester.pumpAndSettle();
          expect(day('2026-08-31').hitTestable(), findsOneWidget);
          expect(
            tester.getCenter(day('2026-08-31')).dx,
            closeTo(tester.getCenter(day('2026-08-24')).dx, .1),
          );
          await tester.tap(day('2026-08-31'));
          await tester.tap(find.text('Guardar'));
          await tester.pumpAndSettle();
          expect(result, DateTime(2026, 8, 31));

          initial = DateTime(2027, 1, 31);
          await tester.tap(find.text('Abrir calendario'));
          await tester.pumpAndSettle();
          await tester.tap(find.byIcon(CupertinoIcons.chevron_left));
          await tester.pumpAndSettle();
          expect(day('2026-12-31').hitTestable(), findsOneWidget);
          for (var i = 0; i < 2; i++) {
            await tester.tap(find.byIcon(CupertinoIcons.chevron_right));
            await tester.pumpAndSettle();
          }
          expect(day('2027-02-28').hitTestable(), findsOneWidget);
          expect(day('2027-02-29'), findsNothing);
          expect(day('2027-02-31'), findsNothing);
          await tester.tap(day('2027-02-28'));
          await tester.tap(find.text('Guardar'));
          await tester.pumpAndSettle();
          expect(result, DateTime(2027, 2, 28));
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'Biometric icon stays beside unlock and above keyboard at $size dark=$dark',
        (tester) async {
          setViewport(tester, size);
          final semantics = tester.ensureSemantics();
          try {
            final boundary = GlobalKey();
            await tester.pumpWidget(
              RepaintBoundary(
                key: boundary,
                child: RialApp(
                  initialState: security.protectedState(dark: dark)
                    ..['biometricEnabled'] = true,
                ),
              ),
            );
            await tester.pumpAndSettle();
            final biometric = find.byKey(const ValueKey('lock-biometric'));
            final unlock = find.widgetWithText(
              PrimaryActionButton,
              'Desbloquear',
            );
            final paintedUnlock = find
                .descendant(of: unlock, matching: find.byType(DecoratedBox))
                .first;
            expect(biometric, findsOneWidget);
            expect(biometricAttempts, 1);
            expect(find.text('Usar biometría'), findsNothing);
            final biometricNode = tester.getSemantics(
              find.bySemanticsLabel('Desbloquear con biometría'),
            );
            expect(
              biometricNode.getSemanticsData().hasFlag(
                ui.SemanticsFlag.isButton,
              ),
              isTrue,
            );
            expect(
              tester.getRect(biometric).left,
              greaterThan(tester.getRect(paintedUnlock).right),
            );
            expect(
              tester.getCenter(biometric).dy,
              closeTo(tester.getCenter(paintedUnlock).dy, .1),
            );
            await tester.tap(biometric);
            await tester.pumpAndSettle();
            expect(biometricAttempts, 2);
            expect(find.byType(LockScreen), findsOneWidget);
            await capture(
              tester,
              boundary,
              'lock-${size.width.toInt()}-${dark ? 'dark' : 'light'}',
            );
            tester.view.viewInsets = const FakeViewPadding(bottom: 260);
            await tester.pumpAndSettle();
            await tester.ensureVisible(unlock);
            await tester.pumpAndSettle();
            expect(unlock.hitTestable(), findsOneWidget);
            expect(biometric.hitTestable(), findsOneWidget);
            expect(
              tester.getRect(biometric).bottom,
              lessThanOrEqualTo(size.height - 260),
            );
            expect(
              tester.getCenter(biometric).dy,
              closeTo(tester.getCenter(paintedUnlock).dy, .1),
            );
            expect(
              tester
                  .widget<CupertinoTextField>(
                    find.byKey(const ValueKey('lock-pin')),
                  )
                  .keyboardType,
              TextInputType.number,
            );
            expect(tester.takeException(), isNull);
            await capture(
              tester,
              boundary,
              'lock-keyboard-${size.width.toInt()}-${dark ? 'dark' : 'light'}',
            );
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pumpAndSettle();
          } finally {
            semantics.dispose();
          }
        },
      );
    }
  }

  testWidgets(
    'Short landscape calendar scrolls to November 30 without losing save',
    (tester) async {
      setViewport(tester, const Size(640, 320));
      DateTime? result;
      await tester.pumpWidget(
        CupertinoApp(
          debugShowCheckedModeBanner: false,
          home: Builder(
            builder: (context) => CupertinoPageScaffold(
              child: CupertinoButton(
                onPressed: () async => result = await pickModernDate(
                  context: context,
                  theme: RTheme(true, 'emerald'),
                  initial: DateTime(2026, 11, 15),
                ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      expect(find.text('Guardar').hitTestable(), findsOneWidget);
      await tester.scrollUntilVisible(
        day('2026-11-30'),
        120,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('calendar-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(day('2026-11-30').hitTestable(), findsOneWidget);
      await tester.tap(day('2026-11-30'));
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(result, DateTime(2026, 11, 30));
      expect(tester.takeException(), isNull);
    },
  );

  for (final width in [320.0, 390.0]) {
    testWidgets(
      'Wally official artwork and debit/credit network identity at $width',
      (tester) async {
        final dynamic app = await fixtures.fixture(tester);
        tester.view.physicalSize = Size(width, 844);
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final wallyCapture = GlobalKey();
        final ordinary = <String, Map<String, dynamic>>{
          'WALLY': {'kind': 'wallet', 'provider': 'WALLY', 'currency': 'USD'},
          'BDV': {'kind': 'national', 'provider': '0102', 'currency': 'VES'},
          'OKX': {'kind': 'wallet', 'provider': 'OKX', 'currency': 'USD'},
        };
        app.pushPage(
          tester.element(find.byType(HomePage)),
          (_) => CupertinoPageScaffold(
            child: SafeArea(
              child: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      for (final entry in ordinary.entries)
                        RepaintBoundary(
                          key: entry.key == 'WALLY'
                              ? wallyCapture
                              : ValueKey('identity-${entry.key}'),
                          child: AccountIdentitySurface(
                            account: entry.value,
                            app: app,
                          ),
                        ),
                      for (final network in ['visa', 'mastercard'])
                        for (final compact in [false, true])
                          BankCardFace(
                            key: ValueKey('$network-$compact'),
                            app: app,
                            compact: compact,
                            account: {
                              'kind': 'credit',
                              'provider': '0102',
                              'currency': 'VES',
                              'cardDesign': 'venezuela',
                              'cardNetwork': network,
                              'cardTier': 'Gold',
                              'creditLimit': 10000.0,
                              'balance': -500.0,
                            },
                          ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(providerName('WALLY'), 'Wally');
        expect(shortProviderName('WALLY'), 'Wally');
        expect(
          accountPrimaryName({'provider': 'WALLY', 'name': 'WallyTech'}),
          'Wally',
        );
        expect(
          accountPrimaryName({
            'provider': 'WALLY',
            'name': 'WallyTech',
            'label': 'Viajes',
          }),
          'Viajes',
        );
        expect(find.textContaining('WallyTech'), findsNothing);
        final wally = find.byKey(wallyCapture);
        final wallyImages = tester.widgetList<Image>(
          find.descendant(of: wally, matching: find.byType(Image)),
        );
        expect(
          wallyImages.any((image) {
            final provider = image.image is ResizeImage
                ? (image.image as ResizeImage).imageProvider
                : image.image;
            return provider is AssetImage &&
                provider.assetName ==
                    'assets/logos/wally_official_wordmark.png';
          }),
          isTrue,
        );
        for (final surface in find.byType(AccountIdentitySurface).evaluate()) {
          expect(
            find.descendant(
              of: find.byWidget(surface.widget),
              matching: find.byType(CardNetworkMark),
            ),
            findsNothing,
          );
        }
        for (final network in ['visa', 'mastercard']) {
          for (final compact in [false, true]) {
            final mark = find.descendant(
              of: find.byKey(ValueKey('$network-$compact')),
              matching: find.byType(CardNetworkMark),
            );
            expect(mark, findsOneWidget);
            expect(tester.widget<CardNetworkMark>(mark).network, network);
          }
        }
        await capture(tester, wallyCapture, 'wally-$width');
        expect(tester.takeException(), isNull);
      },
    );
  }
}
