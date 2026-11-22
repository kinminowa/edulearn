import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teacher_web/features/connected/class_insights_panel.dart';

final sampleStats = <String, dynamic>{
  'students': 3, 'activeLast7Days': 2, 'averageXp': 136.7, 'inactiveDays': 7,
  'inactive': [
    {'studentId': 's3', 'name': 'Cara Reyes', 'daysIdle': null},
  ],
  'weakTopics': [
    {'topic': 'Geography', 'accuracy': 0.5, 'attempts': 4},
  ],
  'missedItems': [
    {'question': 'Capital city?', 'explanation': 'Manila is the capital.', 'missRate': 0.5, 'title': 'Week 1 check'},
  ],
};

class FakeInsights implements ClassInsightsApi {
  final decisions = <String>[];
  @override
  Future<Map<String, dynamic>> stats(String classId) async => sampleStats;
  @override
  Future<Map<String, dynamic>?> latestSummary(String classId) async => null;
  @override
  Future<Map<String, dynamic>> generateSummary(String classId) async => {
        'id': 'sum1', 'status': 'draft', 'generated_by': 'teacher',
        'insight': {
          'summary': '2 of 3 learners played this week.',
          'highlights': ['Geography: 50% correct'],
          'recommendations': ['Check in with Cara Reyes.'],
        },
      };
  @override
  Future<void> decide(String summaryId, {required bool approve}) async => decisions.add('$summaryId:$approve');
}

void main() {
  test('remedial source lists weak topics and each missed item with its explanation', () {
    final text = remedialSource(sampleStats);
    expect(text, contains('Geography'));
    expect(text, contains('Capital city? Manila is the capital.'));
  });

  testWidgets('insights show real stats; remedial quiz and weekly summary flow', (tester) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = FakeInsights();
    String? remedialText, remedialTitle;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ClassInsightsPanel(
            classId: 'c1',
            api: api,
            onRemedialQuiz: (text, title) {
              remedialText = text;
              remedialTitle = title;
            },
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('2 of 3'), findsOneWidget);
    expect(find.text('• Geography: 50% correct (4 answers)'), findsOneWidget);
    expect(find.textContaining('Capital city? — 50% missed'), findsOneWidget);
    expect(find.text('• Cara Reyes — no activity yet'), findsOneWidget);

    await tester.tap(find.text('Generate remedial quiz on weak topics'));
    expect(remedialTitle, 'Remedial: Geography');
    expect(remedialText, contains('Manila is the capital.'));

    await tester.tap(find.text('Generate weekly summary'));
    await tester.pumpAndSettle();
    expect(find.textContaining('draft for your review'), findsOneWidget);
    expect(find.text('→ Check in with Cara Reyes.'), findsOneWidget);
    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    expect(api.decisions, ['sum1:true']);
    expect(find.textContaining('Weekly summary · approved'), findsOneWidget);
  });
}
