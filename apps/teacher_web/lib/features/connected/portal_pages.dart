import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:flutter/material.dart';

import 'portal_comments.dart';
import 'portal_media.dart';
import 'portal_widgets.dart';

typedef Rows = List<Map<String, dynamic>>;

/// Every class this teacher owns, with its code and quick counts.
class ClassesPage extends StatelessWidget {
  const ClassesPage({
    super.key,
    required this.classes,
    required this.students,
    required this.lessons,
    required this.classwork,
    required this.selectedId,
    required this.onOpen,
    required this.onRequest,
    required this.busy,
  });
  final Rows classes, students, lessons, classwork;
  final String? selectedId;
  final ValueChanged<String> onOpen;
  final VoidCallback onRequest;
  final bool busy;

  int _count(Rows rows, String id) =>
      rows.where((r) => r['class_id'] == id).length;

  @override
  Widget build(BuildContext context) {
    if (classes.isEmpty) {
      return NotAvailableCard(
        icon: Icons.class_outlined,
        title: 'No classes yet',
        message:
            'Your administrator assigns classes. You can also send a request for a new section.',
        actionLabel: 'Request a class',
        onAction: busy ? null : onRequest,
      );
    }
    return ResponsiveGrid(
      maxColumns: 3,
      minItemWidth: 300,
      children: [
        for (final c in classes)
          _ClassCard(
            data: c,
            students: _count(students, '${c['id']}'),
            lessons: _count(lessons, '${c['id']}'),
            work: _count(classwork, '${c['id']}'),
            current: c['id'] == selectedId,
            onOpen: () => onOpen('${c['id']}'),
          ),
      ],
    );
  }
}

