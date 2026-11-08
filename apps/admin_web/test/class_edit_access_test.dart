import 'package:edulearn_core/edulearn_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:admin_web/features/classes/class_dialogs.dart';
import 'package:admin_web/providers/admin_providers.dart';

void main() {
  const current = ClassRoom(
    id: 'class-1',
    teacherId: 'teacher-1',
    gradeLevel: 4,
    section: 'Rizal',
  );

  test('class form warns only when a teacher or grade edit revokes access', () {
    expect(classEditChangesAccess(null, 'teacher-1', 4), isFalse);
    expect(classEditChangesAccess(current, 'teacher-1', 4), isFalse);
    expect(classEditChangesAccess(current, 'teacher-2', 4), isTrue);
    expect(classEditChangesAccess(current, 'teacher-1', 5), isTrue);
  });

  testWidgets('class edit fields expose their visible names to accessibility', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(ProviderScope(
      overrides: [teachersProvider.overrideWith((ref) => Stream.value(const <Teacher>[]))],
      child: MaterialApp(home: Builder(builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => showEditClassDialog(context, current),
          child: const Text('Edit class'),
        ),
      ))),
    ));
    await tester.tap(find.text('Edit class'));
    await tester.pumpAndSettle();
    for (final label in ['Section', 'Subject']) {
      final node = tester.getSemantics(find.byType(TextFormField).at(label == 'Section' ? 0 : 1));
      expect(node.label, startsWith(label));
      expect(node.flagsCollection.isTextField, isTrue);
    }
    expect(find.textContaining('revokes current student access'), findsNothing);
    await tester.tap(find.text('Grade 4').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grade 5').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('revokes current student access'), findsOneWidget);
    semantics.dispose();
  });
}
