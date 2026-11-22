import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:flutter/material.dart';

import 'portal_widgets.dart';

const _days = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

String isoDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Today's date in Asia/Manila (UTC+8, no daylight saving), whatever the device's time zone.
/// Quests are played every day, so attendance covers every calendar day, weekends included.
DateTime manilaToday([DateTime? now]) =>
    _dateOnly((now ?? DateTime.now()).toUtc().add(const Duration(hours: 8)));

const _statuses = [
  ('present', 'Present', Tone.green),
  ('late', 'Late', Tone.amber),
  ('absent', 'Absent', Tone.red),
  ('excused', 'Excused', Tone.blue),
];

/// The line under a student's name on the attendance sheet.
String attendanceNote(Map<String, dynamic> s) {
  final pending = s['status'] != null && s['confirmed'] != true;
  if (pending) {
    final quest = s['questDayId'] == null ? '' : ' · completed quest ${s['questDayId']}';
    return '${statusLabel('${s['status']}')} — pending confirmation$quest';
  }
  if (s['status'] != null) return 'Confirmed';
  if (s['activeThatDay'] == true) return 'Used the app, quest not completed';
  return '${s['studentNumber'] ?? ''}';
}

Tone _toneOf(String? status) => _statuses
    .firstWhere((s) => s.$1 == status, orElse: () => ('', '', Tone.neutral))
    .$3;

/// Daily attendance, pre-filled from students' app activity.
class AttendancePage extends StatefulWidget {
  const AttendancePage({
    super.key,
    required this.className,
    required this.loadSheet,
    required this.saveSheet,
    required this.errorText,
    this.initialDay,
    this.confirmAll,
    this.revision,
  });
  final String className;
  final Future<Map<String, dynamic>> Function(String day) loadSheet;

  /// Finalises every pending (quest) mark for the day; returns how many.
  final Future<int> Function(String day)? confirmAll;

  /// Changes whenever the live workspace refreshes; the sheet reloads so quest
  /// marks appear without a reload (unless the teacher has unsaved edits).
  final Object? revision;
  final Future<void> Function(String day, List<Map<String, dynamic>> records)
  saveSheet;
  final String Function(Object error) errorText;
  final DateTime? initialDay;

  @override
  State<AttendancePage> createState() => _AttendancePageState();
}

class _AttendancePageState extends State<AttendancePage> {
  late DateTime day = _dateOnly(widget.initialDay ?? manilaToday());
  bool _matchedServerToday = false;
  DateTime? today;
  Map<String, dynamic>? sheet;
  final marks = <String, String?>{};
  final remarks = <String, TextEditingController>{};
  bool loading = true, saving = false, dirty = false;
  String? error;
  int turn = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(AttendancePage old) {
    super.didUpdateWidget(old);
    if (!identical(old.revision, widget.revision) && !dirty && !saving) load(quiet: true);
  }

  int get pendingCount => students.where((s) => s['status'] != null && s['confirmed'] != true).length;

