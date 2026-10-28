import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/characters.dart';
import 'characters.dart';
import 'character_sidebars.dart';
import 'home_focus_scene.dart';
import 'home_character_tap.dart'
    if (dart.library.js_interop) 'home_character_tap_web.dart'
    as character_taps;
import '../../core/student_store.dart';
import '../character/rizal_view.dart';
import 'quest_dashboard.dart';
import '../onboarding/student_session.dart';
import '../classroom/classroom_screen.dart';
import '../profile/student_profile.dart';
import '../gabay/gabay_hub.dart';
import '../journey/curriculum.dart';
import '../journey/lesson_library.dart';

const _homeMint = Color(0xFFBFE3B4);
const _homeGreen = Color(0xFF1E6B2E);
const _homeText = Color(0xFF173D22);
const _homeTrack = Color(0xFFE9F5E5);

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.store, this.companion});
  final StudentStore store;
  // Allows layout tests to replace the native model view.
  final Widget? companion;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  void Function()? _removeCharacterTap;
  bool _focused = false;
  bool _introRequested = false;
  bool _pickerRequested = false;
  HomeCharacter? _inspected;
  bool _savingCharacter = false;
  HomeCharacter get _selected => HomeCharacter.find(widget.store.characterId);
  late Future<void> _characterReady;
  String get _selectionKey => 'home.character.${widget.store.name}';

  @override
  void initState() {
    super.initState();
    _characterReady = _restoreCharacter();
    _removeCharacterTap = character_taps.registerHomeCharacterTap(
      () {
        if (mounted &&
            !_focused &&
            ModalRoute.of(context)?.isCurrent == true &&
            !(_scaffoldKey.currentState?.isEndDrawerOpen ?? false) &&
            !(_scaffoldKey.currentState?.isDrawerOpen ?? false)) {
          _openFocus();
        }
      },
      onSceneBackdropTap: () {
        if (mounted &&
            _focused &&
            !_introRequested &&
            !_pickerRequested &&
            ModalRoute.of(context)?.isCurrent == true &&
            !(_scaffoldKey.currentState?.isEndDrawerOpen ?? false) &&
            !(_scaffoldKey.currentState?.isDrawerOpen ?? false)) {
          _closeFocus();
        }
      },
    );
  }

  @override
  void dispose() {
    _removeCharacterTap?.call();
    super.dispose();
  }

  Future<void> _restoreCharacter() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final saved = preferences.getString(_selectionKey);
      final character = HomeCharacter.find(saved);
      if (saved != null &&
          character.id == saved &&
          character.isUnlocked(widget.store)) {
        await widget.store.chooseCharacter(character.id);
        if (!await preferences.remove(_selectionKey)) {
          throw StateError('Legacy character selection could not be migrated');
        }
      } else if (widget.store.characterId == null) {
        await widget.store.chooseCharacter(HomeCharacter.all.first.id);
      }
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not restore your character. Please select it again.',
            ),
          ),
        );
      }
    }
  }

  void _openFocus() => setState(() => _focused = true);
  void _closeFocus() => setState(() => _focused = false);

  void _openIntroduction([HomeCharacter? character]) {
    setState(() {
      _inspected = character ?? _selected;
      _introRequested = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scaffoldKey.currentState?.openDrawer();
    });
  }

  void _browseCharacters() {
    setState(() => _pickerRequested = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scaffoldKey.currentState?.openEndDrawer();
    });
  }

  Widget _introductionButton() => IconButton(
    tooltip: 'Meet your character',
    onPressed: _openIntroduction,
    style: IconButton.styleFrom(
      backgroundColor: _homeTrack,
      foregroundColor: _homeGreen,
    ),
    icon: const Icon(Icons.auto_stories_outlined, size: 21),
  );

  Future<void> _useCharacter(HomeCharacter character) async {
    if (_savingCharacter || !character.isUnlocked(widget.store)) return;
    setState(() => _savingCharacter = true);
    try {
      await _characterReady;
      final preferences = await SharedPreferences.getInstance();
      if (preferences.containsKey(_selectionKey) &&
          !await preferences.remove(_selectionKey)) {
        throw StateError('Old character selection could not be cleared');
      }
      await widget.store.chooseCharacter(character.id);
      if (!mounted) return;
      setState(() {
        _inspected = character;
      });
      _scaffoldKey.currentState?.closeEndDrawer();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save your character. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _savingCharacter = false);
    }
  }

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

  Future<void> openDashboard() async {
    await _characterReady;
    if (!mounted || _savingCharacter || widget.store.characterId == null) {
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => QuestDashboard(store: widget.store)),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Full-screen destinations keep Home in the navigator. Unmount its 3D
    // WebView while covered so it cannot keep a GPU context/render loop alive
    // underneath the village or other routes.
    final routeVisible = ModalRoute.of(context)?.isCurrent ?? true;
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) => PopScope(
        canPop: !_focused,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) {
            if (_scaffoldKey.currentState?.isEndDrawerOpen ?? false) {
              _scaffoldKey.currentState?.closeEndDrawer();
            } else if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
              _scaffoldKey.currentState?.closeDrawer();
            } else if (_focused) {
              _closeFocus();
            }
          }
        },
        child: Scaffold(
          key: _scaffoldKey,
          backgroundColor: _homeMint,
          endDrawerEnableOpenDragGesture: false,
          drawerEnableOpenDragGesture: false,
          onDrawerChanged: (open) {
            if (!open && _introRequested) {
              setState(() => _introRequested = false);
            }
          },
          onEndDrawerChanged: (open) {
            if (!open && _pickerRequested) {
              setState(() => _pickerRequested = false);
            }
          },
          drawer: !_introRequested
              ? null
              : CharacterIntroductionSidebar(
                  character: _inspected ?? _selected,
                  onClose: () => _scaffoldKey.currentState?.closeDrawer(),
                  onBrowse: _browseCharacters,
                ),
          endDrawer: _pickerRequested ? _characterSidebar() : null,
          body: Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: _homeMint),
              SafeArea(
                child: !routeVisible
                    ? const SizedBox.expand()
                    : AnimatedSwitcher(
                        duration: MediaQuery.of(context).disableAnimations
                            ? Duration.zero
                            : const Duration(milliseconds: 420),
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: ScaleTransition(
                            scale: Tween<double>(begin: .86, end: 1).animate(
                              CurvedAnimation(
                                parent: animation,
                                curve: Curves.easeOutCubic,
                              ),
                            ),
                            child: child,
                          ),
                        ),
                        child: _focused ? _focusView() : home(context),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget home(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
    child: Column(
      key: const ValueKey('normal-home'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            _introductionButton(),
            const Spacer(),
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
            ProfileButton(
              store: widget.store,
              backgroundColor: _homeTrack,
              foregroundColor: _homeGreen,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: 'Magandang araw, '),
              TextSpan(
                text: widget.store.name,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14, color: _homeText),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(
              '${widget.store.xp} XP',
              style: const TextStyle(fontSize: 11, color: _homeText),
            ),
            if (widget.store.curriculum?.gradeLevel != null)
              Expanded(
                child: Text(
                  ' | Grade ${widget.store.curriculum!.gradeLevel} • ${widget.store.journey!.currentVenue.code} • Araling Panlipunan',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: _homeText),
                ),
              ),
          ],
        ),
        InkWell(
          key: const ValueKey('open-learning-progress'),
          onTap: () => Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (_) => LessonLibraryScreen(store: widget.store),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              'Learning progress · ${widget.store.journey?.completed.length ?? 0}/${widget.store.curriculum?.days.length ?? 25} gameplay levels',
              style: const TextStyle(
                fontSize: 10,
                color: _homeText,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value:
                (widget.store.journey?.completed.length ?? 0) /
                (widget.store.curriculum?.days.length ?? 25),
            minHeight: 5,
            backgroundColor: _homeTrack,
            color: _homeGreen,
          ),
        ),
        if (widget.store.repository is LocalProgressRepository)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: _homeGreen,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
              ),
              onPressed: previewGrade,
              icon: const Icon(Icons.school_outlined, size: 16),
              label: const Text(
                'Try another grade',
                style: TextStyle(fontSize: 11),
              ),
            ),
          ),
        Expanded(
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0, .15),
                colors: [Color(0xE6FFFFFF), Color(0x70FFFFFF), _homeMint],
                stops: [0, .45, .92],
                radius: .48,
              ),
            ),
            child: Column(
              children: [
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _selected.name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: _homeText,
                    ),
                  ),
                ),
                const Text(
                  'Ang iyong kasama sa pagkatuto',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _homeText,
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 12),
                    child: GestureDetector(
                      key: const ValueKey('home-character-area'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _openFocus,
                      child:
                          widget.companion ??
                          (_selected.id == 'andres'
                              ? CompanionView(
                                  character: LearningCharacter.find('andres')!,
                                  showPlatform: true,
                                  homePresentation: true,
                                  onTap: _openFocus,
                                )
                              : Center(
                                  child: FractionallySizedBox(
                                    widthFactor: .78,
                                    heightFactor: .78,
                                    child: Image.asset(
                                      _selected.imagePath,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                )),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
          child: InkWell(
            borderRadius: BorderRadius.circular(28),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => GabayHubScreen(store: widget.store),
              ),
            ),

            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.record_voice_over_rounded,
                        color: _homeGreen,
                        size: 18,
                      ),
                      SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Gabay · Learning companion',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: _homeGreen,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    'Chinese & English help · Listen and learn',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10, color: _homeGreen),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        InkWell(
          onTap: openDashboard,
          borderRadius: BorderRadius.circular(22),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _homeGreen,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        (widget.store.journey?.venueComplete(
                                  widget.store.journey!.currentVenue.id,
                                ) ??
                                false)
                            ? '${widget.store.journey?.currentVenue.code ?? 'A'} completed'
                            : 'Venue ${widget.store.journey?.currentVenue.code ?? 'A'} · Day ${widget.store.journey?.currentDay.number ?? 1}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const CircleAvatar(
                  backgroundColor: Colors.white,
                  child: Icon(Icons.play_arrow_rounded, color: _homeGreen),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (StudentSession.maybeOf(context) != null) ...[
          OutlinedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => ClassroomScreen(store: widget.store),
              ),
            ),
            icon: const Icon(Icons.menu_book_outlined),
            label: const Text(
              'Classroom · Lessons & classwork',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (StudentSession.maybeOf(context) == null)
          const Text(
            'Student preview · Sample learning content',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10),
          ),
      ],
    ),
  );

  Widget _focusView() => Column(
    key: const ValueKey('character-focus'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 20, 0),
        child: Row(
          children: [
            TextButton.icon(
              onPressed: _closeFocus,
              icon: const Icon(Icons.arrow_back),
              label: const Text('Back'),
              style: TextButton.styleFrom(foregroundColor: _homeGreen),
            ),
            _introductionButton(),
            const Spacer(),
            ProfileButton(
              store: widget.store,
              backgroundColor: _homeTrack,
              foregroundColor: _homeGreen,
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
        child: Text(
          _selected.name,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: _homeText,
          ),
        ),
      ),
      Expanded(
        child: _pickerRequested
            ? const SizedBox.expand()
            : HomeFocusScene(character: _selected, onBackdropTap: () {}),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextButton.icon(
              onPressed: _browseCharacters,
              icon: const Icon(Icons.people_outline),
              label: const Text('Change character'),
              style: TextButton.styleFrom(
                foregroundColor: _homeGreen,
                backgroundColor: Colors.white.withValues(alpha: .88),
              ),
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: openDashboard,
              style: FilledButton.styleFrom(
                backgroundColor: _homeGreen,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28),
                ),
              ),
              child: const Text(
                'Tara, laro na!',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _characterSidebar() => CharacterPickerSidebar(
    selected: _inspected ?? _selected,
    store: widget.store,
    saving: _savingCharacter,
    onUse: _useCharacter,
    onClose: () => _scaffoldKey.currentState?.closeEndDrawer(),
    onLearnMore: _openIntroduction,
  );
}
