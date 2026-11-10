import 'dart:convert';
import 'dart:io';
import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:edulearn/core/student_store.dart';
import 'package:edulearn/core/theme.dart';
import 'package:edulearn/features/journey/curriculum.dart';
import 'package:edulearn/features/classroom/connected_classroom.dart';
import 'package:edulearn/features/classroom/class_comments.dart';
import 'package:edulearn/features/classroom/assigned_activities.dart';
import 'progress_test.dart' show MemoryRepository;

void main() {
  StudentStore store() => StudentStore(
    MemoryRepository(),
    curriculum: Curriculum.fromJson(
      jsonDecode(File('assets/village/curriculum.json').readAsStringSync()),
    ),
  );
  var comments = <Map<String, dynamic>>[];
  var unread = 2;
  var loads = 0;
  Map<String, dynamic> overview() => {
    'className': 'Grade 5 - Notify A',
    'subject': 'Science',
    'teacherName': 'Ms. Reyes',
    'studentName': 'Ana',
    'studentNumber': 'N-001',
    'announcements': [],
    'materials': [],
    'items': [
      {'id': 'w1', 'title': 'Water cycle', 'type': 'activity', 'status': 'Assigned', 'submitted': false, 'points': 100},
    ],
    'comments': comments,
    'unreadNotifications': unread,
  };

  Future<void> pump(WidgetTester tester, {required PostComment post}) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    await tester.pumpWidget(MaterialApp(
      theme: eduTheme(),
      home: ConnectedClassroom(
        store: store(),
        load: () async {
          loads++;
          return overview();
        },
        postComment: post,
        loadNotifications: () async => {
          'unread': unread,
          'items': [
            {'id': 'n1', 'kind': 'new_activity', 'title': 'New activity: Water cycle', 'body': 'Science · Due Wed, 18 Nov, 11:59 PM (Philippine time)', 'workId': 'w1', 'createdAt': 1763481540000, 'read': false},
            {'id': 'n2', 'kind': 'new_quiz', 'title': 'New quiz: Gone', 'body': 'Science', 'workId': 'gone', 'createdAt': 1763481540000, 'read': false},
          ],
        },
        markNotificationRead: (id) async {
          unread = unread - 1;
          return {'unread': unread};
        },
      ),
    ));
    await tester.pumpAndSettle();
  }

  setUp(() {
    comments = [];
    unread = 2;
    loads = 0;
  });

  testWidgets('a blank comment is refused without calling the server', (tester) async {
    var calls = 0;
    await pump(tester, post: (_, _) async {
      calls++;
      return {};
    });
    await tester.enterText(find.byKey(const Key('comment-field')), '   ');
    await tester.tap(find.byKey(const Key('comment-post')));
    await tester.pumpAndSettle();
    expect(find.text('Write a comment first.'), findsOneWidget);
    expect(calls, 0);
  });

  testWidgets('a failed post keeps the draft and retries with the same id; success shows after refresh', (tester) async {
    final ids = <String>[];
    var fail = true;
    await pump(tester, post: (body, id) async {
      ids.add(id);
      if (fail) throw const BackendFailure('unavailable', 'Could not connect to your classroom. Please try again.');
      comments = [
        {'id': 'c1', 'authorName': 'Ana', 'authorRole': 'student', 'body': body, 'postedAt': 1763481540000, 'mine': true},
      ];
      return comments.first;
    });
    await tester.enterText(find.byKey(const Key('comment-field')), 'Is the lab due Friday?');
    await tester.tap(find.byKey(const Key('comment-post')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Your comment was not posted.'), findsOneWidget);
    expect(find.text('Is the lab due Friday?'), findsOneWidget, reason: 'draft kept');
    fail = false;
    final before = loads;
    await tester.tap(find.byKey(const Key('comment-post')));
    await tester.pumpAndSettle();
    expect(ids.toSet().length, 1, reason: 'a retry reuses the client id so the server stores it once');
    expect(loads, greaterThan(before), reason: 'the classroom refreshes after posting');
    expect(find.text('Ana (you)'), findsOneWidget);
    expect(find.text('Comment posted.'), findsOneWidget);
  });

  testWidgets('the bell shows unread alerts and tapping one opens that activity', (tester) async {
    await pump(tester, post: (_, _) async => {});
    expect(find.byTooltip('Notifications, 2 unread'), findsOneWidget);
    await tester.tap(find.byKey(const Key('notification-bell')));
    await tester.pumpAndSettle();
    expect(find.text('New activity: Water cycle'), findsOneWidget);
    await tester.tap(find.byKey(const Key('notification-n1')));
    await tester.pumpAndSettle();
    expect(find.byType(ActivityDetail), findsOneWidget);
    expect(unread, 1);
  });

  testWidgets('an alert for removed work explains instead of failing', (tester) async {
    await pump(tester, post: (_, _) async => {});
    await tester.tap(find.byKey(const Key('notification-bell')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('notification-n2')));
    await tester.pumpAndSettle();
    expect(find.textContaining('no longer available'), findsOneWidget);
    expect(find.byType(ActivityDetail), findsNothing);
  });

  test('client ids are valid v4 UUIDs', () {
    expect(newClientId(), matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
  });
}
