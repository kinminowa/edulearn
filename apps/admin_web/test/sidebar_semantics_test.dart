import 'package:admin_web/app/routes.dart';
import 'package:admin_web/features/shell/admin_shell.dart';
import 'package:admin_web/providers/admin_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('every sidebar item is a named button for screen readers', (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentAdminProvider.overrideWith((ref) => null),
        pendingRequestCountProvider.overrideWith((ref) => 2),
      ],
      child: const MaterialApp(home: Scaffold(body: AdminSidebar(current: AdminSection.dashboard))),
    ));
    await tester.pumpAndSettle();
    for (final s in AdminSection.values) {
      final label = s == AdminSection.requests ? '${s.label}, 2 pending' : s.label;
      expect(find.bySemanticsLabel(label), findsOneWidget, reason: '${s.label} needs a spoken name');
    }
    semantics.dispose();
  });
}
