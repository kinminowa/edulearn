import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:edulearn/core/theme.dart';
import 'package:edulearn/features/onboarding/welcome.dart';

void main() {
  testWidgets(
    'login keeps each field focused as the keyboard opens and closes',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpWidget(
        MaterialApp(
          theme: eduTheme(),
          home: LoginScreen(onJoin: (a, b, c) async {}),
        ),
      );
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        final field = find.byType(TextFormField).at(i);
        await tester.tap(field);
        await tester.pumpAndSettle();
        final editable = find.descendant(
          of: field,
          matching: find.byType(EditableText),
        );
        final before = tester.state<EditableTextState>(editable);
        expect(before.widget.focusNode.hasFocus, isTrue);
        for (final inset in [100.0, 250.0, 300.0, 0.0]) {
          tester.view.viewInsets = FakeViewPadding(bottom: inset);
          await tester.pumpAndSettle();
          final after = tester.state<EditableTextState>(editable);
          expect(
            identical(after, before),
            isTrue,
            reason: 'Field $i must survive keyboard inset $inset',
          );
          expect(after.widget.focusNode.hasFocus, isTrue);
          tester.testTextInput.enterText('typing $i at $inset');
          await tester.pump();
          expect(after.widget.controller.text, 'typing $i at $inset');
        }
      }
      expect(tester.takeException(), isNull);
    },
  );

  for (final size in [
    const Size(320, 568),
    const Size(360, 640),
    const Size(390, 844),
  ]) {
    for (final keyboard in [0.0, 250.0]) {
      testWidgets('login fits $size with keyboard inset $keyboard', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewInsets);
        List<String>? submitted;
        await tester.pumpWidget(
          MaterialApp(
            theme: eduTheme(),
            home: LoginScreen(
              onJoin: (a, b, c) async {
                submitted = [a, b, c];
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(SingleChildScrollView), findsNothing);
        expect(find.byType(ListView), findsNothing);
        final fields = find.byType(TextFormField);
        for (var i = 0; i < 3; i++) {
          final rect = tester.getRect(fields.at(i));
          expect(rect.top, greaterThanOrEqualTo(0));
          expect(rect.bottom, lessThanOrEqualTo(size.height - keyboard));
          expect(rect.height, greaterThanOrEqualTo(30));
        }
        final submit = find.widgetWithText(FilledButton, 'Let’s Go!');
        expect(
          tester.getRect(submit).bottom,
          lessThanOrEqualTo(size.height - keyboard),
        );
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(find.text('Enter your student number.'), findsOneWidget);
        await tester.enterText(fields.at(0), 'Ana');
        await tester.enterText(fields.at(1), 'DEMO6');
        await tester.enterText(fields.at(2), 'ABC123');
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(submitted, ['Ana', 'DEMO6', 'ABC123']);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
