import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teacher_web/features/connected/teacher_portal.dart';

void main() {
  for (final storedIds in [
    ['s1'],
    ['s1', 'removed'],
    ['removed'],
  ]) {
    testWidgets('editing work preserves valid recipients from $storedIds', (
      tester,
    ) async {
      Map<String, dynamic>? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  saved = await showDialog<Map<String, dynamic>>(
                    context: context,
                    builder: (_) => WorkEditor(
                      type: 'activity',
                      work: {
                        'title': 'Assignment',
                        'config': {'assignedStudentIds': storedIds},
                      },
                      questions: const [],
                      students: const [
                        {
                          'id': 's1',
                          'name': 'Student One',
                          'student_number': '1',
                        },
                        {
                          'id': 's2',
                          'name': 'Student Two',
                          'student_number': '2',
                        },
                      ],
                    ),
                  );
                },
                child: const Text('Edit'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile).first).value,
        isTrue,
      );
      await tester.tap(find.text('Save work'));
      await tester.pumpAndSettle();
      if (storedIds.contains('s1')) {
        expect(saved?['config']['assignedStudentIds'], ['s1']);
      } else {
        expect(saved, isNull);
        expect(find.byType(WorkEditor), findsOneWidget);
      }
    });
  }
}
