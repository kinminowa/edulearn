import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/routes.dart';
import '../../providers/core_providers.dart';
import '../../providers/messages_providers.dart';
import 'sidebar.dart';

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = NavSection.fromPath(location);
    final uid = ref.watch(uidProvider);
    ref.watch(teacherPreferencesProvider);
    return DashboardShell(
      key: ValueKey(uid),
      workspace: 'EduLearn Teacher',
      section: current.label,
      preferenceKey: 'edulearn.teacher.$uid.navigation.expanded',
      badgeCount: ref.watch(unreadMessageCountProvider),
      navigationBuilder: (context, close) =>
          Sidebar(current: current, onNavigate: close),
      child: child,
    );
  }
}
