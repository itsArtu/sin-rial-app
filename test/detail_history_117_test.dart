import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rial_flutter/main.dart';

import 'credit_cards_test.dart' as cards;
import 'finance_workflow_test.dart' as fixtures;

String financeSnapshot(dynamic app) => jsonEncode({
  'accounts': app.maps('accounts'),
  'movements': app.maps('movements'),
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

  for (final credit in [false, true]) {
    testWidgets(
      '${credit ? 'Credit' : 'Bank'} detail lazily renders 10000 records and preserves cancelled edits',
      (tester) async {
        final dynamic app = await fixtures.fixture(tester);
        final account = credit
            ? (cards.card(currency: 'VES')..addAll({
                'label': '',
                'creditLimit': 20000.0,
                'balance': -8998.0,
              }))
            : <String, dynamic>{
                'id': 'bank',
                'kind': 'national',
                'provider': '0172',
                'currency': 'VES',
                'balance': 10000.0,
                'bankAccountType': 'current',
              };
        app.saveAccount(account);
        final accountId = account['id'].toString();
        final now = DateTime.now();
        final current = DateTime(now.year, now.month, 20, 12);
        final previous = DateTime(now.year, now.month - 1, 20, 12);
        app.mutate(() {
          app.state['movements'] = List.generate(10000, (i) {
            final incoming = i == 0;
            return <String, dynamic>{
              'id': 'history-$i',
              'type': incoming ? 'transfer' : 'expense',
              'accountId': incoming || i >= 9000 ? 'b' : accountId,
              if (incoming) ...{
                'targetAccountId': accountId,
                'targetAmount': 1.0,
                'targetCurrency': 'VES',
              },
              'amount': 1.0,
              'currency': 'VES',
              'feeAmount': 0.0,
              'category': 'Otro',
              'description': 'Registro ${i.toString().padLeft(5, '0')}',
              'date': formatDateTime(
                i >= 8000 && i < 9000
                    ? previous.subtract(Duration(minutes: i - 8000))
                    : current.subtract(Duration(minutes: i)),
              ),
              'rate': 10.0,
            };
          });
        });
        final before = financeSnapshot(app);
        final prefix = credit ? 'credit' : 'account';
        app.pushPage(
          tester.element(find.byType(HomePage)),
          (_) => credit
              ? CreditCardDetailPage(app: app, cardId: accountId)
              : AccountDetailPage(app: app, account: account),
        );
        await tester.pumpAndSettle();
        final page = find.byType(
          credit ? CreditCardDetailPage : AccountDetailPage,
        );
        final history = tester.widget<SliverList>(
          find.byKey(ValueKey('$prefix-detail-history')),
        );
        expect(history.delegate, isA<SliverChildBuilderDelegate>());
        expect(history.delegate.estimatedChildCount, credit ? 8000 : 9000);
        final tiles = find.descendant(
          of: page,
          matching: find.byType(MovementTile),
        );
        final initialTiles = tiles.evaluate().length;
        expect(initialTiles, lessThan(40));
        expect(
          find.byKey(ValueKey('$prefix-history-history-9999')),
          findsNothing,
        );
        final scroll = tester.state<ScrollableState>(
          find.descendant(
            of: find.byKey(ValueKey('$prefix-detail-scroll')),
            matching: find.byType(Scrollable),
          ),
        );
        final lastId = credit ? 'history-7999' : 'history-8999';
        final last = find.byKey(ValueKey('$prefix-history-$lastId'));
        // Variable-height slivers refine their total extent after measuring a
        // new region. Revisit the end until that estimate settles.
        for (var attempt = 0; attempt < 8; attempt++) {
          scroll.position.jumpTo(scroll.position.maxScrollExtent);
          await tester.pumpAndSettle();
          if (last.evaluate().isNotEmpty) break;
        }
        expect(last, findsOneWidget);
        final finalTiles = tiles.evaluate().length;
        expect(finalTiles, lessThan(40));
        debugPrint(
          'HISTORY117 $prefix: 10000 total, '
          '${history.delegate.estimatedChildCount} matching, '
          '$initialTiles initially mounted, $finalTiles mounted at end.',
        );
        expect(tester.widget<MovementTile>(last).movement['id'], lastId);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(last);
        final historyOffset = scroll.position.pixels;
        await tester.tap(last);
        await tester.pumpAndSettle();
        expect(find.byType(MovementDetailPage), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('edit-movement')));
        await tester.pumpAndSettle();
        final dynamic editor = tester.state(find.byType(MovementEditor));
        expect(editor.widget.movement['id'], lastId);
        editor.desc.text = 'Cambio que se cancela';
        Navigator.of(tester.element(find.byType(MovementEditor))).pop();
        await tester.pumpAndSettle();
        expect(financeSnapshot(app), before);
        Navigator.of(tester.element(find.byType(MovementDetailPage))).pop();
        await tester.pumpAndSettle();
        expect(last, findsOneWidget);
        expect(scroll.position.pixels, closeTo(historyOffset, 1));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('Savings actions have explicit spacing before Edit target', (
    tester,
  ) async {
    final dynamic app = await fixtures.fixture(tester);
    app.pushPage(
      tester.element(find.byType(HomePage)),
      (_) => SavingFundDetailsPage(
        app: app,
        fundKey: 'general',
        title: 'Ahorros',
        icon: CupertinoIcons.money_dollar_circle,
      ),
    );
    await tester.pumpAndSettle();
    final edit = find.widgetWithText(SecondaryActionButton, 'Editar objetivo');
    final withdraw = find.widgetWithText(SecondaryActionButton, 'Retirar');
    final add = find.widgetWithText(PrimaryActionButton, 'Agregar');
    expect(
      tester.getRect(edit).top - tester.getRect(add).bottom,
      greaterThanOrEqualTo(16),
    );
    expect(
      tester.getRect(edit).top - tester.getRect(withdraw).bottom,
      greaterThanOrEqualTo(16),
    );
    await tester.tap(edit);
    await tester.pumpAndSettle();
    expect(find.byType(SavingsTargetEditorPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
