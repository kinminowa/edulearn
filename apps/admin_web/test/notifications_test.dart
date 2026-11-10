import 'package:admin_web/features/shell/top_bar.dart';
import 'package:admin_web/providers/admin_providers.dart';
import 'package:edulearn_core/edulearn_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

Widget app(Stream<List<ClassRequest>> requests) {
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Align(alignment: Alignment.topRight, child: AdminNotificationsButton()))),
    GoRoute(path: '/requests', builder: (_, _) => const Scaffold(body: Text('Requests page'))),
  ]);
  return ProviderScope(
    overrides: [
      requestsProvider.overrideWith((ref) => requests),
      teachersProvider.overrideWith((ref) => Stream.value(const [Teacher(uid: 't1', displayName: 'Ana Cruz')])),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  testWidgets('bell shows the pending count, lists pending requests and opens the requests page', (tester) async {
    await tester.pumpWidget(app(Stream.value([
      ClassRequest(id: 'r1', teacherId: 't1', gradeLevel: 4, section: 'Rizal', subject: 'AP', createdAt: DateTime.now()),
      const ClassRequest(id: 'r2', teacherId: 't1', gradeLevel: 5, section: 'Luna', subject: 'AP', status: RequestStatus.declined),
    ])));
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('admin-notifications')));
    await tester.pumpAndSettle();
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Ana Cruz requested Grade 4 – Rizal'), findsOneWidget);
    expect(find.byKey(const ValueKey('notification-r2')), findsNothing, reason: 'decided requests are not pending');
    await tester.tap(find.byKey(const ValueKey('notification-r1')));
    await tester.pumpAndSettle();
    expect(find.text('Requests page'), findsOneWidget);
  });

  testWidgets('bell opens an empty state when nothing is waiting', (tester) async {
    await tester.pumpWidget(app(Stream.value(const [])));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('admin-notifications')));
    await tester.pumpAndSettle();
    expect(find.textContaining('all caught up'), findsOneWidget);
    await tester.tap(find.text('View all class requests'));
    await tester.pumpAndSettle();
    expect(find.text('Requests page'), findsOneWidget);
  });

  testWidgets('bell reports a load failure with a retry', (tester) async {
    await tester.pumpWidget(app(Stream.error(Exception('offline'))));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('admin-notifications')));
    await tester.pumpAndSettle();
    expect(find.text('Could not load notifications.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });
}
