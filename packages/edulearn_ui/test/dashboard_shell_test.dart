import 'dart:ui' show SemanticsRole;

import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget workspace({String role = 'teacher', String section = 'Dashboard'}) =>
    MaterialApp(
      home: DashboardShell(
        key: ValueKey(role),
        workspace: 'EduLearn $role',
        section: section,
        preferenceKey: 'navigation.$role',
        navigationBuilder: (context, close) => Material(
          color: AppColors.sidebar,
          child: ListView(
            children: [
              ListTile(title: const Text('Example destination'), onTap: close),
            ],
          ),
        ),
        child: const _Editor(),
      ),
    );

class _Editor extends StatelessWidget {
  const _Editor();
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(20),
    child: TextField(decoration: InputDecoration(labelText: 'Unsaved work')),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets('navigation and page content are screen-reader landmarks', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(workspace());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show navigation'));
    await tester.pumpAndSettle();
    SemanticsRole roleOf(Finder finder) =>
        tester.getSemantics(finder).getSemanticsData().role;
    // The nearest landmark around each part of the workspace.
    SemanticsRole landmark(Finder finder) {
      var node = tester.getSemantics(finder);
      while (node.parent != null &&
          node.getSemanticsData().role == SemanticsRole.none) {
        node = node.parent!;
      }
      return node.getSemanticsData().role;
    }

    expect(
      landmark(find.text('Example destination')),
      SemanticsRole.navigation,
    );
    expect(landmark(find.byType(TextField)), SemanticsRole.main);
    expect(roleOf(find.byTooltip('Hide navigation')), SemanticsRole.none);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
  testWidgets('desktop toggle and route updates preserve unsaved page state', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(workspace());
    await tester.pumpAndSettle();
    expect(find.text('Example destination'), findsNothing);
    await tester.enterText(find.byType(TextField), 'Keep this response');
    await tester.tap(find.byTooltip('Show navigation'));
    await tester.pumpAndSettle();
    expect(find.text('Example destination'), findsOneWidget);
    await tester.tap(find.byTooltip('Hide navigation'));
    await tester.pumpAndSettle();
    expect(find.text('Example destination'), findsNothing);
    expect(find.text('Keep this response'), findsOneWidget);
    await tester.tap(find.byTooltip('Show navigation'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(workspace(section: 'Classes'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Hide navigation'), findsOneWidget);
    expect(find.text('Keep this response'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'smaller screens use dismissible drawer and keep form state on resize',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(workspace());
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Draft on tablet');
      await tester.tap(find.byTooltip('Show navigation'));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(800, 900);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Show navigation'), findsOneWidget);
      expect(find.text('Draft on tablet'), findsOneWidget);
      await tester.tap(find.byTooltip('Show navigation'));
      await tester.pumpAndSettle();
      expect(find.text('Example destination'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Example destination'), findsNothing);
      await tester.tap(find.byTooltip('Show navigation'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Example destination'));
      await tester.pumpAndSettle();
      expect(find.text('Example destination'), findsNothing);
      expect(find.text('Draft on tablet'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'desktop preference restores and stays separate for each workspace',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(workspace());
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Show navigation'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(workspace(role: 'admin'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Show navigation'), findsOneWidget);
      await tester.pumpWidget(workspace());
      await tester.pumpAndSettle();
      expect(find.byTooltip('Hide navigation'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
