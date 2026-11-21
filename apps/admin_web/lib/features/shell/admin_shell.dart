import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../common/media.dart' show staffPhotoUrl;
import '../../providers/admin_providers.dart';
import '../../providers/core_providers.dart';
import 'top_bar.dart';

/// Shared responsive navigation keeps behavior consistent with the teacher app.
class AdminShell extends ConsumerWidget {
  const AdminShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = AdminSection.fromPath(location);
    final uid = ref.watch(adminSessionProvider).user?.uid ?? 'signed-out';
    return DashboardShell(
      key: ValueKey(uid),
      workspace: 'EduLearn Admin',
      section: current.label,
      preferenceKey: 'edulearn.admin.$uid.navigation.expanded',
      badgeCount: ref.watch(pendingRequestCountProvider),
      navigationBuilder: (context, close) =>
          AdminSidebar(current: current, onNavigate: close),
      child: child,
    );
  }
}

class AdminSidebar extends ConsumerWidget {
  const AdminSidebar({
    super.key,
    required this.current,
    this.compact = false,
    this.onNavigate,
  });

  final AdminSection current;
  final bool compact;
  final VoidCallback? onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final admin = ref.watch(currentAdminProvider);
    final pending = ref.watch(pendingRequestCountProvider);
    return Container(
      width: compact ? 84 : 232,
      color: AppColors.sidebar,
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 22),
            Icon(
              Icons.school_rounded,
              color: AppColors.gold,
              size: compact ? 36 : 48,
            ),
            if (!compact) ...[
              const SizedBox(height: 6),
              Text(
                'EDULEARN',
                style: AppTheme.font(
                  size: 21,
                  weight: FontWeight.w800,
                  color: AppColors.gold,
                ).copyWith(letterSpacing: 0.6),
              ),
              Text(
                'ADMIN DASHBOARD',
                style: AppTheme.font(
                  size: 9.5,
                  weight: FontWeight.w700,
                  color: AppColors.gold.withValues(alpha: 0.85),
                ).copyWith(letterSpacing: 0.8),
              ),
            ],
            const SizedBox(height: 22),
            Expanded(
              child: ListView(
                key: const PageStorageKey('admin-navigation'),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final group in const [
                    (
                      'School',
                      [
                        AdminSection.dashboard,
                        AdminSection.teachers,
                        AdminSection.classes,
                        AdminSection.students,
                      ],
                    ),
                    (
                      'Approvals & reports',
                      [AdminSection.requests, AdminSection.reports],
                    ),
                    ('Account', [AdminSection.settings]),
                  ]) ...[
                    if (!compact)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 18, 12, 6),
                        child: Text(
                          group.$1,
                          style: const TextStyle(
                            color: Color(0xFFBBD7C7),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: .6,
                          ),
                        ),
                      ),
                    for (final s in group.$2)
                      _NavTile(
                        section: s,
                        selected: s == current,
                        compact: compact,
                        badge: s == AdminSection.requests ? pending : 0,
                        onTap: () {
                          onNavigate?.call();
                          context.go(s.path);
                        },
                      ),
                  ],
                ],
              ),
            ),
            const Divider(color: Colors.white24, height: 1),
            AdminProfileMenu(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 12 : 16,
                  vertical: 14,
                ),
                child: Row(
                  mainAxisAlignment: compact
                      ? MainAxisAlignment.center
                      : MainAxisAlignment.start,
                  children: [
                    StaffAvatar(
                      initials: admin?.initials ?? 'A',
                      photoPath: admin?.photoPath,
                      resolve: staffPhotoUrl,
                      size: 38,
                    ),
                    if (!compact) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              admin?.displayName ?? 'Administrator',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            const Text(
                              'Administrator',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: Colors.white70,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.section,
    required this.selected,
    required this.compact,
    required this.badge,
    required this.onTap,
  });

  final AdminSection section;
  final bool selected;
  final bool compact;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? Colors.white
        : Colors.white.withValues(alpha: 0.86);
    final icon = Badge(
      isLabelVisible: badge > 0,
      label: Text('$badge'),
      backgroundColor: AppColors.red,
      child: Icon(section.icon, size: 21, color: color),
    );
    // Its own semantics node, so "selected" and the tap belong to this item rather than
    // to the surrounding navigation region.
    // An explicit label: without it screen readers (and Flutter web's accessibility tree)
    // announced the items as unnamed buttons.
    final tile = Semantics(
      container: true,
      selected: selected,
      button: true,
      label: badge > 0 ? '${section.label}, $badge pending' : section.label,
      excludeSemantics: true,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Material(
          color: selected
              ? Colors.white.withValues(alpha: 0.13)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            focusColor: AppColors.gold.withValues(alpha: .35),
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 0 : 12,
                vertical: 13.5,
              ),
              child: Row(
                mainAxisAlignment: compact
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  icon,
                  if (!compact) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        section.label,
                        style: TextStyle(
                          color: color,
                          fontSize: 13.5,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return compact ? Tooltip(message: section.label, child: tile) : tile;
  }
}