  Future<void> confirmPending() async {
    final confirm = widget.confirmAll;
    if (confirm == null) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final n = await confirm(isoDay(day));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Confirmed $n pending mark${n == 1 ? '' : 's'}')));
      await load(quiet: true);
    } catch (e) {
      if (mounted) setState(() => error = widget.errorText(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  void dispose() {
    for (final c in remarks.values) {
      c.dispose();
    }
    super.dispose();
  }

  List<Map<String, dynamic>> get students => [
    for (final s in (sheet?['students'] as List? ?? const []))
      Map<String, dynamic>.from(s as Map),
  ];

  Future<void> load({bool quiet = false}) async {
    final mine = ++turn;
    setState(() {
      loading = !quiet;
      error = null;
    });
    try {
      final next = await widget.loadSheet(isoDay(day));
      if (!mounted || mine != turn) return;
      // Open on the server's "today" (Asia/Manila) even if this device's clock is elsewhere.
      final serverToday = DateTime.tryParse('${next['today']}');
      if (widget.initialDay == null && !_matchedServerToday && serverToday != null) {
        _matchedServerToday = true;
        if (isoDay(serverToday) != isoDay(day)) {
          day = serverToday;
          return load(quiet: quiet);
        }
      }
      for (final c in remarks.values) {
        c.dispose();
      }
      remarks.clear();
      marks.clear();
      for (final s in (next['students'] as List? ?? const [])) {
        final id = '${s['id']}';
        // Confirmed marks and pending quest marks ("Present — pending") show as
        // they are. Everyone else stays unmarked for the teacher to decide.
        marks[id] = s['status'] as String?;
        remarks[id] = TextEditingController(text: '${s['remark'] ?? ''}');
      }
      setState(() {
        sheet = next;
        today = DateTime.tryParse('${next['today']}');
        loading = false;
        dirty = false;
      });
    } catch (e) {
      if (!mounted || mine != turn) return;
      setState(() {
        loading = false;
        error = widget.errorText(e);
      });
    }
  }

  void go(int step) {
    final next = _dateOnly(day).add(Duration(days: step));
    if (step > 0 && today != null && next.isAfter(today!)) return;
    setState(() => day = next);
    load();
  }

  Future<void> save() async {
    final records = [
      for (final s in students)
        if (marks['${s['id']}'] case final status?)
          {
            'studentId': '${s['id']}',
            'status': status,
            'remark': remarks['${s['id']}']?.text.trim() ?? '',
          },
    ];
    if (records.isEmpty) {
      setState(() => error = 'Mark at least one student before saving.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.saveSheet(isoDay(day), records);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Attendance saved for ${widget.className}')),
      );
      await load();
    } catch (e) {
      if (mounted) setState(() => error = widget.errorText(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = students;
    final counts = {for (final s in _statuses) s.$1: 0};
    for (final s in list) {
      final m = marks['${s['id']}'];
      if (m != null) counts[m] = counts[m]! + 1;
    }
    final marked = counts.values.fold(0, (a, b) => a + b);
    final rate = marked == 0
        ? null
        : ((counts['present']! + counts['late']!) / marked * 100).round();
    final savedAt = parseDate(sheet?['savedAt']);
    final atToday = today != null && !day.isBefore(today!);
    final pending = pendingCount;
    final status = dirty
        ? 'Unsaved changes'
        : pending > 0
        ? '$pending pending confirmation'
        : savedAt != null
        ? 'Saved ${shortDate(savedAt)} at ${timeOf(savedAt)}'
        : 'Not saved yet';

    final toolbar = Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        IconButton.outlined(
          tooltip: 'Previous day',
          onPressed: loading ? null : () => go(-1),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        SizedBox(
          width: 220,
          child: Text(
            '${_days[day.weekday - 1]}, ${monthShort(day)} ${day.day}',
            textAlign: TextAlign.center,
            style: AppText.itemTitle.copyWith(fontSize: 15),
          ),
        ),
        IconButton.outlined(
          tooltip: 'Next day',
          onPressed: loading || atToday ? null : () => go(1),
          icon: const Icon(Icons.chevron_right_rounded),
        ),
        const SizedBox(width: 8),
        Text(
          status,
          style: AppText.meta.copyWith(
            color: dirty ? AppColors.red : AppColors.muted,
            fontWeight: FontWeight.w500,
          ),
        ),
        OutlinedButton(
          onPressed: loading || list.isEmpty
              ? null
              : () => setState(() {
                  for (final s in list) {
                    marks['${s['id']}'] = 'present';
                  }
                  dirty = true;
                }),
          child: const Text('Mark all present'),
        ),
        if (widget.confirmAll != null && pending > 0)
          OutlinedButton.icon(
            onPressed: loading || saving || dirty ? null : confirmPending,
            icon: const Icon(Icons.done_all_rounded, size: 18),
            label: Text('Confirm all pending ($pending)'),
          ),
        FilledButton(
          onPressed: loading || saving || list.isEmpty ? null : save,
          child: Text(saving ? 'Saving…' : 'Save attendance'),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        toolbar,
        if (error != null) ...[
          const SizedBox(height: 12),
          Text(error!, style: const TextStyle(color: AppColors.red)),
        ],
        const SizedBox(height: 16),
        ResponsiveGrid(
          minItemWidth: 160,
          maxColumns: 5,
          children: [
            MiniStat(
              label: 'Present',
              value: '${counts['present']}',
              note: 'On time',
              accent: AppColors.primary,
            ),
            MiniStat(
              label: 'Late',
              value: '${counts['late']}',
              note: 'Arrived late',
              accent: AppColors.gold,
            ),
            MiniStat(
              label: 'Absent',
              value: '${counts['absent']}',
              note: 'Not in class',
              accent: AppColors.classPalette[4],
            ),
            MiniStat(
              label: 'Excused',
              value: '${counts['excused']}',
              note: 'With reason',
              accent: AppColors.classPalette[2],
            ),
            MiniStat(
              label: 'Attendance rate',
              value: rate == null ? '—' : '$rate%',
              note: '$marked of ${list.length} marked',
              accent: AppColors.sidebar,
            ),
          ],
        ),
        const SizedBox(height: 20),
        SectionCard(
          title: 'Class list',
          icon: Icons.fact_check_outlined,
          child: loading
              ? const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              : list.isEmpty
              ? const QuietNote(
                  'Students appear after your administrator adds them to this class.',
                )
              : DividedList([
                  for (final s in list)
                    _AttendanceRow(
                      student: s,
                      mark: marks['${s['id']}'],
                      remark: remarks['${s['id']}']!,
                      today: day,
                      onMark: (m) => setState(() {
                        marks['${s['id']}'] = m;
                        dirty = true;
                      }),
                      onRemark: () => setState(() => dirty = true),
                    ),
                ]),
        ),
        const SizedBox(height: 12),
        Text(
          "Students who complete that day's quest are marked Present — pending. Nothing is final until you confirm it: confirm all, or change a mark and save. Students who did not play stay unmarked for you to decide. Only you and your administrator can see attendance.",
          style: AppText.meta,
        ),
      ],
    );
  }
}

class _AttendanceRow extends StatelessWidget {
  const _AttendanceRow({
    required this.student,
    required this.mark,
    required this.remark,
    required this.today,
    required this.onMark,
    required this.onRemark,
  });
  final Map<String, dynamic> student;
  final String? mark;
  final TextEditingController remark;
  final DateTime today;
  final ValueChanged<String> onMark;
  final VoidCallback onRemark;

  @override
  Widget build(BuildContext context) {
    final name = '${student['name']}';
    final who = Row(
      children: [
        InitialsAvatar(initials: initialsOf(name), tone: Tone.green, size: 34),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.body.copyWith(fontWeight: FontWeight.w600),
              ),
              Text(
                attendanceNote(student),
                style: AppText.meta.copyWith(
                  color: student['status'] != null && student['confirmed'] != true ? AppColors.gold : null,
                  fontWeight: student['status'] != null && student['confirmed'] != true ? FontWeight.w600 : null,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    final choices = Semantics(
      label: 'Attendance for $name',
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final (value, label, tone) in _statuses)
            ChoiceChip(
              label: Text(label),
              selected: mark == value,
              showCheckmark: false,
              selectedColor: tone.fg,
              backgroundColor: Colors.white,
              side: BorderSide(
                color: mark == value ? tone.fg : AppColors.buttonBorder,
              ),
              labelStyle: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: mark == value ? Colors.white : AppColors.ink,
              ),
              onSelected: (_) => onMark(value),
            ),
        ],
      ),
    );
    // Named per student: every row's field otherwise reads only "Add a remark".
    final note = Semantics(
      label: 'Remark for $name',
      child: TextField(
        controller: remark,
        maxLength: 200,
        onChanged: (_) => onRemark(),
        style: AppText.body,
        decoration: InputDecoration(
          hintText: 'Add a remark',
          counterText: '',
          isDense: true,
          constraints: const BoxConstraints(maxHeight: 40),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
        ),
      ),
    );
    final week = Wrap(
      spacing: 4,
      children: [
        for (final w in (student['week'] as List? ?? const []))
          () {
            final d = DateTime.tryParse('${w['day']}');
            final s = d != null && isoDay(d) == isoDay(today)
                ? mark
                : w['status'] as String?;
            final tone = _toneOf(s);
            return Tooltip(
              message:
                  '${d == null ? '' : _days[d.weekday - 1]}: ${s == null ? 'Not marked' : statusLabel(s)}',
              child: Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: s == null ? AppColors.chip : tone.bg,
                  borderRadius: BorderRadius.circular(6),
                  border: d != null && isoDay(d) == isoDay(today)
                      ? Border.all(color: AppColors.ink, width: 1.5)
                      : null,
                ),
                child: Text(
                  s == null ? '–' : s[0].toUpperCase(),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: s == null ? AppColors.muted : tone.fg,
                  ),
                ),
              ),
            );
          }(),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: LayoutBuilder(
        builder: (context, box) => box.maxWidth < 900
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  who,
                  const SizedBox(height: 8),
                  choices,
                  const SizedBox(height: 8),
                  note,
                  const SizedBox(height: 8),
                  week,
                ],
              )
            : Row(
                children: [
                  SizedBox(width: 220, child: who),
                  const SizedBox(width: 12),
                  SizedBox(width: 330, child: choices),
                  const SizedBox(width: 12),
                  Expanded(child: note),
                  const SizedBox(width: 16),
                  week,
                ],
              ),
      ),
    );
  }
}

