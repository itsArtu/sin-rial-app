import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';

import 'package:rial_flutter/main.dart';

void main() {
  testWidgets('Sin rial V2 loads', (tester) async {
    // A fresh install has no persisted native rates. Let startup finish before
    // asserting onboarding, including its bounded native-cache read.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('rial/native_state'),
          (call) async => null,
        );
    await tester.pumpWidget(RialApp(initialState: defaultState()));
    await tester.pumpAndSettle();

    expect(find.byType(SinRialLogo), findsOneWidget);
    expect(find.text('¿Cómo te llamas?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
