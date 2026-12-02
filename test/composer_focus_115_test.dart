import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' as material;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rial_flutter/main.dart';

import 'finance_workflow_test.dart' as fixtures;

Finder description(dynamic editor) => find.byWidgetPredicate(
  (widget) => widget is CupertinoTextField && widget.controller == editor.desc,
);

Future<dynamic> openTransfer(
  WidgetTester tester,
  Size size, {
  bool dark = false,
}) async {
  final dynamic app = await fixtures.fixture(tester);
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = 1.3;
  addTearDown(tester.view.resetViewInsets);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  app.mutate(() {
    app.state['darkMode'] = dark;
    app.accountById('a').addAll({
      'kind': 'wallet',
      'provider': 'WALLY',
      'label': 'Origen USD',
      'balance': 10000.0,
    });
    app.accountById('b').addAll({
      'kind': 'wallet',
      'provider': 'ZINLI',
      'label': 'Destino USD',
      'currency': 'USD',
      'balance': 0.0,
    });
    app.rawList('accounts').addAll([
      {
        'id': 'c',
        'kind': 'wallet',
        'provider': 'PAYPAL',
        'label': 'Otro origen',
        'currency': 'USD',
        'balance': 10000.0,
      },
      {
        'id': 'd2',
        'kind': 'wallet',
        'provider': 'BINANCE',
        'label': 'Otro destino',
        'currency': 'USD',
        'balance': 0.0,
      },
    ]);
  });
  app.openMovementEditor(
    tester.element(find.byType(HomePage)),
    defaultType: 'transfer',
    defaultAccountId: 'a',
    defaultTargetAccountId: 'b',
    defaultAmount: 3200.0,
    defaultDate: formatDateTime(DateTime(2026, 11, 23, 15, 47)),
  );
  await tester.pumpAndSettle();
  return app;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('rial/native_state'),
          (call) async => call.method == 'scheduleRateUpdate' ? true : null,
        );
  });

  for (final size in [
    const Size(320, 640),
    const Size(360, 780),
    const Size(390, 844),
  ]) {
    for (final dark in [false, true]) {
      testWidgets(
        'Transfer description retains its editing session through keyboard frames at $size dark=$dark',
        (tester) async {
          final dynamic app = await openTransfer(tester, size, dark: dark);
          final dynamic editor = tester.state(find.byType(MovementEditor));
          editor.receivedAmount.text = '3000.00';
          await tester.ensureVisible(description(editor));
          await tester.tap(description(editor));
          await tester.pumpAndSettle();
          expect(editor.descriptionFocus.hasFocus, isTrue);
          expect(tester.testTextInput.isVisible, isTrue);
          final input = find.descendant(
            of: description(editor),
            matching: find.byType(EditableText),
          );
          final originalSession = tester.state<EditableTextState>(input);
          const editing = TextEditingValue(
            text: 'Alquiler de diciembre',
            selection: TextSelection.collapsed(offset: 8),
            composing: TextRange(start: 0, end: 8),
          );
          tester.testTextInput.updateEditingValue(editing);
          await tester.pump();
          for (final bottom in [24.0, 120.0, 260.0, 320.0]) {
            tester.view.viewInsets = FakeViewPadding(bottom: bottom);
            await tester.pump(const Duration(milliseconds: 80));
            expect(
              editor.descriptionFocus.hasFocus,
              isTrue,
              reason: 'IME inset $bottom',
            );
            expect(
              tester.state<EditableTextState>(input),
              same(originalSession),
            );
            expect(tester.testTextInput.isVisible, isTrue);
            expect(editor.desc.value, editing);
          }
          // Live rate/account refresh rebuilds the editor while Android still owns
          // the same composing range and text selection.
          app.mutate(() => app.accountById('a')['balance'] = 9999.0);
          await tester.pumpAndSettle();
          expect(tester.state<EditableTextState>(input), same(originalSession));
          expect(editor.descriptionFocus.hasFocus, isTrue);
          expect(editor.desc.value, editing);
          tester.testTextInput.enterText('Alquiler de diciembre y servicios');
          await tester.pump();
          expect(editor.desc.text, 'Alquiler de diciembre y servicios');
          expect(parseAmount(editor.amount.text), 3200);
          expect(parseAmount(editor.receivedAmount.text), 3000);
          expect(find.byType(ComposerKeypad), findsNothing);
          expect(
            find.byKey(const ValueKey('movement-editor-save')).hitTestable(),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        },
      );
    }
  }

  testWidgets(
    'Description, amount keypad and account changes keep entered transfer data',
    (tester) async {
      await openTransfer(tester, const Size(390, 844));
      final dynamic editor = tester.state(find.byType(MovementEditor));
      editor.receivedAmount.text = '3000.00';
      await tester.ensureVisible(description(editor));
      await tester.tap(description(editor));
      await tester.pumpAndSettle();
      tester.testTextInput.enterText('Reserva de diciembre');
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(editor.descriptionFocus.hasFocus, isTrue);
      final sent = find.byKey(const ValueKey('amount-input-Monto'));
      await tester.ensureVisible(sent);
      await tester.tap(sent);
      await tester.pump();
      expect(editor.descriptionFocus.hasFocus, isFalse);
      expect(
        tester.widget<CupertinoTextField>(sent).keyboardType,
        TextInputType.none,
      );
      tester.view.viewInsets = const FakeViewPadding();
      await tester.pumpAndSettle();
      expect(find.byType(ComposerKeypad), findsOneWidget);
      final keypad = tester.widget<ComposerKeypad>(find.byType(ComposerKeypad));
      keypad.onKey('clear');
      for (final digit in ['3', '3', '0', '0']) {
        keypad.onKey(digit);
      }
      await tester.pumpAndSettle();
      expect(parseAmount(editor.amount.text), 3300);
      expect(parseAmount(editor.receivedAmount.text), 3000);
      final received = find.byKey(
        const ValueKey('amount-input-Monto recibido'),
      );
      await tester.ensureVisible(received);
      await tester.tap(received);
      await tester.pumpAndSettle();
      final receivedKeypad = tester.widget<ComposerKeypad>(
        find.byType(ComposerKeypad),
      );
      receivedKeypad.onKey('clear');
      for (final digit in ['3', '1', '0', '0']) {
        receivedKeypad.onKey(digit);
      }
      await tester.pumpAndSettle();
      expect(parseAmount(editor.amount.text), 3300);
      expect(parseAmount(editor.receivedAmount.text), 3100);
      for (final selection in [
        ('composer-account', 'Otro origen'),
        ('composer-target', 'Otro destino'),
      ]) {
        final field = find.byKey(ValueKey(selection.$1));
        await tester.ensureVisible(field);
        await tester.tap(field);
        await tester.pumpAndSettle();
        await tester.tap(find.text(selection.$2));
        await tester.pumpAndSettle();
      }
      expect(editor.accountId, 'c');
      expect(editor.targetId, 'd2');
      expect(editor.desc.text, 'Reserva de diciembre');
      expect(parseAmount(editor.amount.text), 3300);
      expect(parseAmount(editor.receivedAmount.text), 3100);
      await tester.ensureVisible(description(editor));
      await tester.tap(description(editor));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(editor.descriptionFocus.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
      tester.testTextInput.enterText('Reserva de diciembre confirmada');
      await tester.pump();
      expect(editor.desc.text, 'Reserva de diciembre confirmada');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Date chip changes only the day and preserves hours and minutes',
    (tester) async {
      await openTransfer(tester, const Size(390, 844));
      final dynamic editor = tester.state(find.byType(MovementEditor));
      for (final time in [(0, 5), (12, 7), (15, 47), (23, 59)]) {
        editor.changeMovementDate(DateTime(2026, 11, 23, time.$1, time.$2));
        await tester.pumpAndSettle();
        final date = find.byKey(const ValueKey('composer-date'));
        await tester.ensureVisible(date);
        await tester.tap(date);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('calendar-day-2026-11-30')));
        await tester.tap(find.text('Guardar'));
        await tester.pumpAndSettle();
        expect(find.byType(material.TimePickerDialog), findsNothing);
        expect(
          parseMovementDate(editor.date),
          DateTime(2026, 11, 30, time.$1, time.$2),
        );
        expect(parseAmount(editor.amount.text), 3200);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
