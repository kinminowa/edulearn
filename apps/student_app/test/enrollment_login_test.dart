import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:edulearn/features/onboarding/welcome.dart';

void main() {
  testWidgets(
    'student join requires number and code and passes them to enrollment',
    (tester) async {
      List<String>? submitted;
      await tester.pumpWidget(
        MaterialApp(
          home: LoginScreen(
            onJoin: (name, number, code) async {
              submitted = [name, number, code];
            },
          ),
        ),
      );
      final submit = find.widgetWithText(FilledButton, 'Let’s Go!');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pump();
      expect(submitted, isNull);
      expect(find.text('Enter your student number.'), findsOneWidget);
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Ana');
      await tester.enterText(fields.at(1), 'S-001');
      await tester.enterText(fields.at(2), 'JOIN-CODE');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pump();
      expect(submitted, ['Ana', 'S-001', 'JOIN-CODE']);
    },
  );
}
