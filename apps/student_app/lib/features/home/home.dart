import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/student_store.dart';
import '../../core/theme.dart';
import '../character/rizal_view.dart';
import '../character/character_selection.dart';
import 'quest_dashboard.dart';
import '../onboarding/student_session.dart';
import '../classroom/classroom_screen.dart';
import '../profile/student_profile.dart';
import '../gabay/gabay_hub.dart';
import '../journey/curriculum.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.store});
  final StudentStore store;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool celebrate = false;
  Timer? timer;
  Future<void> previewGrade() async {
    final grade = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text('Try another grade'),
              subtitle: Text(
                'Each grade keeps its own saved practice progress.',
              ),
            ),
            for (final n in [4, 5, 6])
              ListTile(
                title: Text('Grade $n'),
                selected: widget.store.curriculum?.gradeLevel == n,
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(context, n),
              ),
          ],
        ),
      ),
    );
    if (grade == null || grade == widget.store.curriculum?.gradeLevel) return;
    StudentStore? next;
    try {
      final curriculum = await Curriculum.loadGrade(grade);
      next = StudentStore(
        LocalProgressRepository(trackId: curriculum.trackId),
        catalog: widget.store.catalog,
        curriculum: curriculum,
      );
      await next.restore();
      if (next.name.isEmpty) {
        await next.enter(
          widget.store.name.isEmpty ? 'Tester' : widget.store.name,
        );
      }
      if (next.characterId == null) {
        await next.chooseCharacter(widget.store.character.id);
      }
      if (!mounted) {
        next.dispose();
        return;
      }
      final target = next;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(builder: (_) => HomeScreen(store: target)),
      );
    } catch (_) {
      next?.dispose();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not load that grade. Please try again.'),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  void openDashboard() => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => QuestDashboard(store: widget.store)),
  );

  void greet() {
    HapticFeedback.lightImpact();
    setState(() => celebrate = true);
    timer?.cancel();
    timer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => celebrate = false);
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) => Scaffold(body: SafeArea(child: home(context))),
  );
  Widget home(BuildContext context) => Container(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFDCEED4), Color(0xFFACD49C)],
      ),
    ),
    child: ListView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 18),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'MAGANDANG ARAW',
                    style: TextStyle(
                      fontSize: 10,
                      letterSpacing: 1.6,
                      color: forest,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    'Hi, ${widget.store.name}!',
                    style: Theme.of(context).textTheme.headlineMedium,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (StudentSession.maybeOf(context) != null)
              IconButton(
                tooltip: 'Switch student',
                icon: const Icon(Icons.logout),
                onPressed: () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Switch student account?'),
                      content: const Text(
                        'Your progress stays saved. To sign in again after switching, you may need a new join code from your teacher.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('Stay signed in'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Switch account'),
                        ),
                      ],
                    ),
                  );
                  if (confirmed != true || !context.mounted) return;
                  try {
                    await StudentSession.maybeOf(context)!.signOut();
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Could not sign out. Please try again.',
                          ),
                        ),
                      );
                    }
                  }
                },
              ),
            ProfileButton(store: widget.store),
          ],
        ),
        const SizedBox(height: 15),
        if (widget.store.repository is LocalProgressRepository)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: previewGrade,
              icon: const Icon(Icons.school_outlined),
              label: const Text('Try another grade'),
            ),
          ),
        if (widget.store.curriculum?.gradeLevel != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              'Grade ${widget.store.curriculum!.gradeLevel} • ${widget.store.journey!.currentVenue.code} • Araling Panlipunan',
              style: const TextStyle(
                color: forest,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        Row(
          children: [
            const Icon(Icons.bolt_rounded, color: forest, size: 18),
            Text(
              '${widget.store.xp} XP',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            const Spacer(),
            Text(
              '${widget.store.journey?.completed.length ?? 0}/${widget.store.curriculum?.days.length ?? 25} missions',
            ),
          ],
        ),
        const SizedBox(height: 7),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value:
                (widget.store.journey?.completed.length ?? 0) /
                (widget.store.curriculum?.days.length ?? 25),
            minHeight: 7,
            backgroundColor: Colors.white60,
            color: forest,
          ),
        ),
        const SizedBox(height: 23),
        Text(
          widget.store.character.name,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w900,
            color: ink,
          ),
        ),
        const Text(
          'Ang iyong kasama sa pagkatuto',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11),
        ),
        const SizedBox(height: 10),
        Container(
          height: 300,
          decoration: BoxDecoration(
            gradient: const RadialGradient(
              colors: [Color(0xFFF3F9DD), Color(0x00F3F9DD)],
            ),
            borderRadius: BorderRadius.circular(40),
          ),
          child: CompanionView(
            character: widget.store.character,
            showPlatform: true,
            celebrating: celebrate,
          ),
        ),
        const Text(
          '↔  Drag to explore in 3D',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: ink),
        ),
        const SizedBox(height: 10),
        Center(
          child: OutlinedButton.icon(
            onPressed: celebrate ? null : greet,
            icon: Icon(
              celebrate ? Icons.auto_awesome : Icons.waving_hand_outlined,
              size: 18,
            ),
            label: Text(
              celebrate
                  ? 'Tara! Kaya mo ’yan!'
                  : 'Say hello to ${widget.store.character.name}',
            ),
          ),
        ),
        Center(
          child: TextButton.icon(
            onPressed: () {
              timer?.cancel();
              setState(() => celebrate = false);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CharacterSelectionScreen(
                    store: widget.store,
                    fromHome: true,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.people_outline),
            label: const Text('Change character'),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            leading: const Icon(Icons.record_voice_over_rounded, color: forest),
            title: const Text('Gabay · Learning companion'),
            subtitle: const Text('Chinese & English help · Listen and learn'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => GabayHubScreen(store: widget.store),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        InkWell(
          onTap: openDashboard,
          borderRadius: BorderRadius.circular(22),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .75),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  backgroundColor: Color(0xFFD6EBC6),
                  child: Icon(Icons.auto_stories, color: forest),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (widget.store.journey?.venueComplete(
                                  widget.store.journey!.currentVenue.id,
                                ) ??
                                false)
                            ? 'Ang galing mo!'
                            : 'Your next adventure',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        (widget.store.journey?.venueComplete(
                                  widget.store.journey!.currentVenue.id,
                                ) ??
                                false)
                            ? '${widget.store.journey?.currentVenue.code ?? 'A'} completed'
                            : 'Venue ${widget.store.journey?.currentVenue.code ?? 'A'} · Day ${widget.store.journey?.currentDay.number ?? 1}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.arrow_forward_rounded, color: forest),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: openDashboard,
          child: const Text('Let’s Go!  →'),
        ),
        const SizedBox(height: 10),
        if (StudentSession.maybeOf(context) case final session?) ...[
          OutlinedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => ClassroomScreen(store: widget.store),
              ),
            ),
            icon: const Icon(Icons.menu_book_outlined),
            label: const Text('Classroom · Lessons & classwork'),
          ),
          Text(
            '${session.enrollment.className} · ${session.enrollment.studentNumber}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11),
          ),
        ],
        Text(
          StudentSession.maybeOf(context) == null
              ? 'Student preview · Sample learning content'
              : 'Connected to your class · Progress saved securely',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 10),
        ),
      ],
    ),
  );
}