class _ClassCard extends StatelessWidget {
  const _ClassCard({
    required this.data,
    required this.students,
    required this.lessons,
    required this.work,
    required this.current,
    required this.onOpen,
  });
  final Map<String, dynamic> data;
  final int students, lessons, work;
  final bool current;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final active = data['status'] == 'active';
    final grade = data['grade_level'];
    final tone = switch (grade) {
      4 => Tone.green,
      5 => Tone.amber,
      _ => Tone.blue,
    };
    Widget stat(IconData icon, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: AppColors.inkSoft),
        const SizedBox(width: 6),
        Flexible(child: Text(text, style: AppText.meta)),
      ],
    );
    return Container(
      decoration: AppDecorations.card.copyWith(
        border: Border.all(
          color: current ? AppColors.primary : AppColors.border,
          width: current ? 1.5 : 1,
        ),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ToneIcon(Icons.school_outlined, tone: tone, size: 48),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      classNameOf(data),
                      style: AppText.itemTitle.copyWith(fontSize: 15),
                    ),
                    Text('${data['subject']}', style: AppText.meta),
                  ],
                ),
              ),
              Pill(
                statusLabel('${data['status']}'),
                tone: statusTone('${data['status']}'),
                dot: true,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              stat(
                Icons.groups_outlined,
                '$students ${students == 1 ? 'student' : 'students'}',
              ),
              stat(
                Icons.menu_book_outlined,
                '$lessons ${lessons == 1 ? 'lesson' : 'lessons'}',
              ),
              stat(
                Icons.assignment_outlined,
                '$work ${work == 1 ? 'assessment' : 'assessments'}',
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
            decoration: BoxDecoration(
              color: AppColors.chip,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Flexible(child: Text('Class code', style: AppText.meta)),
                const SizedBox(width: 10),
                Expanded(
                  child: SelectableText(
                    '${data['class_code']}',
                    maxLines: 1,
                    style: AppText.body.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  tooltip: 'Copy class code',
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  onPressed: () => copyWithNotice(
                    context,
                    '${data['class_code']}',
                    'Class code copied',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: current
                ? const Pill('Current class', tone: Tone.green)
                : FilledButton(
                    onPressed: active ? onOpen : null,
                    child: const Text('Open class'),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Announcements students see in the app, plus the class code and due work.
class StreamPage extends StatefulWidget {
  const StreamPage({
    super.key,
    required this.classData,
    required this.classwork,
    required this.revision,
    required this.onPost,
    required this.busy,
  });
  final Map<String, dynamic> classData;
  final Rows classwork;

  /// Changes whenever the workspace reloads, so posts refresh with it.
  final Object? revision;
  final VoidCallback onPost;
  final bool busy;

  @override
  State<StreamPage> createState() => _StreamPageState();
}

class _StreamPageState extends State<StreamPage> {
  Rows posts = const [];
  bool loading = true;
  String? error;
  int turn = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(StreamPage old) {
    super.didUpdateWidget(old);
    if (old.classData['id'] != widget.classData['id'] ||
        !identical(old.revision, widget.revision)) {
      load();
    }
  }

  Future<void> load() async {
    final mine = ++turn;
    setState(() {
      loading = posts.isEmpty;
      error = null;
    });
    try {
      final result = await EdulearnBackend.client
          .from('announcements')
          .select('id,title,body,created_at')
          .eq('class_id', '${widget.classData['id']}')
          .order('created_at', ascending: false)
          .limit(50);
      if (!mounted || mine != turn) return;
      setState(() {
        posts = [for (final r in result) Map<String, dynamic>.from(r)];
        loading = false;
      });
    } catch (_) {
      if (!mounted || mine != turn) return;
      setState(() {
        loading = false;
        error = 'Could not load announcements. Use Refresh to try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final due = [
      for (final w in widget.classwork)
        if (w['status'] == 'published')
          if (parseDate(w['due_at']) case final d? when d.isAfter(now)) (w, d),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    final feed = SectionCard(
      title: 'Announcements',
      icon: Icons.campaign_outlined,
      trailing: FilledButton.icon(
        onPressed: widget.busy ? null : widget.onPost,
        icon: const Icon(Icons.add_rounded, size: 18),
        label: const Text('New post'),
      ),
      child: loading
          ? const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          : error != null
          ? QuietNote(error!)
          : posts.isEmpty
          ? const QuietNote(
              'No announcements yet. Posts appear in the student app Classroom.',
            )
          : DividedList([
              for (final p in posts)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const ToneIcon(
                        Icons.campaign_outlined,
                        tone: Tone.green,
                        circle: true,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${p['title']}', style: AppText.itemTitle),
                            if (parseDate(p['created_at']) case final d?)
                              Text(
                                '${shortDate(d)} · ${timeOf(d)}',
                                style: AppText.meta,
                              ),
                            if ('${p['body'] ?? ''}'.trim().isNotEmpty) ...[
                              const SizedBox(height: 8),
                              SelectableText(
                                '${p['body']}',
                                style: AppText.body.copyWith(height: 1.5),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ]),
    );
    final side = [
      teacherCoverCard(widget.classData),
      SectionCard(
        title: 'Class code',
        icon: Icons.vpn_key_outlined,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: SelectableText(
                  '${widget.classData['class_code']}',
                  style: AppText.itemTitle.copyWith(fontSize: 15),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => copyWithNotice(
                  context,
                  '${widget.classData['class_code']}',
                  'Class code copied',
                ),
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: const Text('Copy code'),
              ),
            ],
          ),
        ),
      ),
      SectionCard(
        title: 'Due soon',
        icon: Icons.event_outlined,
        child: due.isEmpty
            ? const QuietNote(
                'Nothing due. Set a due date on a quiz or activity.',
              )
            : DividedList([
                for (final (w, d) in due.take(5))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        DateBadge(d),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${w['title']}',
                                style: AppText.itemTitle.copyWith(fontSize: 13),
                              ),
                              Text(
                                '${statusLabel('${w['type']}')} · ${timeOf(d)}',
                                style: AppText.meta,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ]),
      ),
    ];
    final comments = ClassCommentsCard(
      classId: '${widget.classData['id']}',
      revision: widget.revision,
    );
    return TwoColumn(left: [feed, comments], right: side, leftFlex: 3, rightFlex: 2);
  }
}

/// Due dates of quizzes and activities, grouped by when they fall.
class CalendarPage extends StatelessWidget {
  const CalendarPage({super.key, required this.classwork});
  final Rows classwork;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final weekEnd = today.add(Duration(days: 8 - today.weekday));
    final dated = [
      for (final w in classwork)
        if (parseDate(w['due_at']) case final d?) (w, d),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    final groups = <String, List<(Map<String, dynamic>, DateTime)>>{
      'This week': [],
      'Later': [],
      'Past due dates': [],
    };
    for (final e in dated) {
      final day = DateTime(e.$2.year, e.$2.month, e.$2.day);
      final key = day.isBefore(today)
          ? 'Past due dates'
          : day.isBefore(weekEnd)
          ? 'This week'
          : 'Later';
      groups[key]!.add(e);
    }
    groups['Past due dates'] = groups['Past due dates']!.reversed.toList();
    final undated = classwork.where((w) => w['due_at'] == null).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResponsiveGrid(
          children: [
            MiniStat(
              label: 'Due this week',
              value: '${groups['This week']!.length}',
              note: 'Quizzes and activities',
              accent: AppColors.primary,
            ),
            MiniStat(
              label: 'Coming later',
              value: '${groups['Later']!.length}',
              note: 'After this week',
              accent: AppColors.classPalette[2],
            ),
            MiniStat(
              label: 'Past due dates',
              value: '${groups['Past due dates']!.length}',
              note: 'Already closed or overdue',
              accent: AppColors.gold,
            ),
            MiniStat(
              label: 'No due date',
              value: '$undated',
              note: 'Open until you close them',
              accent: AppColors.muted,
            ),
          ],
        ),
        for (final entry in groups.entries) ...[
          const SizedBox(height: 20),
          SectionCard(
            title: entry.key,
            icon: Icons.calendar_month_outlined,
            child: entry.value.isEmpty
                ? QuietNote(
                    entry.key == 'Past due dates'
                        ? 'No earlier due dates.'
                        : 'Nothing scheduled.',
                  )
                : DividedList([
                    for (final (w, d) in entry.value)
                      ItemRow(
                        leading: DateBadge(d),
                        title: '${w['title']}',
                        subtitle:
                            '${statusLabel('${w['type']}')} · due ${timeOf(d)} · ${w['points']} points',
                        status: '${w['status']}',
                      ),
                  ]),
          ),
        ],
      ],
    );
  }
}

/// Students × published assessments, with averages and DepEd descriptors.
class GradebookPage extends StatefulWidget {
  const GradebookPage({
    super.key,
    required this.className,
    required this.students,
    required this.classwork,
    required this.submissions,
  });
  final String className;
  final Rows students, classwork, submissions;
  @override
  State<GradebookPage> createState() => _GradebookPageState();
}

class _GradebookPageState extends State<GradebookPage> {
  bool percent = false;

  @override
  Widget build(BuildContext context) {
    final work = widget.classwork.where((w) => w['status'] != 'draft').toList()
      ..sort(_byCreated);
    final byKey = {
      for (final s in widget.submissions)
        '${s['work_id']}|${s['student_id']}': s,
    };
    final rows = [
      for (final st in widget.students)
        () {
          final cells = [for (final w in work) byKey['${w['id']}|${st['id']}']];
          final ratios = [
            for (final c in cells)
              if (c != null) scoreRatio(c),
          ].whereType<double>().toList();
          final avg = ratios.isEmpty
              ? null
              : (ratios.reduce((a, b) => a + b) / ratios.length * 100).round();
          return (student: st, cells: cells, avg: avg);
        }(),
    ];
    final scored = rows.where((r) => r.avg != null).toList();
    final classAvg = scored.isEmpty
        ? null
        : (scored.map((r) => r.avg!).reduce((a, b) => a + b) / scored.length)
              .round();
    final top = scored.isEmpty
        ? null
        : scored.reduce((a, b) => a.avg! >= b.avg! ? a : b);
    final below = scored.where((r) => r.avg! < 75).length;
    final missing = rows.fold<int>(
      0,
      (n, r) => n + r.cells.where((c) => c == null).length,
    );

    String cellText(Map<String, dynamic>? s) {
      if (s == null) return '—';
      final ratio = scoreRatio(s);
      if (ratio == null) return 'Ungraded';
      return percent ? '${(ratio * 100).round()}%' : '${s['score']}';
    }

    final csv = csvOf([
      [
        'Student',
        'Number',
        for (final w in work) '${w['title']} (${w['points']})',
        'Average %',
        'Descriptor',
      ],
      for (final r in rows)
        [
          r.student['name'],
          r.student['student_number'],
          for (final c in r.cells) c == null ? '' : (c['score'] ?? ''),
          r.avg ?? '',
          r.avg == null ? '' : descriptorFor(r.avg!).$1,
        ],
    ]);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: false, label: Text('Points')),
                ButtonSegment(value: true, label: Text('Percent')),
              ],
              selected: {percent},
              onSelectionChanged: (v) => setState(() => percent = v.first),
            ),
            FilledButton.icon(
              onPressed: rows.isEmpty
                  ? null
                  : () => copyWithNotice(
                      context,
                      csv,
                      '${widget.className} grades copied as CSV',
                    ),
              icon: const Icon(Icons.download_rounded, size: 18),
              label: const Text('Copy CSV'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        ResponsiveGrid(
          children: [
            MiniStat(
              label: 'Class average',
              value: classAvg == null ? '—' : '$classAvg%',
              note: 'Across scored work',
            ),
            MiniStat(
              label: 'Top student',
              value: top == null ? '—' : '${top.avg}%',
              note: top == null ? 'No scores yet' : '${top.student['name']}',
            ),
            MiniStat(
              label: 'Below 75%',
              value: '$below',
              note: below == 1
                  ? 'student needs support'
                  : 'students need support',
            ),
            MiniStat(
              label: 'Missing work',
              value: '$missing',
              note: 'Not yet submitted',
            ),
          ],
        ),
        const SizedBox(height: 20),
        SectionCard(
          title: 'Scores',
          icon: Icons.grid_on_rounded,
          child: widget.students.isEmpty || work.isEmpty
              ? QuietNote(
                  widget.students.isEmpty
                      ? 'Students appear after your administrator adds them to this class.'
                      : 'Publish a quiz or activity to start the gradebook.',
                )
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    headingRowHeight: MediaQuery.textScalerOf(
                      context,
                    ).scale(56),
                    dataRowMinHeight: 52,
                    dataRowMaxHeight: 56,
                    horizontalMargin: 0,
                    columnSpacing: 24,
                    headingTextStyle: AppText.meta.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    dataTextStyle: AppText.body,
                    columns: [
                      const DataColumn(label: Text('Student')),
                      for (final w in work)
                        DataColumn(
                          numeric: true,
                          label: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 140,
                                ),
                                child: Text(
                                  '${w['title']}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.meta.copyWith(
                                    color: AppColors.ink,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text('${w['points']} pts', style: AppText.meta),
                            ],
                          ),
                        ),
                      const DataColumn(numeric: true, label: Text('Average')),
                      const DataColumn(label: Text('Descriptor')),
                    ],
                    rows: [
                      for (final r in rows)
                        DataRow(
                          cells: [
                            DataCell(
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  InitialsAvatar(
                                    initials: initialsOf(
                                      '${r.student['name']}',
                                    ),
                                    tone: Tone.green,
                                    size: 30,
                                  ),
                                  const SizedBox(width: 10),
                                  Text('${r.student['name']}'),
                                ],
                              ),
                            ),
                            for (final c in r.cells)
                              DataCell(
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: switch (c == null
                                        ? null
                                        : scoreRatio(c)) {
                                      null => AppColors.chip,
                                      final v when v < .75 => AppColors.redSoft,
                                      _ => Colors.transparent,
                                    },
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    cellText(c),
                                    style: TextStyle(
                                      color: c == null
                                          ? AppColors.muted
                                          : (scoreRatio(c) ?? 1) < .75
                                          ? AppColors.red
                                          : AppColors.ink,
                                    ),
                                  ),
                                ),
                              ),
                            DataCell(
                              Text(
                                r.avg == null ? '—' : '${r.avg}%',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            DataCell(
                              r.avg == null
                                  ? Text('No scores yet', style: AppText.meta)
                                  : Pill(
                                      descriptorFor(r.avg!).$1,
                                      tone: descriptorFor(r.avg!).$2,
                                    ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
        ),
        const SizedBox(height: 12),
        Text(
          'Scores below 75% are highlighted. Descriptors: Outstanding 90–100, Very satisfactory 85–89, Satisfactory 80–84, Fairly satisfactory 75–79, Did not meet expectations below 75. Edit scores from Submissions with Review / return.',
          style: AppText.meta,
        ),
      ],
    );
  }

  static int _byCreated(Map<String, dynamic> a, Map<String, dynamic> b) =>
      '${a['created_at']}'.compareTo('${b['created_at']}');
}

/// Class-level learning signals from game progress and scored work.
class AnalyticsPage extends StatelessWidget {
  const AnalyticsPage({
    super.key,
    required this.students,
    required this.classwork,
    required this.submissions,
    required this.onNavigate,
  });
  final Rows students, classwork, submissions;
  final ValueChanged<int> onNavigate;

  @override
  Widget build(BuildContext context) {
    final summaries = [for (final s in students) s['summary'] as Map?];
    final started = summaries.where((s) => s?.isNotEmpty == true).toList();
    final game = started.map(gameRatio).whereType<double>().toList();
    final avgGame = game.isEmpty
        ? null
        : game.reduce((a, b) => a + b) / game.length;
    final ratios = submissions.map(scoreRatio).whereType<double>().toList();
    final avgScore = ratios.isEmpty
        ? null
        : ratios.reduce((a, b) => a + b) / ratios.length;
    final xp = summaries.fold<num>(0, (n, s) => n + numberIn(s, 'xp'));
    final pending = submissions.where((s) => s['status'] == 'pending').length;

    // Quarter completion averaged over students who have started.
    final quarters = <int, List<double>>{};
    for (final s in started) {
      for (final q in (s!['quarterProgress'] as List? ?? const [])) {
        if (q is Map && q['totalDays'] is num && q['totalDays'] > 0) {
          quarters
              .putIfAbsent((q['quarter'] as num).toInt(), () => [])
              .add((q['completedDays'] as num) / (q['totalDays'] as num));
        }
      }
    }
    final published = classwork.where((w) => w['status'] != 'draft').toList();
    final turnedIn = [
      for (final w in published)
        (
          w,
          students.isEmpty
              ? 0.0
              : submissions.where((s) => s['work_id'] == w['id']).length /
                    students.length,
        ),
    ]..sort((a, b) => a.$2.compareTo(b.$2));

    final perStudent = <String, List<double>>{};
    for (final s in submissions) {
      final r = scoreRatio(s);
      if (r != null) {
        perStudent.putIfAbsent('${s['student_id']}', () => []).add(r);
      }
    }
    final bands = {
      for (final d in const [
        'Outstanding',
        'Very satisfactory',
        'Satisfactory',
        'Fairly satisfactory',
        'Did not meet expectations',
      ])
        d: 0,
    };
    for (final list in perStudent.values) {
      final avg = (list.reduce((a, b) => a + b) / list.length * 100).round();
      bands[descriptorFor(avg).$1] = bands[descriptorFor(avg).$1]! + 1;
    }
    final bandColors = {
      for (final d in bands.keys) d: descriptorFor(_lowestOf(d)).$2.fg,
    };
    final notStarted = students.length - started.length;

    Widget suggestion(
      String text,
      Color bg,
      Color fg,
      String action,
      int page,
    ) => Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      // On phones, and when text is enlarged, the button goes under the text.
      child: LayoutBuilder(
        builder: (context, box) {
          final message = Text(text, style: AppText.body.copyWith(height: 1.5));
          final button = OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: fg,
              side: BorderSide.none,
              minimumSize: const Size(0, 36),
            ),
            onPressed: () => onNavigate(page),
            child: Text(action),
          );
          if (box.maxWidth < MediaQuery.textScalerOf(context).scale(420)) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [message, const SizedBox(height: 8), button],
            );
          }
          return Row(
            children: [
              Expanded(child: message),
              const SizedBox(width: 12),
              button,
            ],
          );
        },
      ),
    );

    final next = [
      if (notStarted > 0)
        suggestion(
          '$notStarted ${notStarted == 1 ? 'student has' : 'students have'} not started the game yet.',
          AppColors.redSoft,
          AppColors.red,
          'Send reminder',
          11,
        ),
      if (pending > 0)
        suggestion(
          '$pending ${pending == 1 ? 'submission is' : 'submissions are'} waiting for review.',
          AppColors.amberSoft,
          AppColors.amber,
          'Review now',
          5,
        ),
      if (turnedIn.isNotEmpty && turnedIn.first.$2 < 1)
        suggestion(
          '“${turnedIn.first.$1['title']}” has the lowest turn-in rate at ${(turnedIn.first.$2 * 100).round()}%.',
          AppColors.primarySoft,
          AppColors.primaryDeep,
          'Open classwork',
          3,
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResponsiveGrid(
          children: [
            StatCardLite(
              label: 'Game progress',
              value: avgGame == null ? '—' : percent(avgGame),
              note: 'Average days completed',
            ),
            StatCardLite(
              label: 'Average score',
              value: avgScore == null ? '—' : percent(avgScore),
              note: 'Across scored work',
            ),
            StatCardLite(
              label: 'XP earned',
              value: '$xp',
              note: 'By the whole class',
            ),
            StatCardLite(
              label: 'Active learners',
              value: students.isEmpty
                  ? '—'
                  : '${(started.length / students.length * 100).round()}%',
              note: '${started.length} of ${students.length} started the game',
            ),
          ],
        ),
        const SizedBox(height: 20),
        TwoColumn(
          leftFlex: 1,
          rightFlex: 1,
          left: [
            SectionCard(
              title: 'Progress by quarter',
              icon: Icons.map_outlined,
              child: quarters.isEmpty
                  ? const QuietNote('Appears once students play the game.')
                  : Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        children: [
                          for (final q in (quarters.keys.toList()..sort()))
                            LabeledBar(
                              label: 'Quarter $q',
                              ratio:
                                  quarters[q]!.reduce((a, b) => a + b) /
                                  quarters[q]!.length,
                            ),
                        ],
                      ),
                    ),
            ),
            SectionCard(
              title: 'Score spread',
              icon: Icons.bar_chart_rounded,
              child: perStudent.isEmpty
                  ? const QuietNote('Appears once work has been scored.')
                  : Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        children: [
                          for (final e in bands.entries)
                            LabeledBar(
                              label: e.key,
                              color: bandColors[e.key],
                              ratio: e.value / perStudent.length,
                              trailing:
                                  '${e.value} ${e.value == 1 ? 'student' : 'students'}',
                            ),
                        ],
                      ),
                    ),
            ),
          ],
          right: [
            SectionCard(
              title: 'Work turned in',
              icon: Icons.assignment_turned_in_outlined,
              child: turnedIn.isEmpty
                  ? const QuietNote('Publish a quiz or activity to see this.')
                  : Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        children: [
                          for (final (w, r) in turnedIn.take(8))
                            LabeledBar(label: '${w['title']}', ratio: r),
                        ],
                      ),
                    ),
            ),
            SectionCard(
              title: 'What to do next',
              icon: Icons.lightbulb_outline_rounded,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: next.isEmpty
                    ? const QuietNote('Everything is on track for this class.')
                    : Column(children: next),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Lowest percent that earns a descriptor, for looking up its color.
int _lowestOf(String descriptor) => switch (descriptor) {
  'Outstanding' => 90,
  'Very satisfactory' => 85,
  'Satisfactory' => 80,
  'Fairly satisfactory' => 75,
  _ => 0,
};

/// Large-number tile without an icon, used by Analytics and Rewards.
class StatCardLite extends StatelessWidget {
  const StatCardLite({
    super.key,
    required this.label,
    required this.value,
    required this.note,
  });
  final String label, value, note;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
    decoration: AppDecorations.card,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppText.label.copyWith(color: AppColors.ink)),
        const SizedBox(height: 4),
        Text(value, style: AppText.statValue),
        Text(
          note,
          style: AppText.meta,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    ),
  );
}

