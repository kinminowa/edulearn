import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teacher_web/features/connected/ai_quiz_dialog.dart';

Map<String, dynamic> mc(String q) => {
      'type': 'multipleChoice',
      'question': q,
      'choices': ['Cebu', 'Manila', 'Davao', 'Iloilo'],
      'correctIndex': 1,
      'explanation': 'Manila is the capital.',
      'topic': 'Geography',
      'difficulty': 'easy',
      'points': 1,
    };

class FakeApi implements AiQuizApi {
  final calls = <String>[];
  Map<String, dynamic>? lastGenerate, lastPublish;
  String? failWith;
  @override
  Future<Map<String, dynamic>> config() async => {'mock': true};
  @override
  Future<List<Map<String, dynamic>>> drafts(String classId) async => [];
  @override
  Future<Map<String, dynamic>> generate(Map<String, dynamic> body) async {
    calls.add('generate');
    lastGenerate = body;
    if (failWith != null) throw AiFailure(failWith!);
    return {
      'draft': {
        'id': 'd1',
        'title': 'Quiz: Lesson',
        'items': [
          mc('Which is the capital of the Philippines?'),
          {
            'type': 'identification',
            'question': 'Who is the national hero?',
            'answer': 'José Rizal',
            'acceptable': ['Rizal'],
            'explanation': 'Rizal.',
            'topic': 'Heroes',
            'difficulty': 'medium',
          },
          {
            'type': 'trueFalse',
            'question': 'The sun on the flag has eight rays.',
            'correctIndex': 0,
            'explanation': 'Eight rays.',
            'topic': 'Symbols',
            'difficulty': 'easy',
          },
        ],
      },
      'notice': 'Practice draft.',
    };
  }

  @override
  Future<Map<String, dynamic>> regenerate(String draftId, int index, List<Map<String, dynamic>> items) async {
    calls.add('regenerate:$index');
    return {'item': mc('Regenerated question about Luzon?')};
  }

  @override
  Future<void> save(String draftId, String title, List<Map<String, dynamic>> items) async => calls.add('save');
  @override
  Future<Map<String, dynamic>> publish(String draftId, String title, List<Map<String, dynamic>> items,
      {required bool toStudents}) async {
    calls.add('publish:$toStudents');
    lastPublish = {'title': title, 'items': items};
    return {'workId': 'w1'};
  }

  @override
  Future<void> discard(String draftId) async => calls.add('discard');
}

Future<void> openDialog(WidgetTester tester, FakeApi api, ValueNotifier<bool?> result) async {
  tester.view.physicalSize = const Size(1400, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => TextButton(
        onPressed: () async => result.value = await showAiQuizDialog(context, classId: 'c1', api: api),
        child: const Text('open'),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  const lesson = 'Luzon is the largest island group and Manila is the capital city. '
      'Visayas is the central island group. Mindanao is in the south.';

  testWidgets('teacher drafts from pasted text, edits, regenerates, deletes and publishes', (tester) async {
    final api = FakeApi(), result = ValueNotifier<bool?>(null);
    await openDialog(tester, api, result);
    expect(find.text('Practice mode'), findsOneWidget, reason: 'mock provider is announced');

    await tester.tap(find.text('Paste text'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Lesson text'), lesson);
    await tester.tap(find.text('Generate draft'));
    await tester.pumpAndSettle();
    expect(api.lastGenerate!['source'], {'kind': 'text', 'text': lesson});
    expect(api.lastGenerate!['types'], containsAll(['multipleChoice', 'trueFalse', 'identification']));
    expect(find.text('Review AI draft'), findsOneWidget);
    expect(find.text('Practice draft.'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Question 1'), 'Which city is the capital?');
    await tester.tap(find.text('Regenerate item 3'));
    await tester.pumpAndSettle();
    expect(api.calls, contains('regenerate:2'));
    expect(find.text('Regenerated question about Luzon?'), findsOneWidget);
    await tester.tap(find.byTooltip('Delete item 2'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Publish to students'));
    await tester.pumpAndSettle();
    expect(api.calls.last, 'publish:true');
    final items = api.lastPublish!['items'] as List;
    expect(items.length, 2);
    expect(items[0]['question'], 'Which city is the capital?');
    expect(items[1]['question'], 'Regenerated question about Luzon?');
    expect(result.value, isTrue);
  });

  testWidgets('incomplete items block publishing with a clear message', (tester) async {
    final api = FakeApi(), result = ValueNotifier<bool?>(null);
    await openDialog(tester, api, result);
    await tester.tap(find.text('Topic'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Topic'), 'Philippine heroes');
    await tester.tap(find.text('Generate draft'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Answer key'), '');
    await tester.tap(find.text('Publish to students'));
    await tester.pumpAndSettle();
    expect(find.text('Item 2: Add the answer key.'), findsOneWidget);
    expect(api.calls.where((c) => c.startsWith('publish')), isEmpty);

    await tester.tap(find.text('Save draft and close'));
    await tester.pumpAndSettle();
    expect(api.calls.last, 'save');
    expect(result.value, isFalse);
  });

  testWidgets('server refusals such as a scanned PDF are shown, not swallowed', (tester) async {
    final api = FakeApi()..failWith = 'This PDF has no readable text — it looks like a scanned image.';
    final result = ValueNotifier<bool?>(null);
    await openDialog(tester, api, result);
    await tester.tap(find.text('Generate draft'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a lesson file first.'), findsOneWidget, reason: 'validated before any request');
    expect(api.calls, isEmpty);
    await tester.tap(find.text('Paste text'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Lesson text'), lesson);
    await tester.tap(find.text('Generate draft'));
    await tester.pumpAndSettle();
    expect(find.textContaining('scanned image'), findsOneWidget);
    expect(find.text('Generate quiz with AI'), findsOneWidget, reason: 'still on the setup step');
  });
}
