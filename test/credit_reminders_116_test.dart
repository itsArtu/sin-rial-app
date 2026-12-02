import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rial_flutter/main.dart';

import 'credit_cards_test.dart' as cards;
import 'finance_workflow_test.dart' as fixtures;

Map<String, dynamic> credit({int due = 31, int cut = 15}) =>
    cards.card(currency: 'VES')..addAll({
      'provider': '0102',
      'label': 'Mi tarjeta',
      'balance': -100.0,
      'creditMinimumDue': 30.0,
      'dueDay': due,
      'cutDay': cut,
    });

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
    'Payment notices cross December into January without moving stored dates',
    () {
      final card = credit(due: 1);
      final notice = upcomingCreditNotices([
        card,
      ], now: DateTime(2026, 12, 30, 23, 59)).single;
      expect(notice.label, 'Pago en 2 días');
      expect(notice.date, DateTime.utc(2027, 1, 1));
      expect(card['dueDay'], 1);
    },
  );

  for (final date in [
    DateTime(2026, 2, 28),
    DateTime(2028, 2, 29),
    DateTime(2026, 11, 30),
  ]) {
    test('Month-end notice includes $date even when day 31 was configured', () {
      final notice = upcomingCreditNotices([credit()], now: date).single;
      expect(notice.label, 'Pago hoy');
      expect(notice.date.day, date.day);
    });
  }

  test(
    'Notice windows omit settled, non-credit and distant dates and sort by day',
    () {
      final due = credit(due: 5, cut: 15);
      final cutoff = credit(due: 20, cut: 3)..['id'] = 'second';
      final settled = credit(due: 2)..['balance'] = 0;
      final normal = credit(due: 2)..['kind'] = 'national';
      final notices = upcomingCreditNotices([
        due,
        settled,
        normal,
        credit(due: 20),
        cutoff,
      ], now: DateTime(2026, 12, 2));
      expect(notices.map((n) => n.label), ['Corte mañana', 'Pago en 3 días']);
      expect(
        upcomingCreditNotices([credit(due: 1)], now: DateTime(2026, 12, 2)),
        isEmpty,
      );
    },
  );

  for (final dark in [true, false]) {
    testWidgets(
      'Wallet notices fit small screens, hide amounts and update after payment dark=$dark',
      (tester) async {
        final dynamic app = await fixtures.fixture(tester);
        tester.view.physicalSize = const Size(320, 640);
        final today = DateTime.now();
        final card = credit(due: today.day, cut: today.day);
        app.mutate(() {
          app.state['darkMode'] = dark;
          app.state['hideAmounts'] = true;
          app.state['accounts'] = [card];
        });
        app.pushPage(
          tester.element(find.byType(HomePage)),
          (BuildContext context) => CupertinoPageScaffold(
            child: MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.3)),
              child: ListView(
                padding: const EdgeInsets.all(18),
                children: [CreditWalletNotices(app: app)],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Venezuela · Pago hoy'), findsOneWidget);
        expect(find.text('Venezuela · Corte hoy'), findsOneWidget);
        expect(find.textContaining('Mi tarjeta'), findsNothing);
        expect(find.textContaining('30,00'), findsNothing);
        expect(tester.takeException(), isNull);
        app.mutate(() => app.accountById(card['id'])['balance'] = 0.0);
        await tester.pumpAndSettle();
        expect(find.text('Venezuela · Pago hoy'), findsNothing);
        expect(
          find.textContaining('Sin cortes ni pagos próximos.'),
          findsOneWidget,
        );
      },
    );
  }

  testWidgets('Card reminder toggle and time keep movement notices disabled', (
    tester,
  ) async {
    final dynamic app = await fixtures.fixture(tester);
    app.mutate(() {
      app.state['dailyMovementReminderEnabled'] = false;
      app.state['accounts'] = [credit(due: DateTime.now().day)];
    });
    app.pushPage(
      tester.element(find.byType(HomePage)),
      (_) => CreditReminderSettingsPage(app: app),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cortes y pagos'));
    await tester.pumpAndSettle();
    expect(app.state['creditRemindersEnabled'], false);
    await tester.tap(find.text('Cortes y pagos'));
    await tester.pumpAndSettle();
    expect(app.state['creditRemindersEnabled'], true);
    await tester.tap(find.textContaining('Hora del aviso ·'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    expect(app.state['dailyMovementReminderEnabled'], false);
    expect(tester.takeException(), isNull);
  });
}
