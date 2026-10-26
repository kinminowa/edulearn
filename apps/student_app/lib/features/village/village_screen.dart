import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import '../../core/student_store.dart';
import 'game_bridge.dart';
import 'village_surface.dart';
import '../gabay/gabay_screen.dart';
import '../gabay/gabay_hub.dart';
import '../gabay/gabay_context.dart';
import '../gabay/gabay_content.dart';
import '../journey/explorer_journal.dart';
import '../journey/gameplay_paths.dart';

class VillageScreen extends StatefulWidget {
  const VillageScreen({super.key, required this.store});
  final StudentStore store;
  @override
  State<VillageScreen> createState() => _VillageScreenState();
}

class _VillageScreenState extends State<VillageScreen>
    with WidgetsBindingObserver {
  GameBridge bridge = GameBridge();
  String? activeInteraction;
  bool busy = false;
  bool gabayOpen = false;
  Future<void> openGabay({String? word}) async {
    if (gabayOpen || busy) return;
    gabayOpen = true;
    bridge.send({'type': 'pause', 'value': true});
    String? request;
    try {
      request = await Navigator.push<String>(
        context,
        MaterialPageRoute<String>(
          builder: (_) => word == null
              ? GabayHubScreen(
                  store: widget.store,
                  gameplay: true,
                  interactionId: activeInteraction,
                )
              : GabayScreen(
                  store: widget.store,
                  dayId: widget.store.journey!.currentDayId,
                  word: word,
                ),
        ),
      );
    } finally {
      gabayOpen = false;
      if (mounted) bridge.send({'type': 'pause', 'value': false});
    }
    if (!mounted) return;
    if (request == 'directions') bridge.send({'type': 'gabayDirection'});
    if (request == 'hint' && activeInteraction != null) {
      busy = true;
      try {
        await widget.store.useHint(activeInteraction!);
        if (mounted) {
          bridge.send({
            'type': 'hintResult',
            'eliminated': widget.store.eliminatedAnswers(activeInteraction!),
            'revealed': widget.store.revealedHints(activeInteraction!),
            'state': progress,
          });
        }
      } catch (_) {
        if (mounted) {
          bridge.send({
            'type': 'error',
            'operation': 'hint',
            'message':
                'The hint could not be confirmed. Reopen the lesson to refresh your saved allowance.',
          });
        }
      } finally {
        busy = false;
      }
    }
  }

  Map<String, dynamic> get progress {
    final j = widget.store.journey!;
    final venue = j.currentVenue;
    final nextIndex = widget.store.curriculum!.venues.indexOf(venue) + 1;
    final next = nextIndex < widget.store.curriculum!.venues.length
        ? widget.store.curriculum!.venues[nextIndex]
        : null;
    return {
      'currentDayId': j.currentDayId,
      'levelNumber':
          widget.store.curriculum!.days.toList().indexWhere(
            (d) => d.id == j.currentDayId,
          ) +
          1,
      'claims': j.claims.toList(),
      'explorationClues': widget.store.explorationClues.toList(),
      'completed': j.completed.toList(),
      'pending': j.pending,
      'statuses': {for (final d in venue.days) d.id: j.status(d.id)},
      'frontier': j.frontier(venue.id),
      'xp': widget.store.xp,
      'coins': j.balance('coins'),
      'hintsRemaining': widget.store.hintsRemaining,
      'hintsRefillAt': widget.store.hintsRefillAt?.millisecondsSinceEpoch,
      'collectibles': j.balance('collectibles'),
      'readyToComplete': j.readyToComplete(j.currentDayId),
      'venueComplete': j.venueComplete(venue.id),
      'yearComplete': j.yearComplete,
      'nextLevel': nextQuarterGameLevel(j)?.id,
      'nextVenue': next == null
          ? null
          : {
              'code': next.code,
              'title': next.title,
              'unlocked': j.venueUnlocked(next.id),
              'playable': next.playable,
            },
    };
  }

  void initialize() => bridge.send({
    'type': 'init',
    'venue': widget.store.journey!.currentVenue.publicData,
    'state': progress,
    'modelUrl': widget.store.character.gameplayModelUrl,
    'character': widget.store.character.name,
  });
  bool nearby(
    Map<String, dynamic> data,
    Map<String, dynamic> target,
    double radius,
  ) {
    final p = data['position'];
    if (p is! Map || p['x'] is! num || p['z'] is! num) return false;
    final dx = (p['x'] as num).toDouble() - (target['x'] as num).toDouble();
    final dz = (p['z'] as num).toDouble() - (target['z'] as num).toDouble();
    return dx.isFinite && dz.isFinite && math.sqrt(dx * dx + dz * dz) <= radius;
  }

  Future<void> receive(Map<String, dynamic> data) async {
    if (!mounted) return;
    final type = data['type'];
    if (type == 'journal' && !busy && !gabayOpen) {
      gabayOpen = true;
      bridge.send({'type': 'pause', 'value': true});
      try {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ExplorerJournalScreen(store: widget.store),
          ),
        );
      } finally {
        gabayOpen = false;
        if (mounted) bridge.send({'type': 'pause', 'value': false});
      }
      return;
    }
    if (type == 'gabay') {
      await openGabay(
        word: data['word'] is String ? data['word'] as String : null,
      );
      return;
    }
    if (type == 'ready') {
      initialize();
      return;
    }
    if (type == 'map') {
      if (!busy) Navigator.pop(context);
      return;
    }
    if (type == 'close') {
      if (!busy) activeInteraction = null;
      return;
    }
    if (busy) return;
    busy = true;
    try {
      final j = widget.store.journey!;
      if (type == 'collectEvidence') {
        final id = data['id'] as String;
        await widget.store.collectEvidence(id);
        final clue = (j.currentDay.data['adventure']['clues'] as List)
            .firstWhere((c) => c['id'] == id);
        if (mounted) {
          bridge.send({
            'type': 'evidenceResult',
            'clue': clue,
            'state': progress,
          });
        }
      } else if (type == 'interact') {
        final i = widget.store.curriculum!.interaction(data['id'] as String);
        if (j.pending != null ||
            i.dayId != j.currentDayId ||
            !j.unlocked(i.dayId) ||
            !nearby(
              data,
              Map<String, dynamic>.from(i.data['position']),
              i.radius + .3,
            )) {
          throw StateError('Approach this discovery first');
        }
        activeInteraction = i.id;
        bridge.send({
          'type': 'question',
          ...i.publicData,
          'gabayWords': wordsForLesson(
            widget.store.curriculum!.day(i.dayId),
          ).map((w) => w.publicData).toList(),
          'claimed': j.claims.contains(i.id),
          'eliminated': widget.store.eliminatedAnswers(i.id),
          'revealed': widget.store.revealedHints(i.id),
        });
      } else if (type == 'hint' && data['id'] == activeInteraction) {
        await widget.store.useHint(activeInteraction!);
        if (mounted) {
          bridge.send({
            'type': 'hintResult',
            'eliminated': widget.store.eliminatedAnswers(activeInteraction!),
            'revealed': widget.store.revealedHints(activeInteraction!),
            'state': progress,
          });
        }
      } else if (type == 'attempt' &&
          data['id'] == activeInteraction &&
          (data['answer'] is int || data['answer'] is List)) {
        final i = widget.store.curriculum!.interaction(activeInteraction!);
        final already = j.claims.contains(i.id);
        final correct = await widget.store.answerLearning(
          i.id,
          data['answer'] as Object,
        );
        if (mounted) {
          bridge.send({
            'type': 'result',
            'id': i.id,
            'correct': correct,
            'alreadyClaimed': already,
            'gabayHint': GabayContext(widget.store, j.currentDay).hint,
            'grants': i.grants,
            'explanation': correct
                ? widget.store.lastLearningExplanation ??
                      i.data['question']['explanation']
                : null,
            'state': progress,
          });
        }
      } else if (type == 'finishDay') {
        final day = j.currentDay;
        if (!nearby(
          data,
          Map<String, dynamic>.from(day.data['destination']),
          2.5,
        )) {
          throw StateError('Reach the day destination first');
        }
        await widget.store.completeDay();
        activeInteraction = null;
        if (mounted) {
          bridge.send({
            'type': 'dayComplete',
            'state': progress,
            'recap':
                'Gabay: Natapos mo ang ${day.title}. Balikan ang ebidensiya at ipaliwanag ang natutuhan mo.',
          });
        }
      } else if (type == 'nextLevel') {
        final next = nextQuarterGameLevel(j);
        if (next == null) throw StateError('No next level in this Markahan');
        await widget.store.selectDay(next.id);
        activeInteraction = null;
        if (mounted) setState(() => bridge = GameBridge());
      } else if (type == 'arrive') {
        final day = widget.store.curriculum!.day(data['dayId'] as String);
        if (!nearby(data, Map<String, dynamic>.from(day.data['entry']), 1)) {
          throw StateError('Arrival is not at the destination');
        }
        await widget.store.arriveDay(day.id);
        if (mounted) bridge.send({'type': 'arrived', 'state': progress});
      }
    } catch (_) {
      if (mounted) {
        bridge.send({
          'type': 'error',
          'operation': type,
          'message':
              'Unable to complete that action. Your saved progress is safe; please try again.',
        });
      }
    } finally {
      busy = false;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => bridge.send({
    'type': 'pause',
    'value':
        gabayOpen ||
        state != AppLifecycleState.resumed &&
            !(kIsWeb && state == AppLifecycleState.inactive),
  });
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    bridge.send({'type': 'pause', 'value': true});
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text(
        'Ang iyong paglalakbay',
        style: TextStyle(fontSize: 16),
      ),
      leading: IconButton(
        tooltip: 'Journey map',
        icon: const Icon(Icons.map_outlined),
        onPressed: () => Navigator.pop(context),
      ),
      toolbarHeight: 48,
      actions: [
        IconButton(
          tooltip: 'Gabay · Chinese / English help',
          icon: const Icon(Icons.translate),
          onPressed: () => openGabay(),
        ),
      ],
    ),
    body: SafeArea(
      child: VillageSurface(
        key: ObjectKey(bridge),
        bridge: bridge,
        onMessage: receive,
      ),
    ),
  );
}
