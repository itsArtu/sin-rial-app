import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rial_flutter/main.dart';

import 'credit_cards_test.dart' as cards;
import 'finance_workflow_test.dart' as fixtures;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('rial/native_state'),
          (call) async => call.method == 'scheduleRateUpdate' ? true : null,
        );
  });

  for (final currency in ['VES', 'USD']) {
    testWidgets(
      '$currency credit purchases discard new and legacy hidden commissions',
      (tester) async {
        final dynamic app = await fixtures.fixture(tester);
        app.saveAccount({
          ...cards.card(currency: currency),
          'creditLimit': 5000.0,
          'balance': 0.0,
          'creditMinimumDue': 0.0,
        });
        final legacy = <String, dynamic>{
          ...fixtures.movement('expense', id: 'purchase', amount: 100),
          'accountId': 'credit',
          'currency': currency,
          'date': formatDateTime(DateTime.now()),
          'category': 'Otro',
          'feeAmount': 20.0,
          'feeMode': 'manual',
          'feeUnit': 'percent',
          'feePercent': 20.0,
          'paymentMethod': 'payment_mobile_p2p',
        };
        app.saveMovement(legacy);
        expect(creditDebt(app.accountById('credit')), 100);
        expect(app.movementById('purchase')['feeAmount'], 0);
        app.deleteMovement(app.movementById('purchase'));
        expect(creditDebt(app.accountById('credit')), 0);

        // Restore a pre-fix purchase, whose 20 commission was already charged.
        app.mutate(() {
          app.accountById('credit')['balance'] = -120.0;
          app.state['movements'] = [Map<String, dynamic>.from(legacy)];
        });
        app.openMovementEditor(
          tester.element(find.byType(HomePage)),
          movement: legacy,
        );
        await tester.pumpAndSettle();
        expect(find.text('Comisión'), findsNothing);
        expect(find.text('Comisión aplicada'), findsNothing);
        expect(find.text('Forma de pago'), findsNothing);
        final dynamic editor = tester.state(find.byType(MovementEditor));
        expect(editor.fee.text, isEmpty);
        // Stale values must also be harmless if they survive an account switch.
        editor.fee.text = '99.00';
        editor.feePercent.text = '99';
        editor.feeMode = 'manual';
        await editor.save();
        await tester.pumpAndSettle();
        expect(find.byType(MovementEditor), findsNothing);
        final saved = app.movementById('purchase');
        expect(saved['feeAmount'], 0);
        expect(saved['feeMode'], 'none');
        expect(saved['feePercent'], isNull);
        expect(saved['feeUnit'], isNull);
        expect(movementDebitAmount(saved), 100);
        expect(creditDebt(app.accountById('credit')), 100);
        expect(app.accountById('a')['balance'], 100);
        expect(app.accountById('b')['balance'], 100);
        app.deleteMovement(saved);
        expect(creditDebt(app.accountById('credit')), 0);
        expect(app.undoLastOperation(), isTrue);
        expect(creditDebt(app.accountById('credit')), 100);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final indexed in [false, true]) {
    testWidgets(
      '${indexed ? 'UVC' : 'Nominal'} card to bank preserves gross, net and reversal',
      (tester) async {
        final dynamic app = await fixtures.fixture(tester);
        app.saveAccount({
          ...cards.card(currency: 'VES'),
          'creditLimit': 10000.0,
          'balance': 0.0,
          'creditMinimumDue': 0.0,
          if (indexed) ...{
            'creditBasis': 'uvc',
            'creditIndex': 2.0,
            'creditIndexDate': '2026-09-16',
          },
        });
        app.mutate(
          () => app.accountById('b').addAll({
            'kind': 'national',
            'provider': '0172',
            'balance': 0.0,
          }),
        );
        Map<String, dynamic> transfer(double sent, double received) => {
          ...fixtures.movement('transfer', id: 'withdrawal', amount: sent),
          'accountId': 'credit',
          'currency': 'VES',
          'targetAccountId': 'b',
          'targetCurrency': 'VES',
          'targetAmount': received,
          'exchangeInput': 'received',
          'feeTreatment': 'deducted',
          // An unrelated old tariff must never replace the entered net amount.
          'feeAmount': 777.0,
          'feePercent': 99.0,
          'feeMode': 'auto',
        };
        app.saveMovement(transfer(3200, 3000));
        final saved = app.movementById('withdrawal');
        expect(creditDebt(app.accountById('credit')), 3200);
        expect(app.accountById('b')['balance'], 3000);
        expect(saved['feeAmount'], 200);
        expect(saved['targetAmount'], 3000);
        expect(saved['feeTreatment'], 'deducted');
        expect(movementDebitAmount(saved), 3200);
        if (indexed) {
          expect(saved['creditSourceUnits'], '-1600');
          app.saveAccount({
            ...Map<String, dynamic>.from(app.accountById('credit')),
            'creditIndex': 3.0,
          }, editingId: 'credit');
          expect(creditDebt(app.accountById('credit')), 4800);
          expect(app.accountById('b')['balance'], 3000);
          expect(app.accountById('credit')['creditLimit'], 10000);
        }
        app.saveMovement(transfer(1600, 1500), editingId: 'withdrawal');
        final expectedDebt = indexed ? 2400 : 1600;
        expect(creditDebt(app.accountById('credit')), expectedDebt);
        expect(app.accountById('b')['balance'], 1500);
        expect(app.movementById('withdrawal')['feeAmount'], 100);
        app.deleteMovement(app.movementById('withdrawal'));
        expect(creditDebt(app.accountById('credit')), 0);
        expect(app.accountById('b')['balance'], 0);
        expect(app.undoLastOperation(), isTrue);
        expect(creditDebt(app.accountById('credit')), expectedDebt);
        expect(app.accountById('b')['balance'], 1500);
        expect(app.undoLastOperation(), isTrue);
        expect(creditDebt(app.accountById('credit')), indexed ? 4800 : 3200);
        expect(app.accountById('b')['balance'], 3000);
        expect(
          () => app.saveMovement(transfer(100, 101), editingId: 'withdrawal'),
          throwsFormatException,
        );
        expect(
          () => app.saveMovement(transfer(100, 0), editingId: 'withdrawal'),
          throwsFormatException,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Transfer picker accepts a credit source and keeps manual amounts independent',
    (tester) async {
      final dynamic app = await fixtures.fixture(tester);
      app.saveAccount({
        ...cards.card(currency: 'VES'),
        'creditLimit': 10000.0,
        'balance': 0.0,
        'creditMinimumDue': 0.0,
      });
      app.mutate(() {
        app.accountById('b').addAll({
          'kind': 'national',
          'provider': '0172',
          'balance': 0.0,
        });
        app.rawList('accounts').add({
          'id': 'benefit',
          'kind': 'benefit',
          'provider': 'CESTATICKET',
          'benefitType': 'integral',
          'currency': 'VES',
          'balance': 0.0,
        });
      });
      app.openMovementEditor(
        tester.element(find.byType(HomePage)),
        defaultType: 'transfer',
        defaultAccountId: 'a', // USD must not hide the VES card as an origin.
        defaultTargetAccountId: 'b',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('composer-account')));
      await tester.pumpAndSettle();
      expect(find.text('Cuentas y tarjetas'), findsOneWidget);
      expect(find.textContaining('Tarjeta de crédito ·'), findsOneWidget);
      await tester.tap(
        find.text(accountPrimaryName(app.accountById('credit'))),
      );
      await tester.pumpAndSettle();
      final dynamic editor = tester.state(find.byType(MovementEditor));
      expect(editor.accountId, 'credit');
      expect(editor.targetId, 'b');
      expect(editor.usesReceivedAmount, isTrue);
      expect(
        find.byKey(const ValueKey('transfer-received-amount')),
        findsOneWidget,
      );
      expect(find.text('Monto cargado a la tarjeta'), findsOneWidget);
      expect(find.text('Monto recibido en la cuenta'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('composer-target')));
      await tester.pumpAndSettle();
      expect(find.text('Cestaticket'), findsNothing);
      expect(find.textContaining('Tarjeta de crédito ·'), findsNothing);
      expect(find.text('Destino'), findsOneWidget);
      await tester.tap(find.text('Destino'));
      await tester.pumpAndSettle();
      final sent = tester.widget<ComposerAmount>(
        find.byKey(const ValueKey('composer-amount')),
      );
      final received = tester.widget<ComposerAmount>(
        find.byKey(const ValueKey('transfer-received-amount')),
      );
      sent.controller.text = '3200.00';
      sent.onChanged('3200.00');
      received.controller.text = '3000.00';
      received.onChanged('3000.00');
      await tester.pumpAndSettle();
      sent.controller.text = '3300.00';
      sent.onChanged('3300.00');
      await tester.pumpAndSettle();
      expect(parseAmount(received.controller.text), 3000);
      sent.controller.text = '3200.00';
      sent.onChanged('3200.00');
      await tester.pumpAndSettle();
      expect(find.text('Comisión por diferencia'), findsOneWidget);
      expect(find.text('Comisión automática'), findsNothing);
      await editor.save();
      await tester.pumpAndSettle();
      expect(find.byType(MovementEditor), findsNothing);
      expect(creditDebt(app.accountById('credit')), 3200);
      expect(app.accountById('b')['balance'], 3000);
      expect(app.maps('movements').single['feeAmount'], 200);
      expect(tester.takeException(), isNull);
    },
  );
}
