import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'movement_time_test.dart' as clock;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final locale in [const Locale('es', 'ES'), const Locale('en', 'GB')]) {
    for (final system24 in [false, true]) {
      testWidgets('Clock keeps AM/PM in $locale system24=$system24', (
        tester,
      ) async {
        DateTime? result;
        await clock.openPicker(
          tester,
          locale: locale,
          system24Hour: system24,
          initial: DateTime(2026, 12, 2, 21, 35),
          onSelected: (time) => result = time,
        );
        final picker = tester.element(find.byType(TimePickerDialog));
        final labels = MaterialLocalizations.of(picker);
        expect(find.text(labels.anteMeridiemAbbreviation), findsOneWidget);
        expect(find.text(labels.postMeridiemAbbreviation), findsOneWidget);
        expect(find.text('21'), findsNothing);
        await clock.enterInputMode(tester);
        for (final input in tester.widgetList<TextField>(
          find.byType(TextField),
        )) {
          expect(input.keyboardType, TextInputType.number);
        }
        await tester.enterText(clock.hourInput, '12');
        await tester.enterText(clock.minuteInput, '05');
        await tester.tap(find.text(labels.anteMeridiemAbbreviation));
        await tester.tap(find.text('Aceptar'));
        await tester.pumpAndSettle();
        expect(result, DateTime(2026, 12, 2, 0, 5));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
