import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/student_store.dart';
import '../../core/theme.dart';
import '../onboarding/student_session.dart';
import '../classroom/classroom_screen.dart';

const _cream = Color(0xFFFFF8DC);
const _leaf = Color(0xFFD6EBC6);

class ProfileButton extends StatelessWidget {
  const ProfileButton({
    super.key,
    required this.store,
    this.backgroundColor,
    this.foregroundColor,
  });
  final StudentStore store;
  final Color? backgroundColor;
  final Color? foregroundColor;
  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
    style: IconButton.styleFrom(
      backgroundColor: backgroundColor ?? _cream,
      foregroundColor: foregroundColor ?? forest,
    ),
    tooltip: 'Open profile',
    onPressed: () => Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => StudentProfile(store: store)),
    ),
    icon: const Icon(Icons.person_outline_rounded),
  );
}

class StudentProfile extends StatelessWidget {
  const StudentProfile({super.key, required this.store});
  final StudentStore store;
  @override
  Widget build(BuildContext context) {
    final enrollment = StudentSession.maybeOf(context)?.enrollment;
    return Scaffold(
      backgroundColor: mint,
      appBar: AppBar(
        title: const Text(
          'My profile',
          style: TextStyle(fontFamily: 'Baloo', fontSize: 27),
        ),
        backgroundColor: mint,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final journey = store.journey;
          final completed = journey?.completed.length ?? 0;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(30),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF087C35), Color(0xFF164C2B)],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: forest.withValues(alpha: .16),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    const Positioned(
                      right: -35,
                      top: -30,
                      child: _Halo(size: 170),
                    ),
                    const Positioned(
                      left: -55,
                      bottom: -75,
                      child: _Halo(size: 180),
                    ),
                    const Positioned(
                      right: 25,
                      top: 68,
                      child: Icon(Icons.auto_awesome, color: gold, size: 28),
                    ),
                    const Positioned(
                      left: 30,
                      top: 110,
                      child: Icon(Icons.star_rounded, color: gold, size: 18),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          const Text(
                            'MY ADVENTURE',
                            style: TextStyle(
                              color: gold,
                              letterSpacing: 2.2,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            width: 136,
                            height: 136,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _cream,
                              border: Border.all(color: gold, width: 4),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(5),
                              child: Image.asset(
                                store.character.markerAsset,
                                fit: BoxFit.contain,
                                semanticLabel: store.character.name,
                                errorBuilder: (_, error, stack) => const Icon(
                                  Icons.person_rounded,
                                  size: 72,
                                  color: forest,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            store.name.isEmpty ? 'Learner' : store.name,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: 'Baloo',
                              fontSize: 30,
                              height: 1.15,
                              color: _cream,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            enrollment?.className ?? 'Preview learner',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: _leaf),
                          ),
                          const SizedBox(height: 18),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: _cream.withValues(alpha: .12),
                              borderRadius: BorderRadius.circular(30),
                              border: Border.all(
                                color: gold.withValues(alpha: .5),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.explore_rounded,
                                  size: 18,
                                  color: gold,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    'Learning with ${store.character.name}',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: _cream,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              const _SectionTitle('My learning journey', Icons.route_rounded),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: _cream,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: gold.withValues(alpha: .5)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.flag_rounded, color: forest),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            completed == 0
                                ? 'Your story is just beginning!'
                                : 'Every step is a discovery!',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TweenAnimationBuilder<double>(
                      tween: Tween(
                        begin: 0,
                        end: (completed / (store.curriculum?.days.length ?? 25))
                            .clamp(0.0, 1.0),
                      ),
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 650),
                      builder: (_, value, child) => LinearProgressIndicator(
                        value: value,
                        minHeight: 10,
                        color: forest,
                        backgroundColor: _leaf,
                        borderRadius: BorderRadius.circular(10),
                        semanticsLabel: 'Adventure days completed',
                        semanticsValue:
                            '${(completed / (store.curriculum?.days.length ?? 25) * 100).round()}',
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '$completed of ${store.curriculum?.days.length ?? 25} adventure days completed',
                      style: const TextStyle(fontSize: 12, color: ink),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final singleColumn =
                      constraints.maxWidth < 300 ||
                      MediaQuery.textScalerOf(context).scale(14) > 21;
                  final width = singleColumn
                      ? constraints.maxWidth
                      : (constraints.maxWidth - 12) / 2;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      _Stat(
                        'Discoveries',
                        journey?.claims.length ?? store.discoveries,
                        Icons.explore_rounded,
                        width,
                        forest,
                        _cream,
                      ),
                      _Stat(
                        'Days completed',
                        completed,
                        Icons.check_circle_rounded,
                        width,
                        _leaf,
                        ink,
                      ),
                      _Stat(
                        'Experience',
                        journey?.balance('xp') ?? store.balance('xp'),
                        Icons.auto_awesome_rounded,
                        width,
                        _cream,
                        ink,
                      ),
                      _Stat(
                        'Coins',
                        journey?.balance('coins') ?? store.balance('coins'),
                        Icons.paid_rounded,
                        width,
                        gold,
                        ink,
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 26),
              const _SectionTitle('My learner passport', Icons.badge_outlined),
              const SizedBox(height: 12),
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFFAFCF8),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFFC4D9B9)),
                ),
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 5,
                      ),
                      leading: const _DetailIcon(Icons.badge_outlined),
                      title: const Text(
                        'Student number',
                        style: TextStyle(fontSize: 12),
                      ),
                      subtitle: Text(
                        enrollment?.studentNumber ?? 'Preview mode',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                      trailing: enrollment == null
                          ? null
                          : IconButton(
                              tooltip: 'Copy student number',
                              icon: const Icon(
                                Icons.copy_outlined,
                                color: forest,
                              ),
                              onPressed: () async {
                                await Clipboard.setData(
                                  ClipboardData(text: enrollment.studentNumber),
                                );
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Student number copied'),
                                    ),
                                  );
                                }
                              },
                            ),
                    ),
                    const Divider(
                      height: 1,
                      indent: 72,
                      endIndent: 18,
                      color: _leaf,
                    ),
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 5,
                      ),
                      leading: const _DetailIcon(Icons.school_outlined),
                      title: const Text(
                        'Class',
                        style: TextStyle(fontSize: 12),
                      ),
                      subtitle: Text(
                        enrollment?.className ?? 'Tester classroom',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                    ),
                    const Divider(
                      height: 1,
                      indent: 72,
                      endIndent: 18,
                      color: _leaf,
                    ),
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 5,
                      ),
                      leading: const _DetailIcon(Icons.face_outlined),
                      title: const Text(
                        'Learning character',
                        style: TextStyle(fontSize: 12),
                      ),
                      subtitle: Text(
                        store.character.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                icon: const Icon(Icons.school_rounded),
                label: const Text('Open my classroom'),
                style: FilledButton.styleFrom(
                  backgroundColor: forest,
                  foregroundColor: _cream,
                  padding: const EdgeInsets.symmetric(vertical: 17),
                ),
                onPressed: () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => ClassroomScreen(store: store),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.verified_user_outlined,
                    color: forest,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      enrollment == null
                          ? 'Preview progress is saved on this device.'
                          : 'Your school manages your name and student number. Your learning progress is saved to your class account.',
                      style: const TextStyle(
                        fontSize: 12,
                        color: ink,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Halo extends StatelessWidget {
  const _Halo({required this.size});
  final double size;
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: _leaf.withValues(alpha: .12), width: 20),
      ),
    ),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, this.icon);
  final String title;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, color: forest, size: 23),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          title,
          style: const TextStyle(fontFamily: 'Baloo', fontSize: 23, color: ink),
        ),
      ),
    ],
  );
}

class _DetailIcon extends StatelessWidget {
  const _DetailIcon(this.icon);
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(9),
    decoration: BoxDecoration(
      color: mint,
      borderRadius: BorderRadius.circular(13),
    ),
    child: Icon(icon, color: forest, size: 23),
  );
}

class _Stat extends StatelessWidget {
  const _Stat(
    this.label,
    this.value,
    this.icon,
    this.width,
    this.background,
    this.foreground,
  );
  final String label;
  final int value;
  final IconData icon;
  final double width;
  final Color background, foreground;
  @override
  Widget build(BuildContext context) => Container(
    width: width,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: foreground, size: 26),
            const Spacer(),
            Icon(
              Icons.star_rounded,
              color: foreground.withValues(alpha: .25),
              size: 17,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          '$value',
          style: TextStyle(
            fontFamily: 'Baloo',
            fontSize: 34,
            height: 1.1,
            color: foreground,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            color: foreground,
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
      ],
    ),
  );
}
