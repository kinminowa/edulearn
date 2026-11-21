import 'package:edulearn_core/edulearn_core.dart';
import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../common/media.dart' show staffPhotoUrl;
import '../../providers/admin_providers.dart';
import '../../providers/core_providers.dart';

/// Title block for every admin page, with the requests bell and profile.
class AdminPageHeader extends StatelessWidget {
  const AdminPageHeader({super.key, required this.icon, required this.title, this.subtitle});

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final titleBlock = Row(
      children: [
        Icon(icon, size: 34, color: AppColors.amber),
        const SizedBox(width: 14),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: AppText.greeting, maxLines: 1, overflow: TextOverflow.ellipsis),
              if (subtitle != null)
                Text(subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.meta.copyWith(fontSize: 13.5)),
            ],
          ),
        ),
      ],
    );
    return LayoutBuilder(builder: (context, c) {
      // Narrow screens drop the other controls but keep text size reachable.
      if (c.maxWidth < 560) {
        return Row(children: [Expanded(child: titleBlock), const TextSizeButton(), const AdminNotificationsButton()]);
      }
      return Row(children: [Expanded(child: titleBlock), const AdminTopBarControls()]);
    });
  }
}

class AdminTopBarControls extends ConsumerWidget {
  const AdminTopBarControls({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final admin = ref.watch(currentAdminProvider);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const TextSizeButton(),
        const AdminNotificationsButton(),
        const SizedBox(width: 6),
        AdminProfileMenu(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                StaffAvatar(initials: admin?.initials ?? 'A', photoPath: admin?.photoPath, resolve: staffPhotoUrl, size: 40),
                const SizedBox(width: 10),
                Text(admin?.firstName ?? 'Admin',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                const Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.inkSoft),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class AdminProfileMenu extends ConsumerWidget {
  const AdminProfileMenu({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      tooltip: 'Account',
      position: PopupMenuPosition.under,
      onSelected: (v) {
        if (v == 'settings') context.go(AdminRoutes.settings);
        if (v == 'signout') ref.read(adminSessionProvider).signOut();
      },
      itemBuilder: (_) => [
        menuItem('settings', Icons.settings_outlined, 'School Settings'),
        const PopupMenuDivider(),
        menuItem('signout', Icons.logout_rounded, 'Sign Out', destructive: true),
      ],
      child: child,
    );
  }
}

/// The bell: opens a panel of class requests waiting for a decision.
class AdminNotificationsButton extends ConsumerWidget {
  const AdminNotificationsButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(pendingRequestCountProvider);
    return MenuAnchor(
      alignmentOffset: const Offset(-300, 4),
      style: const MenuStyle(
        backgroundColor: WidgetStatePropertyAll(Colors.white),
        padding: WidgetStatePropertyAll(EdgeInsets.zero),
      ),
      menuChildren: const [AdminNotificationsPanel()],
      builder: (context, menu, _) => IconButton(
        key: const ValueKey('admin-notifications'),
        tooltip: pending == 0 ? 'Notifications' : 'Notifications: $pending pending class requests',
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        icon: Badge(
          isLabelVisible: pending > 0,
          label: Text('$pending'),
          backgroundColor: AppColors.red,
          child: const Icon(Icons.notifications_none_rounded, size: 26, color: AppColors.ink),
        ),
      ),
    );
  }
}

class AdminNotificationsPanel extends ConsumerWidget {
  const AdminNotificationsPanel({super.key});

  static const _shown = 6;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(requestsProvider);
    final teachers = ref.watch(teacherByIdProvider);
    void open() {
      MenuController.maybeOf(context)?.close();
      context.go(AdminRoutes.requests);
    }

    final Widget body = requests.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (_, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Could not load notifications.'),
          TextButton(onPressed: () => ref.invalidate(requestsProvider), child: const Text('Retry')),
        ]),
      ),
      data: (all) {
        final pending = all.where((r) => r.isPending).toList()
          ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
        if (pending.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 22),
            child: Row(children: [
              Icon(Icons.check_circle_outline_rounded, color: AppColors.primary),
              SizedBox(width: 10),
              Expanded(child: Text("You're all caught up. No class requests are waiting.")),
            ]),
          );
        }
        return Column(mainAxisSize: MainAxisSize.min, children: [
          for (final r in pending.take(_shown))
            ListTile(
              key: ValueKey('notification-${r.id}'),
              leading: const Icon(Icons.move_to_inbox_outlined, color: AppColors.amber),
              title: Text(
                '${teachers[r.teacherId]?.displayName ?? 'A teacher'} requested ${r.className}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text('${r.subject}${r.createdAt == null ? '' : ' · ${timeAgo(r.createdAt!)}'}'),
              onTap: open,
            ),
          if (pending.length > _shown)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('and ${pending.length - _shown} more', style: AppText.meta),
            ),
        ]);
      },
    );

    return SizedBox(
      width: 340,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Text('Notifications', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 420),
            child: SingleChildScrollView(primary: false, child: body),
          ),
          const Divider(height: 1),
          TextButton(onPressed: open, child: const Text('View all class requests')),
        ],
      ),
    );
  }
}
