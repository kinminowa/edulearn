import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teacher_web/features/connected/answer_review_dialog.dart';
import 'package:teacher_web/features/connected/lesson_draft_dialog.dart';

class FakeLessons implements AiLessonApi {
  final calls = <String>[];
  Map<String, dynamic>? published;
  @override
  Future<Map<String, dynamic>> draft(String classId, Map<String, dynamic> source) async {
    calls.add('draft:${source['kind']}');
    return {
      'draft': {
        'id': 'L1',
        'draft': {
          'title': 'Mga Isla',
          'summary': 'Three island groups.',
          'objectives': ['Name the island groups'],
          'keyTerms': [
            {'term': 'Archipelago', 'definition': 'A group of islands'},
          ],
          'sections': [
            {'heading': 'Luzon', 'body': 'Luzon is the largest.'},
            {'heading': 'Visayas', 'body': 'Visayas is central.'},
          ],
        },
      },
    };
  }

  @override
  Future<void> save(String draftId, Map<String, dynamic> lesson) async => calls.add('save');
  @override
  Future<Map<String, dynamic>> publish(String draftId, Map<String, dynamic> lesson, {required bool toStudents}) async {
    calls.add('publish');
    published = lesson;
    return {'lessonId': 'x'};
  }

  @override
  Future<void> discard(String draftId) async => calls.add('discard');
}

class FakeReviews implements AnswerReviewApi {
  final resolved = <String>[];
  var rows = <Map<String, dynamic>>[
    {
      'id': 'r1', 'student_id': 's1', 'question': 'Who is the national hero?', 'expected': 'José Rizal',
      'response': 'Rizal Jose', 'points': 2, 'status': 'needs_review', 'confidence': 0.6,
      'rationale': 'Name order differs.', 'classwork': {'title': 'Heroes quiz'},
    },
    {
      'id': 'r2', 'student_id': 's2', 'question': 'Who founded the Katipunan?', 'expected': 'Bonifacio',
      'response': 'Bonifasio', 'points': 1, 'status': 'auto_accepted', 'confidence': 0.93,
      'rationale': 'Spelling slip.', 'classwork': {'title': 'Heroes quiz'},
    },
  ];
  @override
  Future<List<Map<String, dynamic>>> list(String classId) async => rows;
  @override
  Future<Map<String, dynamic>> checkNow(String classId) async =>
      {'checked': 3, 'autoAccepted': 1, 'autoRejected': 1, 'needsReview': 1};
  @override
  Future<void> resolve(String reviewId, {required bool accept}) async {
    resolved.add('$reviewId:$accept');
    rows = [
      for (final r in rows) r['id'] == reviewId ? {...r, 'status': accept ? 'accepted' : 'rejected'} : r,
    ];
  }
}

Future<void> big(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1400, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('smart lesson upload drafts, edits and publishes, then asks for a quiz', (tester) async {
    await big(tester);
    final api = FakeLessons();
    LessonDialogResult? result;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => result = await showLessonDraftDialog(context, classId: 'c1', api: api),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paste text'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Lesson text'),
        'Luzon is the largest island group and Manila is the capital city. Visayas is the central island group.');
    await tester.tap(find.text('Draft lesson'));
    await tester.pumpAndSettle();
    expect(api.calls, ['draft:text']);
    expect(find.text('Review lesson draft'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Lesson title'), 'Ang mga Isla ng Pilipinas');
    await tester.tap(find.byTooltip('Remove section 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Publish and make a quiz'));
    await tester.pumpAndSettle();
    expect(api.published!['title'], 'Ang mga Isla ng Pilipinas');
    expect((api.published!['sections'] as List).length, 1);
    expect(api.published!['keyTerms'], [
      {'term': 'Archipelago', 'definition': 'A group of islands'},
    ]);
    expect(result!.changed, isTrue);
    expect(result!.quizFromDraftId, 'L1', reason: 'the same upload feeds the quiz generator');
  });

  testWidgets('review queue: check now, accept unsure answers, reverse an AI decision', (tester) async {
    await big(tester);
    final api = FakeReviews();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AnswerReviewDialog(classId: 'c1', studentNames: const {'s1': 'Ana Cruz', 's2': 'Ben Reyes'}, api: api),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Needs your review (1)'), findsOneWidget);
    expect(find.textContaining('Ana Cruz'), findsOneWidget);
    expect(find.textContaining('60% sure'), findsOneWidget);
    await tester.tap(find.textContaining('Check answers now'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 need your review'), findsOneWidget);
    await tester.tap(find.text('Accept (+2)'));
    await tester.pumpAndSettle();
    expect(api.resolved, ['r1:true']);
    expect(find.text('Needs your review (0)'), findsOneWidget);
    await tester.tap(find.text('Mark wrong').last);
    await tester.pumpAndSettle();
    expect(api.resolved.last, 'r2:false');
  });
}
