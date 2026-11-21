import 'package:edulearn/features/classroom/assigned_activities.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget host(Future<Map<String, dynamic>> Function(String) load) =>
    MaterialApp(home: Scaffold(body: SingleChildScrollView(child: MissedItems(workId: 'w1', load: load))));

void main() {
  testWidgets('shows explanations for missed items when the server allows it', (tester) async {
    await tester.pumpWidget(host((id) async => {
          'available': true,
          'missed': [
            {'question': 'Who is the national hero?', 'explanation': 'José Rizal is the national hero.'},
          ],
        }));
    await tester.pumpAndSettle();
    expect(find.text('Review what you missed'), findsOneWidget);
    expect(find.text('José Rizal is the national hero.'), findsOneWidget);
  });

  testWidgets('shows nothing while a retake remains, when nothing was missed, or on errors', (tester) async {
    for (final load in <Future<Map<String, dynamic>> Function(String)>[
      (id) async => {'available': false, 'reason': 'retake_available'},
      (id) async => {'available': true, 'missed': []},
      (id) async => throw Exception('older server without this feature'),
    ]) {
      await tester.pumpWidget(host(load));
      await tester.pumpAndSettle();
      expect(find.text('Review what you missed'), findsNothing);
    }
  });
}
