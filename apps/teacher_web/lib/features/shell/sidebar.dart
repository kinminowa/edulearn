import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../providers/core_providers.dart';
import '../../providers/messages_providers.dart';
import 'top_bar.dart';

class Sidebar extends ConsumerWidget {
  const Sidebar({
    super.key,
    required this.current,
    this.compact = false,
    this.onNavigate,
  });

  final NavSection current;
  final bool compact;
  final VoidCallback? onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final teacher = ref.watch(teacherProvider).valueOrNull;
    final unread = ref.watch(unreadMessageCountProvider);
    // Keep Settings defaults loaded so other pages can use them right away.
    ref.watch(teacherPreferencesProvider);
    return Container(
      width: compact ? 84 : 232,
      color: AppColors.sidebar,
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 22),
            _Brand(compact: compact),
            const SizedBox(height: 22),
            Expanded(
              child: ListView(
                key: const PageStorageKey('teacher-navigation'),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final group in const [
                    ('Overview', [NavSection.dashboard, NavSection.classes]),
                    (
                      'Teaching',
                      [
                        NavSection.stream,
                        NavSection.classwork,
                        NavSection.submissions,
                        NavSection.gradebook,
                        NavSection.calendar,
                      ],
                    ),
                    (
                      'Student support',
                      [
                        NavSection.students,
                        NavSection.studentApp,
                        NavSection.attendance,
                        NavSection.rewards,
                        NavSection.messages,
                      ],
                    ),
                    (
                      'Progress & reports',
                      [NavSection.analytics, NavSection.reports],
                    ),
                    ('Account', [NavSection.settings]),
                  ]) ...[
                    if (!compact)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 18, 12, 6),
                        child: Text(
                          group.$1,
                          style: const TextStyle(
                            color: AppColors.sidebarMuted,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1,
                          ),
                        ),
                      ),
                    for (final s in group.$2)
                      _NavTile(
                        section: s,
                        selected: s == current,
                        compact: compact,
                        badge: s == NavSection.messages ? unread : 0,
                        onTap: () {
                          onNavigate?.call();
                          context.go(s.path);
                        },
                      ),
                  ],
                ],
              ),
            ),
            const Divider(color: Color(0x29FFFFFF), height: 1, indent: 12, endIndent: 12),
            ProfileMenu(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 12 : 20,
                  vertical: 14,
                ),
                child: Row(
                  mainAxisAlignment: compact
                      ? MainAxisAlignment.center
                      : MainAxisAlignment.start,
                  children: [
                    TeacherAvatar(teacher: teacher, size: 36, light: true),
                    if (!compact) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              teacher?.title ?? 'Teacher',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                            const Text(
                              'Teacher',
                              style: TextStyle(
                                color: AppColors.sidebarMuted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: Colors.white,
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

class _Brand extends StatelessWidget {
  const _Brand({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(
          Icons.school_rounded,
          color: AppColors.gold,
          size: compact ? 36 : 56,
        ),
        if (!compact) ...[
          const SizedBox(height: 6),
          Text(
            'EDULEARN',
            style: AppTheme.font(
              size: 21,
              weight: FontWeight.w700,
              color: AppColors.gold,
            ).copyWith(letterSpacing: 0.5, height: 1),
          ),
          const SizedBox(height: 6),
          Text(
            'TEACHER DASHBOARD',
            style: AppTheme.font(
              size: 10,
              weight: FontWeight.w600,
              color: AppColors.gold,
            ).copyWith(letterSpacing: 1),
          ),
        ],
      ],
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.section,
    required this.selected,
    required this.compact,
    required this.onTap,
    this.badge = 0,
  });

  final NavSection section;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  /// Unread count (Messages).
  final int badge;

  @override
  Widget build(BuildContext context) {
    final color = selected ? Colors.white : AppColors.sidebarText;
    final tile = Semantics(
      selected: selected,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: Material(
          color: selected ? AppColors.sidebarActive : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            focusColor: AppColors.gold.withValues(alpha: .35),
            hoverColor: Colors.white.withValues(alpha: 0.06),
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 40,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 12),
                child: Row(
                  mainAxisAlignment: compact
                      ? MainAxisAlignment.center
                      : MainAxisAlignment.start,
                  children: [
                    Badge(
                      isLabelVisible: compact && badge > 0,
                      backgroundColor: AppColors.gold,
                      textColor: AppColors.ink,
                      label: Text('$badge'),
                      child: Icon(section.icon, size: 18, color: color),
                    ),
                    if (!compact) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          section.label,
                          style: TextStyle(
                            color: color,
                            fontSize: 13,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                      if (badge > 0)
                        Container(
                          constraints: const BoxConstraints(minWidth: 20),
                          height: 20,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.gold,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '$badge',
                            style: const TextStyle(
                              color: AppColors.ink,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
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
      ),
    );
    return compact
        ? Tooltip(
            message: badge > 0
                ? '${section.label} ($badge unread)'
                : section.label,
            child: tile,
          )
        : tile;
  }
}
