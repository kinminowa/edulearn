import 'package:flutter/material.dart';
import '../../core/student_store.dart';
import '../../core/theme.dart';
import 'curriculum.dart';
import 'gameplay_paths.dart';
import 'quarter_preview_art.dart';
import 'quarter_preview_scene.dart';
import 'lesson_library.dart';

/// The same quarter map is reused for each page of 5 or 7 gameplay levels.
class ChapterPreviewMap extends StatefulWidget {
  const ChapterPreviewMap({
    super.key,
    required this.store,
    required this.opening,
    required this.onEnter,
    required this.onBack,
    this.initialVenueId,
    this.enable3d = true,
  });
  final StudentStore store;
  final bool opening, enable3d;
  final ValueChanged<LearningDay> onEnter;
  final VoidCallback onBack;
  final String? initialVenueId;
  @override
  State<ChapterPreviewMap> createState() => _ChapterPreviewMapState();
}

class _ChapterPreviewMapState extends State<ChapterPreviewMap> {
  int? _quarter, _page;
  int _resetVersion = 0;
  final _failed3d = <int>{};
  @override
  void initState() {
    super.initState();
    if (widget.initialVenueId != null) {
      final c = widget.store.curriculum!;
      final venue = c.venue(widget.initialVenueId!);
      _quarter = venue.data['quarter'] as int;
      final current = widget.store.journey!.currentDay;
      _page = GamePathPage.containing(
        c,
        _quarter!,
        current.venueId == venue.id ? current.id : venue.days.first.id,
      );
    }
  }

