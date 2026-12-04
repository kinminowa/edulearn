import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/route_cover.dart';
import '../../core/student_store.dart';
import '../../core/theme.dart';
import 'running_dashboard_background.dart';
import '../journey/journey_map.dart';
import '../classroom/classroom_screen.dart';
import '../profile/student_profile.dart';
import '../onboarding/student_session.dart';

class QuestDashboard extends StatefulWidget {
  const QuestDashboard({super.key, required this.store, this.background});
  final StudentStore store;
  // Allows navigation tests to substitute the platform video view.
  final Widget? background;

  @override
  State<QuestDashboard> createState() => _QuestDashboardState();
}

class _QuestDashboardState extends State<QuestDashboard> {
  StudentStore get store => widget.store;
  Widget? get background => widget.background;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showFirstTutorial());
  }

  Future<void> _showFirstTutorial() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) {
      return;
    }
    final studentId = StudentSession.maybeOf(context)?.enrollment.studentId;
    final tutorialKey = studentId == null
        ? 'game_tutorial_seen_preview_v1'
        : 'game_tutorial_seen_v1_$studentId';
    if (preferences.getBool(tutorialKey) == true) {
      return;
    }
    await _showTutorial();
    await preferences.setBool(tutorialKey, true);
  }

  Future<void> _showTutorial() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'How to Play',
                style: Theme.of(sheetContext).textTheme.headlineSmall,
              ),
              const SizedBox(height: 16),
              const Text('1. Tap Play the Game to open your journey map.'),
              const SizedBox(height: 12),
              const Text(
                '2. Choose an unlocked day, read the lesson, and complete its activities.',
              ),
              const SizedBox(height: 12),
              const Text(
                '3. Follow the instructions on each question. Try again when you need to.',
              ),
              const SizedBox(height: 12),
              const Text(
                '4. Finish the day to save your progress and earn rewards. Your teacher can see your saved progress.',
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  child: const Text('Let’s Play'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  void _achievements(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: .75,
          child: ListenableBuilder(
            listenable: store,
            builder: (context, _) {
              final j = store.journey!, c = store.curriculum!;
              final rewards = [
                (
                  'Discoveries',
                  Icons.inventory_2_rounded,
                  j.claims.length,
                  c.interactions.length,
                ),
                (
                  'Coins',
                  Icons.paid_rounded,
                  j.balance('coins'),
                  c.total('coins'),
                ),
                (
                  'Collectibles',
                  Icons.auto_awesome,
                  j.balance('collectibles'),
                  c.total('collectibles'),
                ),
                (
                  'Days completed',
                  Icons.landscape,
                  j.completed.length,
                  c.days.length,
                ),
                (
                  'Experience',
                  Icons.workspace_premium,
                  j.balance('xp'),
                  c.total('xp'),
                ),
              ];
              return ListView(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Achievements',
                          style: TextStyle(fontFamily: 'Baloo', fontSize: 28),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close achievements',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  for (final r in rewards)
                    Card(
                      color: const Color(0xFF216D38),
                      margin: const EdgeInsets.only(top: 12),
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Row(
                          children: [
                            Icon(r.$2, color: gold, size: 30),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    r.$1,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  LinearProgressIndicator(
                                    value: r.$4 == 0
                                        ? 0
                                        : (r.$3 / r.$4).clamp(0.0, 1.0),
                                    color: gold,
                                    backgroundColor: const Color(0xFF104D27),
                                    minHeight: 8,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${r.$3}/${r.$4}',
                                    style: const TextStyle(color: Colors.white),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF92D1DF),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/dashboard_running_poster.png'),
            fit: BoxFit.cover,
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // The map and village are pushed above this route. Release the
            // video decoder and its texture until the dashboard shows again.
            Positioned.fill(
              child: BuiltWhileUncovered(
                child: background ?? const RunningDashboardBackground(),
              ),
            ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    child: SizedBox(
                      height: constraints.maxHeight < 540
                          ? 540
                          : constraints.maxHeight,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
                        child: Column(
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Material(
                                  color: const Color(0xFFFFF8DC),
                                  shape: const CircleBorder(),
                                  elevation: 3,
                                  child: IconButton(
                                    tooltip: 'Back to home',
                                    onPressed: () =>
                                        Navigator.maybePop(context),
                                    icon: const Icon(
                                      Icons.arrow_back_rounded,
                                      color: forest,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 40),
                                    child: Column(
                                      children: [
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            'EduLearn',
                                            style: TextStyle(
                                              fontFamily: 'Baloo',
                                              fontSize: 46,
                                              fontWeight: FontWeight.w900,
                                              color: forest,
                                              shadows: [
                                                Shadow(
                                                  color: Colors.white
                                                      .withValues(alpha: .95),
                                                  offset: const Offset(2, 3),
                                                  blurRadius: 0,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        const Text(
                                          'QUEST',
                                          style: TextStyle(
                                            fontFamily: 'Baloo',
                                            fontSize: 30,
                                            fontWeight: FontWeight.w900,
                                            color: Color(0xFF785327),
                                            letterSpacing: 2,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Column(
                                  children: [
                                    ProfileButton(store: store),
                                    const SizedBox(height: 10),
                                    _Shortcut(
                                      label: 'Classroom',
                                      icon: Icons.menu_book_rounded,
                                      onTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              ClassroomScreen(store: store),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    _Shortcut(
                                      label: 'Achievements',
                                      icon: Icons.emoji_events_rounded,
                                      onTap: () => _achievements(context),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const Spacer(),
                            const Spacer(flex: 5),
                            const SizedBox(height: 12),
                            TextButton.icon(
                              onPressed: _showTutorial,
                              icon: const Icon(Icons.help_outline),
                              label: const Text('How to Play'),
                            ),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 420),
                              child: SizedBox(
                                width: double.infinity,
                                height: 76,
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: forest,
                                    foregroundColor: const Color(0xFFFFF8DC),
                                    elevation: 6,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(42),
                                      side: const BorderSide(
                                        color: Color(0xFFFFF8DC),
                                        width: 3,
                                      ),
                                    ),
                                  ),
                                  onPressed: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          JourneyMapScreen(store: store),
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.play_arrow_rounded,
                                    size: 40,
                                  ),
                                  label: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      'Play the Game',
                                      style: TextStyle(
                                        fontFamily: 'Baloo',
                                        fontSize: 28,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({
    required this.label,
    required this.icon,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 88,
    child: Material(
      color: const Color(0xFFFFF8DC),
      elevation: 3,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 10),
          child: Column(
            children: [
              Icon(
                icon,
                color: icon == Icons.emoji_events_rounded
                    ? const Color(0xFFCC900A)
                    : const Color(0xFF785327),
                size: 30,
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Baloo',
                    fontSize: 12,
                    color: ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