/// What students have earned in the game: XP, coins and collectibles.
class RewardsPage extends StatelessWidget {
  const RewardsPage({super.key, required this.students});
  final Rows students;

  @override
  Widget build(BuildContext context) {
    num total(String key) => students.fold<num>(
      0,
      (n, s) => n + numberIn(s['summary'] as Map?, key),
    );
    final ranked = [...students]
      ..sort(
        (a, b) => numberIn(
          b['summary'] as Map?,
          'xp',
        ).compareTo(numberIn(a['summary'] as Map?, 'xp')),
      );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResponsiveGrid(
          children: [
            StatCardLite(
              label: 'XP earned',
              value: '${total('xp')}',
              note: 'Whole class',
            ),
            StatCardLite(
              label: 'Coins earned',
              value: '${total('coins')}',
              note: 'Whole class',
            ),
            StatCardLite(
              label: 'Collectibles',
              value: '${total('collectibles')}',
              note: 'Found in the quarter worlds',
            ),
            StatCardLite(
              label: 'Discoveries',
              value: '${total('discoveries')}',
              note: 'Rewards claimed in the game',
            ),
          ],
        ),
        const SizedBox(height: 20),
        SectionCard(
          title: 'Leaderboard',
          icon: Icons.emoji_events_outlined,
          child: ranked.isEmpty
              ? const QuietNote(
                  'Students appear after your administrator adds them to this class.',
                )
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    headingRowHeight: 44,
                    dataRowMinHeight: 52,
                    dataRowMaxHeight: 56,
                    horizontalMargin: 0,
                    columnSpacing: 32,
                    headingTextStyle: AppText.meta.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    dataTextStyle: AppText.body,
                    columns: const [
                      DataColumn(label: Text('Rank')),
                      DataColumn(label: Text('Student')),
                      DataColumn(label: Text('Character')),
                      DataColumn(numeric: true, label: Text('XP')),
                      DataColumn(numeric: true, label: Text('Coins')),
                      DataColumn(numeric: true, label: Text('Collectibles')),
                      DataColumn(label: Text('Game progress')),
                    ],
                    rows: [
                      for (var i = 0; i < ranked.length; i++)
                        DataRow(
                          cells: [
                            DataCell(
                              i < 3 &&
                                      numberIn(
                                            ranked[i]['summary'] as Map?,
                                            'xp',
                                          ) >
                                          0
                                  ? Icon(
                                      Icons.emoji_events_rounded,
                                      color: [
                                        AppColors.gold,
                                        AppColors.muted,
                                        AppColors.amber,
                                      ][i],
                                      size: 22,
                                    )
                                  : Text('${i + 1}'),
                            ),
                            DataCell(
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  InitialsAvatar(
                                    initials: initialsOf(
                                      '${ranked[i]['name']}',
                                    ),
                                    tone: toneForName('${ranked[i]['name']}'),
                                    size: 32,
                                  ),
                                  const SizedBox(width: 10),
                                  Text('${ranked[i]['name']}'),
                                ],
                              ),
                            ),
                            DataCell(
                              Text(
                                statusLabel(
                                  '${(ranked[i]['summary'] as Map?)?['characterId'] ?? '—'}',
                                ),
                              ),
                            ),
                            DataCell(
                              Text(
                                '${numberIn(ranked[i]['summary'] as Map?, 'xp')}',
                              ),
                            ),
                            DataCell(
                              Text(
                                '${numberIn(ranked[i]['summary'] as Map?, 'coins')}',
                              ),
                            ),
                            DataCell(
                              Text(
                                '${numberIn(ranked[i]['summary'] as Map?, 'collectibles')}',
                              ),
                            ),
                            DataCell(
                              GameProgress(ranked[i]['summary'] as Map?),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
        ),
        const SizedBox(height: 12),
        Text(
          'Rewards are earned in the student app. Managing badges and the in-app shop from the portal is not part of the connected classroom yet.',
          style: AppText.meta,
        ),
      ],
    );
  }
}

