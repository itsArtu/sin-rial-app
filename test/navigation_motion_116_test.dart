import 'package:flutter/cupertino.dart';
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

  for (final reduced in [false, true]) {
    testWidgets(
      'Rapid tab changes preserve drafts and scroll, with only the current page interactive reduced=$reduced',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final text = List.generate(3, (_) => TextEditingController());
        final scroll = List.generate(3, (_) => ScrollController());
        final taps = [0, 0, 0];
        var index = 0;
        late StateSetter update;
        try {
          await tester.pumpWidget(
            CupertinoApp(
              home: MediaQuery(
                data: MediaQueryData(disableAnimations: reduced),
                child: StatefulBuilder(
                  builder: (context, setState) {
                    update = setState;
                    return RetainedTabTransition(
                      index: index,
                      children: [
                        for (var i = 0; i < 3; i++)
                          ColoredBox(
                            color: CupertinoColors.white,
                            child: Column(
                              children: [
                                CupertinoTextField(
                                  key: ValueKey('draft-$i'),
                                  controller: text[i],
                                ),
                                PressFeedback(
                                  onTap: () => taps[i]++,
                                  child: SizedBox(
                                    height: 48,
                                    width: double.infinity,
                                    child: Text('Abrir sección $i'),
                                  ),
                                ),
                                Expanded(
                                  child: ListView.builder(
                                    controller: scroll[i],
                                    itemExtent: 50,
                                    itemCount: 50,
                                    itemBuilder: (_, n) => Text('Fila $i-$n'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          );
          final original = tester.state<EditableTextState>(
            find.byType(EditableText),
          );
          await tester.enterText(
            find.byKey(const ValueKey('draft-0')),
            'Mi descripción pendiente',
          );
          scroll[0].jumpTo(180);
          for (final next in [2, 1, 0]) {
            update(() => index = next);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 48));
          }
          // The return trip goes to a lower stack index while still animating.
          // It must paint and accept taps above the previous page, not below it.
          await tester.tap(find.text('Abrir sección 0'));
          expect(taps, [1, 0, 0]);
          final accessibleLabels = tester.semantics
              .simulatedAccessibilityTraversal()
              .map((node) => node.label);
          expect(accessibleLabels, contains('Abrir sección 0'));
          expect(accessibleLabels, isNot(contains('Abrir sección 1')));
          expect(accessibleLabels, isNot(contains('Abrir sección 2')));
          expect(
            tester.state<EditableTextState>(
              find.descendant(
                of: find.byKey(const ValueKey('draft-0')),
                matching: find.byType(EditableText),
              ),
            ),
            same(original),
          );
          expect(text[0].text, 'Mi descripción pendiente');
          expect(scroll[0].offset, 180);
          await tester.pumpAndSettle();
          expect(tester.binding.transientCallbackCount, 0);
          expect(tester.takeException(), isNull);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          for (final controller in text) {
            controller.dispose();
          }
          for (final controller in scroll) {
            controller.dispose();
          }
          semantics.dispose();
        }
      },
    );
  }

  testWidgets(
    'A covered source cannot open duplicate pages and can reopen after back',
    (tester) async {
      final dynamic app = await fixtures.fixture(tester);
      final source = tester.element(find.byType(HomePage));
      Widget destination(BuildContext context) => const CupertinoPageScaffold(
        child: Center(child: Text('Destino único')),
      );
      app.pushPage(source, destination);
      app.pushPage(source, destination);
      await tester.pumpAndSettle();
      expect(find.text('Destino único', skipOffstage: false), findsOneWidget);
      app.rootNavigatorKey.currentState.pop();
      await tester.pumpAndSettle();
      expect(find.byType(HomePage), findsOneWidget);
      app.pushPage(source, destination);
      await tester.pumpAndSettle();
      expect(find.text('Destino único'), findsOneWidget);
      app.rootNavigatorKey.currentState.pop();
      await tester.pumpAndSettle();
      expect(find.byType(HomePage), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Quick actions close before navigation, ignore a second tap and reopen after cancel',
    (tester) async {
      final dynamic app = await fixtures.fixture(tester);
      final source = tester.element(find.byType(HomePage));
      var calls = 0;
      var overlayStillPresent = false;
      void openMenu() => showQuickActionMenu(
        source,
        app: app,
        actions: [
          ModernSheetAction(
            title: 'Abrir destino',
            icon: CupertinoIcons.arrow_right,
            onPressed: () {
              calls++;
              overlayStillPresent = find
                  .byType(QuickActionMenu)
                  .evaluate()
                  .isNotEmpty;
              app.pushPage(
                source,
                (_) => const CupertinoPageScaffold(
                  child: Center(child: Text('Destino desde menú')),
                ),
              );
            },
          ),
        ],
      );
      openMenu();
      await tester.pumpAndSettle();
      app.rootNavigatorKey.currentState.pop();
      await tester.pumpAndSettle();
      expect(calls, 0);
      openMenu();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Abrir destino'));
      // The closing route intentionally stops accepting the second tap.
      await tester.tap(find.text('Abrir destino'), warnIfMissed: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(calls, 0);
      expect(find.text('Destino desde menú'), findsNothing);
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(overlayStillPresent, false);
      expect(
        find.text('Destino desde menú', skipOffstage: false),
        findsOneWidget,
      );
      app.rootNavigatorKey.currentState.pop();
      await tester.pumpAndSettle();
      openMenu();
      await tester.pumpAndSettle();
      expect(find.text('Abrir destino'), findsOneWidget);
      app.rootNavigatorKey.currentState.pop();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Debt submenu finishes closing before opening one editor', (
    tester,
  ) async {
    final dynamic app = await fixtures.fixture(tester);
    final source = tester.element(find.byType(HomePage));
    showQuickActionMenu(source, app: app, debtsOnly: true);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Presté dinero'));
    await tester.tap(find.text('Presté dinero'), warnIfMissed: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.byType(DebtEditorPage), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byType(QuickActionMenu), findsNothing);
    expect(find.byType(DebtEditorPage, skipOffstage: false), findsOneWidget);
    expect(
      tester.widget<DebtEditorPage>(find.byType(DebtEditorPage)).initialFlow,
      'lent',
    );
    app.rootNavigatorKey.currentState.pop();
    await tester.pumpAndSettle();
    expect(find.byType(HomePage), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('The home action menu cannot reopen over its closing overlay', (
    tester,
  ) async {
    final dynamic app = await fixtures.fixture(tester);
    final source = tester.element(find.byType(HomePage));
    app.showQuickActions(source);
    await tester.pumpAndSettle();
    app.rootNavigatorKey.currentState.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    app.showQuickActions(source);
    await tester.pumpAndSettle();
    expect(find.byType(QuickActionMenu), findsNothing);
    app.showQuickActions(source);
    await tester.pumpAndSettle();
    expect(find.byType(QuickActionMenu), findsOneWidget);
    app.rootNavigatorKey.currentState.pop();
    await tester.pumpAndSettle();
    expect(find.byType(QuickActionMenu), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
