import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' as material;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rial_flutter/main.dart';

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

  for (final dark in [false, true]) {
    testWidgets(
      'Cyan calendar selected day and save label retain readable contrast dark=$dark',
      (tester) async {
        final dynamic app = await fixtures.fixture(tester);
        final theme = RTheme(dark, 'cyan');
        pickModernDate(
          context: tester.element(find.byType(HomePage)),
          theme: theme,
          initial: DateTime(2026, 11, 30),
        );
        await tester.pumpAndSettle();
        final selectedDay = find.descendant(
          of: find.byKey(const ValueKey('calendar-day-2026-11-30')),
          matching: find.byType(Text),
        );
        for (final label in [selectedDay, find.text('Guardar')]) {
          final foreground = tester
              .widget<Text>(label)
              .style!
              .color!
              .computeLuminance();
          final background = theme.accent.computeLuminance();
          final contrast = foreground > background
              ? (foreground + .05) / (background + .05)
              : (background + .05) / (foreground + .05);
          expect(contrast, greaterThanOrEqualTo(4.5));
        }
        app.rootNavigatorKey.currentState.pop();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'Custom movement date range closes its first calendar before opening the second',
    (tester) async {
      final dynamic app = await fixtures.fixture(tester);
      MovementFilter? filter;
      app.pushPage(
        tester.element(find.byType(HomePage)),
        (_) => CupertinoPageScaffold(
          child: SafeArea(
            child: MovementFilterControls(
              app: app,
              mode: MovementHistoryMode.all,
              onChanged: (value) => filter = value,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final dynamic controls = tester.state(
        find.byType(MovementFilterControls),
      );
      controls.start = DateTime(2026, 11, 1);
      controls.end = DateTime(2026, 11, 30);
      final Future<void> selection = controls.dates('Personalizado');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('calendar-day-2026-11-10')));
      await tester.pump();
      await tester.tap(find.text('Guardar'));
      await tester.pump();
      // Inspect every intervening frame, not just the final settled dialogs.
      for (var elapsed = 0; elapsed < 240; elapsed += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(
          find.text('Seleccionar fecha').evaluate().length,
          lessThanOrEqualTo(1),
        );
      }
      await tester.pumpAndSettle();
      expect(find.text('Seleccionar fecha'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('calendar-day-2026-11-20')));
      await tester.pump();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      await selection;
      expect(filter!.start, DateTime(2026, 11, 10));
      expect(filter!.end, DateTime(2026, 11, 20));
      expect(find.text('Seleccionar fecha'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Date to time selection never exposes both dialogs and preserves the selected day and PM time',
    (tester) async {
      final dynamic app = await fixtures.fixture(tester);
      DateTime? selected;
      final selection = showModernDateTimePicker(
        tester.element(find.byType(HomePage)),
        theme: app.theme,
        initial: DateTime(2026, 11, 23, 20, 35),
        onSelected: (value) => selected = value,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('calendar-day-2026-11-30')));
      await tester.pump();
      await tester.tap(find.text('Guardar'));
      await tester.pump();
      for (var elapsed = 0; elapsed < 280; elapsed += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        final dialogs =
            find.text('Seleccionar fecha').evaluate().length +
            find.byType(material.TimePickerDialog).evaluate().length;
        expect(dialogs, lessThanOrEqualTo(1));
      }
      await tester.pumpAndSettle();
      expect(find.byType(material.TimePickerDialog), findsOneWidget);
      await tester.tap(find.text('Aceptar'));
      await tester.pumpAndSettle();
      await selection;
      expect(selected, DateTime(2026, 11, 30, 20, 35));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