/// Printable class progress summary built from the current workspace.
class ReportsPage extends StatelessWidget {
  const ReportsPage({
    super.key,
    required this.className,
    required this.students,
    required this.lessons,
    required this.classwork,
    required this.submissions,
  });
  final String className;
  final Rows students, lessons, classwork, submissions;

  @override
  Widget build(BuildContext context) {
    final published = classwork.where((w) => w['status'] != 'draft').toList();
    final rows = [
      for (final s in students)
        () {
          final mine = submissions.where((x) => x['student_id'] == s['id']);
          final ratios = mine.map(scoreRatio).whereType<double>().toList();
          final avg = ratios.isEmpty
              ? null
              : (ratios.reduce((a, b) => a + b) / ratios.length * 100).round();
          final missing = published
              .where((w) => !mine.any((x) => x['work_id'] == w['id']))
              .length;
          return (student: s, avg: avg, missing: missing);
        }(),
    ];
    final avgs = rows.map((r) => r.avg).whereType<int>().toList();
    final game = students
        .map((s) => gameRatio(s['summary'] as Map?))
        .whereType<double>()
        .toList();
    final csv = csvOf([
      [
        'Student',
        'Number',
        'Days completed',
        'Total days',
        'XP',
        'Lessons read',
        'Average score %',
        'Missing work',
      ],
      for (final r in rows)
        [
          r.student['name'],
          r.student['student_number'],
          (r.student['summary'] as Map?)?['completedDays'] ?? 0,
          (r.student['summary'] as Map?)?['totalDays'] ?? '',
          numberIn(r.student['summary'] as Map?, 'xp'),
          r.student['lessonReads'] ?? 0,
          r.avg ?? '',
          r.missing,
        ],
    ]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          title: 'Class progress report · $className',
          icon: Icons.summarize_outlined,
          trailing: FilledButton.icon(
            onPressed: rows.isEmpty
                ? null
                : () => copyWithNotice(
                    context,
                    csv,
                    'Report for $className copied as CSV',
                  ),
            icon: const Icon(Icons.download_rounded, size: 18),
            label: const Text('Copy CSV'),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: ResponsiveGrid(
              minItemWidth: 180,
              children: [
                MiniStat(
                  label: 'Students',
                  value: '${students.length}',
                  note: 'On the roster',
                ),
                MiniStat(
                  label: 'Game progress',
                  value: game.isEmpty
                      ? '—'
                      : percent(game.reduce((a, b) => a + b) / game.length),
                  note: 'Average days completed',
                ),
                MiniStat(
                  label: 'Average score',
                  value: avgs.isEmpty
                      ? '—'
                      : '${(avgs.reduce((a, b) => a + b) / avgs.length).round()}%',
                  note: 'Across scored work',
                ),
                MiniStat(
                  label: 'Published',
                  value:
                      '${lessons.where((l) => l['status'] == 'published').length} · ${published.length}',
                  note: 'Lessons · assessments',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        SectionCard(
          title: 'Per student',
          icon: Icons.people_outline,
          child: rows.isEmpty
              ? const QuietNote(
                  'Students appear after your administrator adds them to this class.',
                )
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    headingRowHeight: 44,
                    dataRowMinHeight: 52,
                    dataRowMaxHeight: 56,
                    horizontalMargin: 0,
                    columnSpacing: 32,
                    headingTextStyle: AppText.meta.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    dataTextStyle: AppText.body,
                    columns: const [
                      DataColumn(label: Text('Student')),
                      DataColumn(label: Text('Game progress')),
                      DataColumn(numeric: true, label: Text('XP')),
                      DataColumn(numeric: true, label: Text('Lessons read')),
                      DataColumn(numeric: true, label: Text('Average')),
                      DataColumn(numeric: true, label: Text('Missing')),
                      DataColumn(label: Text('Descriptor')),
                    ],
                    rows: [
                      for (final r in rows)
                        DataRow(
                          cells: [
                            DataCell(Text('${r.student['name']}')),
                            DataCell(
                              GameProgress(r.student['summary'] as Map?),
                            ),
                            DataCell(
                              Text(
                                '${numberIn(r.student['summary'] as Map?, 'xp')}',
                              ),
                            ),
                            DataCell(Text('${r.student['lessonReads'] ?? 0}')),
                            DataCell(Text(r.avg == null ? '—' : '${r.avg}%')),
                            DataCell(
                              Text(
                                '${r.missing}',
                                style: TextStyle(
                                  color: r.missing > 0
                                      ? AppColors.red
                                      : AppColors.ink,
                                  fontWeight: r.missing > 0
                                      ? FontWeight.w600
                                      : null,
                                ),
                              ),
                            ),
                            DataCell(
                              r.avg == null
                                  ? Text('No scores yet', style: AppText.meta)
                                  : Pill(
                                      descriptorFor(r.avg!).$1,
                                      tone: descriptorFor(r.avg!).$2,
                                    ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
        ),
        const SizedBox(height: 12),
        Text(
          'Paste the CSV into a spreadsheet to print or share it. School-wide reports for administrators are not part of the connected classroom yet.',
          style: AppText.meta,
        ),
      ],
    );
  }
}

/// Account details, password change and sign out.
class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.displayName,
    required this.email,
    required this.onChangePassword,
    required this.onSignOut,
    required this.busy,
    this.onProfileChanged,
  });
  final String displayName;
  final String? email;

  /// Refreshes the portal (sidebar avatar) right after the profile is saved.
  final VoidCallback? onProfileChanged;
  final Future<bool> Function(String password) onChangePassword;
  final VoidCallback onSignOut;
  final bool busy;
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final password = TextEditingController(), confirm = TextEditingController();
  String? problem;

  @override
  void dispose() {
    password.dispose();
    confirm.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (password.text.length < 8) {
      setState(() => problem = 'Use at least 8 characters.');
      return;
    }
    if (password.text != confirm.text) {
      setState(() => problem = 'The two passwords do not match.');
      return;
    }
    setState(() => problem = null);
    if (await widget.onChangePassword(password.text) && mounted) {
      password.clear();
      confirm.clear();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Password updated')));
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget field(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          SizedBox(width: 140, child: Text(label, style: AppText.meta)),
          Expanded(
            child: Text(
              value,
              style: AppText.body.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    return TwoColumn(
      leftFlex: 1,
      rightFlex: 1,
      left: [
        teacherProfileCard(widget.displayName, onChanged: widget.onProfileChanged),
        SectionCard(
          title: 'Account',
          icon: Icons.person_outline,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 6),
              field('Name', widget.displayName),
              field('Email', widget.email ?? '—'),
              field('Role', 'Teacher'),
              const SizedBox(height: 8),
              Text(
                'Ask your administrator to change your name or email.',
                style: AppText.meta,
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: widget.onSignOut,
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  label: const Text('Sign out'),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ],
      right: [
        SectionCard(
          title: 'Change password',
          icon: Icons.lock_outline_rounded,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: password,
                    obscureText: true,
                    autofillHints: const [AutofillHints.newPassword],
                    decoration: const InputDecoration(
                      labelText: 'New password',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: confirm,
                    obscureText: true,
                    autofillHints: const [AutofillHints.newPassword],
                    onSubmitted: (_) => save(),
                    decoration: const InputDecoration(
                      labelText: 'Confirm new password',
                    ),
                  ),
                  if (problem != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      problem!,
                      style: const TextStyle(color: AppColors.red),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      onPressed: widget.busy ? null : save,
                      child: const Text('Save password'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
