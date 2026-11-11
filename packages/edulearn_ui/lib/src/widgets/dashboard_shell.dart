import 'dart:ui' show SemanticsRole;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme.dart';

/// Shared navigation behavior for the teacher and administrator workspaces.
/// The page stays in the same element slot when the menu closes or resizes.
class DashboardShell extends StatefulWidget {
  const DashboardShell({
    super.key,
    required this.workspace,
    required this.section,
    required this.preferenceKey,
    required this.navigationBuilder,
    required this.child,
    this.badgeCount = 0,
    this.initiallyExpanded = false,
  });
  final String workspace, section, preferenceKey;
  final Widget Function(BuildContext context, VoidCallback onNavigate)
  navigationBuilder;
  final Widget child;
  final int badgeCount;

  /// Desktop sidebar state before the user has saved a choice.
  final bool initiallyExpanded;
  @override
  State<DashboardShell> createState() => _DashboardShellState();
}

class _DashboardShellState extends State<DashboardShell> {
  final scaffold = GlobalKey<ScaffoldState>();
  final menuFocus = FocusNode(debugLabel: 'Navigation toggle');
  bool? expanded;
  bool touched = false, drawerOpen = false;
  @override
  void initState() {
    super.initState();
    restore();
  }

  @override
  void dispose() {
    menuFocus.dispose();
    super.dispose();
  }

  Future<void> restore() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getBool(
        widget.preferenceKey,
      );
      if (mounted && !touched && saved != null) {
        setState(() => expanded = saved);
      }
    } catch (_) {
      /* Navigation works even when browser storage is unavailable. */
    }
  }

  void toggleDesktop(bool currentlyOpen) {
    setState(() {
      touched = true;
      expanded = !currentlyOpen;
    });
    save(!currentlyOpen);
  }

  Future<void> save(bool open) async {
    try {
      await (await SharedPreferences.getInstance()).setBool(
        widget.preferenceKey,
        open,
      );
    } catch (_) {
      /* Keep the user's in-session choice when storage is blocked. */
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final mobile = constraints.maxWidth < Breakpoints.wide;
      final desktopOpen = expanded ?? widget.initiallyExpanded;
      if (!mobile && drawerOpen) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && drawerOpen) setState(() => drawerOpen = false);
        });
      }
      final open = mobile ? drawerOpen : desktopOpen;
      final duration = MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180);
      return Scaffold(
        key: scaffold,
        onDrawerChanged: (value) {
          if (mounted) {
            setState(() => drawerOpen = value);
            if (!value) menuFocus.requestFocus();
          }
        },
        drawer: mobile
            ? Drawer(
                width: 272,
                backgroundColor: AppColors.sidebar,
                shape: const RoundedRectangleBorder(),
                child: SafeArea(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(
                          left: 20,
                          right: 8,
                          top: 4,
                        ),
                        child: Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Navigation',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Close navigation',
                              color: Colors.white,
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              onPressed: () =>
                                  scaffold.currentState?.closeDrawer(),
                              icon: const Icon(Icons.close),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: SizedBox(
                          width: double.infinity,
                          child: Semantics(
                            container: true,
                            label: 'Main navigation',
                            role: SemanticsRole.navigation,
                            child: widget.navigationBuilder(
                              context,
                              () => scaffold.currentState?.closeDrawer(),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : null,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          toolbarHeight: MediaQuery.textScalerOf(context).scale(14) > 21
              ? 76
              : 60,
          backgroundColor: AppColors.background,
          foregroundColor: AppColors.ink,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          titleSpacing: 8,
          leading: Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Semantics(
              expanded: open,
              child: IconButton(
                focusNode: menuFocus,
                tooltip: open ? 'Hide navigation' : 'Show navigation',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: Badge(
                  isLabelVisible: !open && widget.badgeCount > 0,
                  label: Text(
                    '${widget.badgeCount}',
                    semanticsLabel: '${widget.badgeCount} updates',
                  ),
                  child: Icon(
                    open ? Icons.menu_open_rounded : Icons.menu_rounded,
                  ),
                ),
                onPressed: () {
                  if (mobile) {
                    if (drawerOpen) {
                      scaffold.currentState?.closeDrawer();
                    } else {
                      scaffold.currentState?.openDrawer();
                    }
                  } else {
                    toggleDesktop(desktopOpen);
                  }
                },
              ),
            ),
          ),
          title: Row(
            children: [
              const Icon(
                Icons.school_rounded,
                color: AppColors.primary,
                size: 25,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  mobile
                      ? widget.section
                      : '${widget.workspace} / ${widget.section}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(height: 1, color: AppColors.border),
          ),
        ),
        body: Row(
          children: [
            AnimatedContainer(
              duration: duration,
              curve: Curves.easeInOutCubic,
              width: !mobile && desktopOpen ? 232 : 0,
              clipBehavior: Clip.hardEdge,
              decoration: const BoxDecoration(),
              child: !mobile && desktopOpen
                  ? OverflowBox(
                      alignment: Alignment.topLeft,
                      minWidth: 232,
                      maxWidth: 232,
                      child: Semantics(
                        container: true,
                        label: 'Main navigation',
                        role: SemanticsRole.navigation,
                        child: widget.navigationBuilder(context, () {}),
                      ),
                    )
                  : null,
            ),
            // Landmarks let screen-reader users jump between navigation and content.
            Expanded(
              child: Semantics(
                container: true,
                role: SemanticsRole.main,
                child: widget.child,
              ),
            ),
          ],
        ),
      );
    },
  );
}
