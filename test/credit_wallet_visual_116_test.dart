import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rial_flutter/main.dart';

import 'credit_cards_test.dart' as cards;
import 'credit_home_116_test.dart' show capture116;

// Capture real routes with a deterministic, explicitly mocked quote; these
// fixtures do not query the BCV or modify a user's accounts.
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
    testWidgets('Real wallet, notices and detail visual at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final now = DateTime.now();
      final quoteDay = creditIndexDay(now).toIso8601String();
      final state = defaultState()
        ..addAll({
          'onboardingComplete': true,
          'securitySetupComplete': true,
          'creditIndexQuotes': [
            {'index': '4.55692153', 'date': quoteDay},
          ],
          'creditIndexCheckedAt': now.toIso8601String(),
          'creditIndexFetchStatus': 'ok',
          'creditRemindersEnabled': true,
          'accounts': [
            cards.card(currency: 'VES')..addAll({
              'id': 'venezuela',
              'provider': '0102',
              'label': '',
              'cardDesign': 'venezuela',
              'cardNetwork': 'visa',
              'creditLimit': 10000.0,
              'balance': -1250.0,
              'creditMinimumDue': 125.0,
              'cutDay': 18,
              'dueDay': (now.day + 2).clamp(1, 28),
              'lastFour': '5842',
            }),
            cards.card(currency: 'VES')..addAll({
              'id': 'bancaribe',
              'provider': '0114',
              'label': '',
              'cardDesign': 'bancaribe',
              'cardNetwork': 'mastercard',
              'creditLimit': 12000.0,
              'balance': -2300.0,
              'creditMinimumDue': 230.0,
              'cutDay': now.day,
              'dueDay': 20,
              'lastFour': '3916',
            }),
            cards.card(currency: 'VES')..addAll({
              'id': 'bancamiga',
              'provider': '0172',
              'label': '',
              'cardDesign': 'bancamiga',
              'cardNetwork': 'mastercard',
              'creditLimit': 14000.0,
              'balance': -4556.92,
              'creditMinimumDue': 455.69,
              'creditBasis': 'uvc',
              'creditIndex': '4.55692153',
              'creditIndexDate': quoteDay,
              'creditUnits': '-1000',
              'cutDay': 15,
              'dueDay': 28,
              'lastFour': '4269',
            }),
          ],
          'movements': <Map<String, dynamic>>[],
          'debts': <Map<String, dynamic>>[],
        });
      final boundary = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: RialApp(initialState: state),
        ),
      );
      await tester.pumpAndSettle();
      final dynamic app = tester.state(find.byType(RialApp));
      app.pushPage(
        tester.element(find.byType(HomePage)),
        (_) => CreditCardsPage(app: app),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CreditWalletView), findsOneWidget);
      expect(find.text('1 UVC = Bs. 4,55692153'), findsOneWidget);
      expect(find.byType(RialLoadingIndicator), findsNothing);
      expect(
        tester.widget<BankCardFace>(find.byType(BankCardFace)).account['id'],
        'bancamiga',
      );
      await capture116(
        tester,
        boundary,
        'wallet-real-${width.toInt()}-selected-3',
      );
      final scroll = find
          .descendant(
            of: find.byType(CreditWalletView),
            matching: find.byType(Scrollable),
          )
          .first;
      final position = tester.state<ScrollableState>(scroll).position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(find.text('Cortes y pagos'), findsOneWidget);
      await capture116(
        tester,
        boundary,
        'wallet-real-${width.toInt()}-notices-3',
      );
      position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('wallet-card-bancaribe')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(
        tester.widget<BankCardFace>(find.byType(BankCardFace)).account['id'],
        'bancaribe',
      );
      await capture116(
        tester,
        boundary,
        'wallet-real-${width.toInt()}-selected-2',
      );
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      await capture116(
        tester,
        boundary,
        'wallet-real-${width.toInt()}-notices-2',
      );
      await tester.ensureVisible(find.text('Detalles'));
      await tester.tap(find.text('Detalles'));
      await tester.pumpAndSettle();
      expect(find.byType(CreditCardDetailPage), findsOneWidget);
      await capture116(
        tester,
        boundary,
        'wallet-real-${width.toInt()}-detail-bancaribe',
      );
      expect(tester.takeException(), isNull);
    });
  }
}