/// One-way reminders students see pinned in their app Classroom.
class RemindersPage extends StatefulWidget {
  const RemindersPage({
    super.key,
    required this.students,
    required this.classwork,
    required this.submissions,
    required this.loadHistory,
    required this.send,
    required this.errorText,
    this.revision,
  });
  final List<Map<String, dynamic>> students, classwork, submissions;
  final Future<List<Map<String, dynamic>>> Function() loadHistory;
  final Future<int> Function(
    List<String> studentIds,
    String message,
    String? workId,
  )
  send;
  final String Function(Object error) errorText;

  /// Changes whenever the workspace reloads, so history refreshes with it.
  final Object? revision;

  @override
  State<RemindersPage> createState() => _RemindersPageState();
}

class _RemindersPageState extends State<RemindersPage> {
  final chosen = <String>{};
  final message = TextEditingController();
  String? workId;
  List<Map<String, dynamic>> history = const [];
  bool loading = true, sending = false;
  String? error;
  int turn = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(RemindersPage old) {
    super.didUpdateWidget(old);
    if (!identical(old.revision, widget.revision)) load();
  }

  @override
  void dispose() {
    message.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final mine = ++turn;
    try {
      final rows = await widget.loadHistory();
      if (!mounted || mine != turn) return;
      setState(() {
        history = rows;
        loading = false;
      });
    } catch (e) {
      if (!mounted || mine != turn) return;
      setState(() {
        loading = false;
        error = widget.errorText(e);
      });
    }
  }

