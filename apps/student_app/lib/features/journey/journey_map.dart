import 'package:flutter/material.dart';
import '../../core/student_store.dart';
import '../../core/theme.dart';
import '../village/village_screen.dart';
import '../journey/curriculum.dart';
import 'chapter_preview_map.dart';
import 'gameplay_paths.dart';

// Projected platform centers from QuestMap_Teritoryo.blend's portrait camera.
const trailPoints = [
  Offset(0.75324, 0.79036),
  Offset(0.26579, 0.69088),
  Offset(0.7033, 0.52259),
  Offset(0.31529, 0.38729),
  Offset(0.66901, 0.34177),
  Offset(0.40258, 0.26125),
];

class JourneyMapScreen extends StatefulWidget {
  const JourneyMapScreen({
    super.key,
    required this.store,
    this.venueId,
    this.initialDayId,
  });
  final StudentStore store;
  final String? venueId;
  final String? initialDayId;
  @override
  State<JourneyMapScreen> createState() => _JourneyMapScreenState();
}

class _JourneyMapScreenState extends State<JourneyMapScreen> {
  StudentStore get store => widget.store;
  bool opening = false;
  int? selectedPage;
  bool initialPageApplied = false;
  @override
  void initState() {
    super.initState();
    if (widget.initialDayId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) enter(store.curriculum!.day(widget.initialDayId!));
      });
    }
  }

  Future<void> enter(LearningDay day) async {
    final j = store.journey!;
    final venue = store.curriculum!.venue(day.venueId);
    String? message;
    if (!j.unlocked(day.id)) {
      message = 'Complete the previous quest to unlock this stage.';
    } else if (!venue.playable) {
      message =
          'Venue ${venue.code} unlocked! Its world and lessons are coming soon.';
    } else if (j.pending != null && day.id != j.currentDayId) {
      message = 'Tap your current quest to resume the journey.';
    }
    if (message != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
      return;
    }
    if (opening) return;
    setState(() => opening = true);
    try {
      if (j.pending == null) await store.selectDay(day.id);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => VillageScreen(store: store)),
      );
      final next = nextQuarterGameLevel(store.journey!);
      if (mounted && next != null) {
        await store.selectDay(next.id);
        selectedPage = null;
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open this quest. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => store.curriculum!.gradeLevel != null
        ? ChapterPreviewMap(
            store: store,
            opening: opening,
            initialVenueId: widget.venueId,
            onEnter: enter,
            onBack: () => Navigator.pop(context),
          )
        : Scaffold(
            backgroundColor: const Color(0xFFA5CE96),
            body: SafeArea(
              child: LayoutBuilder(
                builder: (context, viewport) {
                  final height = viewport.maxHeight < 720
                      ? 720.0
                      : viewport.maxHeight;
                  return SingleChildScrollView(
                    child: SizedBox(
                      height: height,
                      child: LayoutBuilder(
                        builder: (context, box) {
                          final width = box.maxWidth;
                          final radius = (width * .06).clamp(24.0, 32.0);
                          final chapters = store.curriculum!.gradeLevel == null
                              ? null
                              : store.curriculum!.venues
                                    .where(
                                      (v) =>
                                          v.data['environment']?['mapScope'] !=
                                              'quarter' ||
                                          v.id ==
                                              store.curriculum!.venues
                                                  .firstWhere(
                                                    (n) =>
                                                        n.data['quarter'] ==
                                                        v.data['quarter'],
                                                  )
                                                  .id,
                                    )
                                    .toList();
                          if (!initialPageApplied &&
                              widget.venueId != null &&
                              chapters != null) {
                            selectedPage = chapters.indexWhere(
                              (v) => v.id == widget.venueId,
                            );
                            initialPageApplied = true;
                          }
                          final initialVenue = store.journey!.currentVenue;
                          final chapterPage = chapters == null
                              ? 0
                              : (selectedPage ??
                                        chapters.indexWhere(
                                          (v) =>
                                              v.id == initialVenue.id ||
                                              (v.data['environment']?['mapScope'] ==
                                                      'quarter' &&
                                                  v.data['quarter'] ==
                                                      initialVenue
                                                          .data['quarter']),
                                        ))
                                    .clamp(0, chapters.length - 1);
                          final scoped =
                              chapters?[chapterPage] ??
                              (widget.venueId == null
                                  ? null
                                  : store.curriculum!.venue(widget.venueId!));
                          final wholeMap =
                              scoped?.data['environment']?['mapScope'] ==
                              'quarter';
                          final nodeRadius = wholeMap ? 11.0 : radius;
                          final rawPoints =
                              scoped?.data['environment']?['mapPoints']
                                  as List?;
                          final points = rawPoints == null
                              ? trailPoints
                              : [
                                  for (final p in rawPoints)
                                    Offset(
                                      (p['x'] as num).toDouble(),
                                      (p['y'] as num).toDouble(),
                                    ),
                                ];
                          final allDays = wholeMap
                              ? store.curriculum!
                                    .quarterVenues(
                                      scoped!.data['quarter'] as int,
                                    )
                                    .expand((v) => v.days)
                                    .toList()
                              : scoped?.days ?? store.curriculum!.days.toList();
                          final currentIndex = allDays.indexWhere(
                            (d) => d.id == store.journey!.currentDayId,
                          );
                          final page = scoped != null
                              ? 0
                              : selectedPage ??
                                    (currentIndex < 0
                                        ? 0
                                        : currentIndex ~/ points.length);
                          final start = page * points.length;
                          final days = allDays
                              .skip(start)
                              .take(points.length)
                              .toList();
                          final j = store.journey!;
                          final displayStart = scoped == null
                              ? start
                              : store.curriculum!.days.toList().indexWhere(
                                  (d) => d.id == allDays.first.id,
                                );
                          final markerVisible =
                              currentIndex >= start &&
                              currentIndex < start + days.length;
                          final marker =
                              points[(currentIndex - start).clamp(
                                0,
                                days.length - 1,
                              )];
                          return Stack(
                            children: [
                              Positioned.fill(
                                child: InteractiveViewer(
                                  panEnabled: wholeMap,
                                  scaleEnabled: wholeMap,
                                  minScale: 1,
                                  maxScale: wholeMap ? 4 : 1,
                                  child: Stack(
                                    children: [
                                      Positioned.fill(
                                        child: Image.asset(
                                          rawPoints == null
                                              ? 'assets/images/quest_territory_background.png'
                                              : scoped!.data['environment']['mapImage']
                                                    as String,
                                          fit: BoxFit.fill,
                                        ),
                                      ),

                                      for (int i = 0; i < days.length; i++)
                                        Positioned(
                                          left:
                                              width * points[i].dx - nodeRadius,
                                          top:
                                              height * points[i].dy -
                                              nodeRadius,
                                          child: Semantics(
                                            label:
                                                'Quest ${displayStart + i + 1}, Venue ${store.curriculum!.venue(days[i].venueId).code}, Day ${days[i].number}, ${j.status(days[i].id)}',
                                            child: SizedBox(
                                              width: nodeRadius * 2,
                                              height: nodeRadius * 2,
                                              child: DecoratedBox(
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  boxShadow: const [
                                                    BoxShadow(
                                                      color: Color(0x66514A20),
                                                      offset: Offset(1, 4),
                                                      blurRadius: 1,
                                                    ),
                                                  ],
                                                  gradient: LinearGradient(
                                                    begin: Alignment.topLeft,
                                                    end: Alignment.bottomRight,
                                                    colors:
                                                        !j.unlocked(days[i].id)
                                                        ? [
                                                            const Color(
                                                              0xFF758763,
                                                            ),
                                                            const Color(
                                                              0xFF536B4D,
                                                            ),
                                                          ]
                                                        : [
                                                            const Color(
                                                              0xFF9BCC68,
                                                            ),
                                                            const Color(
                                                              0xFF5F9D45,
                                                            ),
                                                          ],
                                                  ),
                                                ),
                                                child: OutlinedButton(
                                                  style:
                                                      OutlinedButton.styleFrom(
                                                        padding:
                                                            EdgeInsets.zero,
                                                        shape:
                                                            const CircleBorder(),
                                                        side: const BorderSide(
                                                          color: Color(
                                                            0xFFD7B653,
                                                          ),
                                                          width: 3,
                                                        ),
                                                      ),
                                                  onPressed: opening
                                                      ? null
                                                      : () => enter(days[i]),
                                                  child: !j.unlocked(days[i].id)
                                                      ? Column(
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          children: [
                                                            Icon(
                                                              Icons
                                                                  .lock_outline_rounded,
                                                              color: Color(
                                                                0xFF233C24,
                                                              ),
                                                              size: wholeMap
                                                                  ? 7
                                                                  : 16,
                                                            ),
                                                            Text(
                                                              '${displayStart + i + 1}',
                                                              style: TextStyle(
                                                                fontSize:
                                                                    wholeMap
                                                                    ? 8
                                                                    : 14,
                                                                color: Colors
                                                                    .white,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold,
                                                              ),
                                                            ),
                                                          ],
                                                        )
                                                      : j.completed.contains(
                                                          days[i].id,
                                                        )
                                                      ? Icon(
                                                          Icons.check_rounded,
                                                          size: wholeMap
                                                              ? 12
                                                              : 24,
                                                          color: Colors.white,
                                                        )
                                                      : Text(
                                                          '${displayStart + i + 1}',
                                                          style:
                                                              const TextStyle(
                                                                fontSize: 11,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w900,
                                                                color: Colors
                                                                    .white,
                                                              ),
                                                        ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      if (markerVisible)
                                        AnimatedPositioned(
                                          duration: const Duration(
                                            milliseconds: 600,
                                          ),
                                          left:
                                              width * marker.dx -
                                              (wholeMap ? 20 : 35),
                                          top:
                                              height * marker.dy -
                                              (wholeMap ? 58 : 110),
                                          child: IgnorePointer(
                                            child: Image.asset(
                                              store.character.markerAsset,
                                              width: wholeMap ? 40 : 70,
                                              height: wholeMap ? 60 : 108,
                                              fit: BoxFit.contain,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              Positioned(
                                bottom: 12,
                                right: 12,
                                child: Row(
                                  children: [
                                    IconButton.filled(
                                      tooltip: 'Previous levels',
                                      onPressed:
                                          (chapters != null
                                              ? chapterPage > 0
                                              : page > 0)
                                          ? () => setState(
                                              () => selectedPage =
                                                  chapters != null
                                                  ? chapterPage - 1
                                                  : page - 1,
                                            )
                                          : null,
                                      icon: const Icon(Icons.chevron_left),
                                    ),
                                    const SizedBox(width: 8),
                                    IconButton.filled(
                                      tooltip: 'Next levels',
                                      onPressed:
                                          (chapters != null
                                              ? chapterPage + 1 <
                                                    chapters.length
                                              : start + points.length <
                                                    allDays.length)
                                          ? () => setState(
                                              () => selectedPage =
                                                  chapters != null
                                                  ? chapterPage + 1
                                                  : page + 1,
                                            )
                                          : null,
                                      icon: const Icon(Icons.chevron_right),
                                    ),
                                  ],
                                ),
                              ),
                              Positioned(
                                left: 12,
                                top: 10,
                                child: IconButton.filled(
                                  tooltip: 'Back to Quest dashboard',
                                  style: IconButton.styleFrom(
                                    backgroundColor: const Color(0xFF438653),
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                  onPressed: () => Navigator.pop(context),
                                  icon: const Icon(Icons.arrow_back),
                                ),
                              ),
                              if (store.curriculum!.gradeLevel != null)
                                Positioned(
                                  left: 76,
                                  right: 16,
                                  top: 12,
                                  child: Card(
                                    color: const Color(0xFFFFF8DC),
                                    child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Text(
                                        wholeMap
                                            ? 'Grade ${store.curriculum!.gradeLevel} • Q${scoped!.data['quarter']} · Whole map\n${allDays.length} levels · Pinch to zoom'
                                            : 'Grade ${store.curriculum!.gradeLevel} • ${(scoped ?? j.currentVenue).code}\n${(scoped ?? j.currentVenue).title}',
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: forest,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              Positioned(
                                left: 16,
                                top: height * .945,
                                child: Text(
                                  'Levels ${displayStart + 1}–${displayStart + days.length}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12,
                                    shadows: [
                                      Shadow(color: forest, blurRadius: 3),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
  );
}

class TrailPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..moveTo(size.width * .18, size.height * .95);
    var previous = Offset(size.width * .18, size.height * .95);
    for (final p in trailPoints) {
      final target = Offset(p.dx * size.width, p.dy * size.height);
      final dy = (target.dy - previous.dy) * .5;
      path.cubicTo(
        previous.dx,
        previous.dy + dy,
        target.dx,
        target.dy - dy,
        target.dx,
        target.dy,
      );
      previous = target;
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFD1A626)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFFFE56B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(covariant TrailPainter oldDelegate) => false;
}