  void _enter(LearningDay day) {
    if (widget.opening || !canPlayLesson(widget.store, day)) return;
    setState(() => _page = null);
    widget.onEnter(day);
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store, journey = store.journey!, c = store.curriculum!;
    final quarters = c.quarterNumbers;
    final quarter = _quarter ?? journey.currentVenue.data['quarter'] as int;
    final quarterIndex = quarters.indexOf(quarter);
    final paths = GamePathPage(
      c,
      quarter,
      _page ?? GamePathPage.containing(c, quarter, journey.currentDayId),
    );
    final days = paths.levels, points = quarterPreviewPoints[quarter]!;
    final show3d =
        widget.enable3d && !_failed3d.contains(quarter) && !widget.opening;
    void changeQuarter(int q) => setState(() {
      _quarter = q;
      _page = null;
    });
    return Scaffold(
      backgroundColor: const Color(0xFFA5CE96),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            final fitted = applyBoxFit(
              BoxFit.contain,
              const Size(600, 1000),
              size,
            );
            final map = Alignment.center.inscribe(
              fitted.destination,
              Offset.zero & size,
            );
            final radius = (size.width * .04).clamp(13.0, 18.0);
            return Stack(
              children: [
                Positioned.fill(
                  child: Image.asset(
                    'assets/village/previews/sky-water.png',
                    fit: BoxFit.cover,
                  ),
                ),
                const Positioned.fill(
                  child: ColoredBox(color: Color(0x33E9F5E5)),
                ),
                if (show3d)
                  Positioned.fill(
                    top: 104,
                    bottom: 120,
                    child: QuarterPreviewScene(
                      quarter: quarter,
                      store: store,
                      levels: days,
                      resetVersion: _resetVersion,
                      onLevel: (id) =>
                          _enter(days.firstWhere((d) => d.id == id)),
                      onUnavailable: () {
                        if (mounted) setState(() => _failed3d.add(quarter));
                      },
                    ),
                  )
                else ...[
                  Positioned.fromRect(
                    rect: map,
                    child: Image.asset(
                      quarterPreviewAssets[quarter]!,
                      fit: BoxFit.fill,
                    ),
                  ),
                  for (var i = 0; i < days.length; i++)
                    Positioned(
                      left: map.left + map.width * points[i].dx - radius,
                      top: map.top + map.height * points[i].dy - radius,
                      child: Semantics(
                        button: true,
                        label:
                            'Level ${paths.number(days[i])}, ${days[i].title}, ${journey.status(days[i].id)}',
                        child: Tooltip(
                          message:
                              'Level ${paths.number(days[i])} · ${days[i].title}',
                          child: SizedBox(
                            width: radius * 2,
                            height: radius * 2,
                            child: OutlinedButton(
                              key: ValueKey('path-stop-${days[i].id}'),
                              onPressed:
                                  !widget.opening &&
                                      canPlayLesson(store, days[i])
                                  ? () => _enter(days[i])
                                  : null,
                              style: OutlinedButton.styleFrom(
                                padding: EdgeInsets.zero,
                                backgroundColor: journey.unlocked(days[i].id)
                                    ? const Color(0xFF5F9D45)
                                    : const Color(0xFF536B4D),
                                foregroundColor: Colors.white,
                                shape: const CircleBorder(),
                                side: const BorderSide(
                                  color: Color(0xFFD7B653),
                                  width: 2,
                                ),
                              ),
                              child: journey.completed.contains(days[i].id)
                                  ? const Icon(Icons.check_rounded, size: 18)
                                  : !journey.unlocked(days[i].id)
                                  ? const Icon(Icons.lock_rounded, size: 15)
                                  : Text(
                                      '${paths.number(days[i])}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  for (var i = 0; i < days.length; i++)
                    if (days[i].id == journey.currentDayId)
                      AnimatedPositioned(
                        duration: const Duration(milliseconds: 600),
                        left: map.left + map.width * points[i].dx - 29,
                        top: map.top + map.height * points[i].dy - 88,
                        child: IgnorePointer(
                          child: Image.asset(
                            store.character.markerAsset,
                            width: 58,
                            height: 88,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                ],
                Positioned(
                  left: 12,
                  top: 10,
                  child: IconButton.filled(
                    tooltip: 'Back to Quest dashboard',
                    onPressed: widget.onBack,
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xFF438653),
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.arrow_back),
                  ),
                ),
                Positioned(
                  left: 76,
                  right: 16,
                  top: 12,
                  child: Card(
                    color: const Color(0xFFFFF8DC),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Markahan $quarter · ${paths.all.length} gameplay levels\n${paths.stopCount} path stops${show3d ? ' · Drag to rotate' : ''}',
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: forest,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Browse ${c.days.length} gameplay levels',
                            onPressed: () => Navigator.push<void>(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    LessonLibraryScreen(store: store),
                              ),
                            ),
                            icon: const Icon(
                              Icons.route_outlined,
                              color: forest,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 8,
                  left: 12,
                  right: 12,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Levels ${paths.number(days.first)}–${paths.number(days.last)}',
                              key: const ValueKey('path-level-range'),
                              style: const TextStyle(
                                color: forest,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          IconButton.filled(
                            tooltip: 'Previous levels',
                            onPressed: paths.page > 0 && !widget.opening
                                ? () => setState(() => _page = paths.page - 1)
                                : null,
                            icon: const Icon(Icons.chevron_left),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            tooltip: 'Next levels',
                            onPressed:
                                paths.page + 1 < paths.pageCount &&
                                    !widget.opening
                                ? () => setState(() => _page = paths.page + 1)
                                : null,
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Markahan $quarter',
                              style: const TextStyle(
                                color: forest,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (show3d)
                            IconButton.filled(
                              tooltip: 'Fit whole map',
                              onPressed: () => setState(() => _resetVersion++),
                              icon: const Icon(Icons.center_focus_strong),
                            ),
                          IconButton.filled(
                            tooltip: 'Previous quarter',
                            onPressed: quarterIndex > 0 && !widget.opening
                                ? () =>
                                      changeQuarter(quarters[quarterIndex - 1])
                                : null,
                            icon: const Icon(Icons.chevron_left),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            tooltip: 'Next quarter',
                            onPressed:
                                quarterIndex + 1 < quarters.length &&
                                    !widget.opening
                                ? () =>
                                      changeQuarter(quarters[quarterIndex + 1])
                                : null,
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