  List<Map<String, dynamic>> get published =>
      widget.classwork.where((w) => w['status'] == 'published').toList();

  /// Students who have not turned in [work], or any published work.
  Set<String> missingFor(String? work) {
    final items = work == null
        ? published
        : published.where((w) => w['id'] == work).toList();
    return {
      for (final s in widget.students)
        if (items.any(
          (w) => !widget.submissions.any(
            (x) => x['work_id'] == w['id'] && x['student_id'] == s['id'],
          ),
        ))
          '${s['id']}',
    };
  }

  Set<String> get notStarted => {
    for (final s in widget.students)
      if ((s['summary'] as Map?)?.isNotEmpty != true) '${s['id']}',
  };

  Future<void> submit() async {
    final text = message.text.trim();
    if (chosen.isEmpty || text.isEmpty) {
      setState(
        () => error = chosen.isEmpty
            ? 'Choose at least one student.'
            : 'Write a short reminder first.',
      );
      return;
    }
    setState(() {
      sending = true;
      error = null;
    });
    try {
      final sent = await widget.send(chosen.toList(), text, workId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Reminder sent to $sent ${sent == 1 ? 'student' : 'students'}',
          ),
        ),
      );
      setState(() {
        chosen.clear();
        message.clear();
        workId = null;
      });
      await load();
    } catch (e) {
      if (mounted) setState(() => error = widget.errorText(e));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final names = {
      for (final s in widget.students) '${s['id']}': '${s['name']}',
    };
    final titles = {
      for (final w in widget.classwork) '${w['id']}': '${w['title']}',
    };
    final work = workId == null ? null : titles[workId];
    final missing = missingFor(workId);
    final templates = [
      if (work != null) 'Please finish “$work” as soon as you can.',
      if (work != null)
        'You have not turned in “$work” yet. Ask me if you need help.',
      'Please open EduLearn today and continue your quest.',
      'Great work this week. Keep it up!',
    ];

    Widget quick(String label, Set<String> ids) => ActionChip(
      label: Text('$label (${ids.length})'),
      onPressed: ids.isEmpty
          ? null
          : () => setState(() {
              chosen
                ..clear()
                ..addAll(ids);
            }),
    );

    final composer = SectionCard(
      title: 'Send a reminder',
      icon: Icons.notifications_active_outlined,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String?>(
              key: ValueKey(workId),
              initialValue: workId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'About (optional)'),
              items: [
                const DropdownMenuItem(
                  value: null,
                  child: Text('General reminder'),
                ),
                for (final w in published)
                  DropdownMenuItem(
                    value: '${w['id']}',
                    child: Text(
                      '${w['title']}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => workId = v),
            ),
            const SizedBox(height: 16),
            Text('To', style: AppText.label),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                quick('Everyone', names.keys.toSet()),
                quick(work == null ? 'Missing work' : 'Not turned in', missing),
                quick('Not started the game', notStarted),
                if (chosen.isNotEmpty)
                  ActionChip(
                    label: const Text('Clear'),
                    onPressed: () => setState(chosen.clear),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in widget.students)
                  FilterChip(
                    label: Text('${s['name']}'),
                    selected: chosen.contains('${s['id']}'),
                    onSelected: (on) => setState(
                      () => on
                          ? chosen.add('${s['id']}')
                          : chosen.remove('${s['id']}'),
                    ),
                  ),
              ],
            ),
            if (widget.students.isEmpty)
              const QuietNote(
                'Students appear after your administrator adds them to this class.',
              ),
            const SizedBox(height: 16),
            TextField(
              controller: message,
              maxLength: 500,
              minLines: 3,
              maxLines: 5,
              decoration: const InputDecoration(
                labelText: 'Message',
                alignLabelWithHint: true,
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in templates)
                  ActionChip(
                    label: Text(t, overflow: TextOverflow.ellipsis),
                    onPressed: () => setState(() => message.text = t),
                  ),
              ],
            ),
            if (error != null) ...[
              const SizedBox(height: 12),
              Text(error!, style: const TextStyle(color: AppColors.red)),
            ],
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: sending ? null : submit,
                icon: const Icon(Icons.send_rounded, size: 18),
                label: Text(
                  sending
                      ? 'Sending…'
                      : chosen.isEmpty
                      ? 'Send reminder'
                      : 'Send to ${chosen.length} ${chosen.length == 1 ? 'student' : 'students'}',
                ),
              ),
            ),
          ],
        ),
      ),
    );

    final sent = SectionCard(
      title: 'Sent reminders',
      icon: Icons.history_rounded,
      child: loading
          ? const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          : history.isEmpty
          ? const QuietNote('Reminders you send appear here.')
          : DividedList([
              for (final r in history.take(50))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InitialsAvatar(
                        initials: initialsOf(
                          names['${r['student_id']}'] ?? '?',
                        ),
                        tone: toneForName(names['${r['student_id']}'] ?? ''),
                        size: 36,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              names['${r['student_id']}'] ?? 'Former student',
                              style: AppText.itemTitle.copyWith(fontSize: 13),
                            ),
                            if (titles['${r['work_id']}'] case final t?)
                              Text('About “$t”', style: AppText.meta),
                            const SizedBox(height: 4),
                            Text('${r['message']}', style: AppText.body),
                            if (parseDate(r['created_at']) case final d?)
                              Text(
                                '${shortDate(d)} · ${timeOf(d)}',
                                style: AppText.meta,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ]),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TwoColumn(left: [composer], right: [sent], leftFlex: 1, rightFlex: 1),
        const SizedBox(height: 12),
        Text(
          'Students see reminders pinned at the top of their Classroom in the app for 14 days. Guardian emails are not available yet because the system does not store guardian contacts.',
          style: AppText.meta,
        ),
      ],
    );
  }
}
