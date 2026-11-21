import 'dart:typed_data';

import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:edulearn_core/edulearn_core.dart';
import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// School reports built automatically every Monday 6:00 AM (Asia/Manila) by
/// the database scheduler: weekly activity, top performers and inactive users.
/// Administrators can also build them now and download PDF or Excel files.
abstract class SchoolReportsApi {
  Future<List<Map<String, dynamic>>> latest();
  Future<void> generateNow();

  /// Stores [bytes] privately and returns a short-lived link that downloads it.
  Future<String> store(Uint8List bytes, String fileName, String contentType);
}

class SupabaseSchoolReportsApi implements SchoolReportsApi {
  const SupabaseSchoolReportsApi();
  @override
  Future<List<Map<String, dynamic>>> latest() async {
    final rows = await EdulearnBackend.client
        .from('school_reports')
        .select('id,kind,period_start,period_end,data,generated_by,created_at')
        .order('period_end', ascending: false)
        .order('kind')
        .limit(30);
    return [for (final r in rows) Map<String, dynamic>.from(r)];
  }

  @override
  Future<void> generateNow() => EdulearnBackend.rpc('generate_school_reports', {});

  @override
  Future<String> store(Uint8List bytes, String fileName, String contentType) async {
    final uid = EdulearnBackend.client.auth.currentUser!.id;
    final path = '$uid/${DateTime.now().millisecondsSinceEpoch}_$fileName';
    final bucket = EdulearnBackend.client.storage.from('school-reports');
    await bucket.uploadBinary(path, bytes, fileOptions: FileOptions(contentType: contentType));
    final signed = await bucket.createSignedUrl(path, 600);
    // `download` makes Storage send the file as an attachment with this name, so opening the
    // link in the same tab downloads it instead of navigating away (and no popup is needed).
    return downloadLink(signed, fileName);
  }
}

/// Adds Storage's `download=<file name>` parameter to a signed URL.
String downloadLink(String signedUrl, String fileName) {
  final uri = Uri.parse(signedUrl);
  return uri.replace(queryParameters: {...uri.queryParameters, 'download': fileName}).toString();
}

const reportTitles = {
  'weekly_activity': 'Weekly activity',
  'top_performers': 'Top performers',
  'inactive_users': 'Inactive users',
};
const _reportIcons = {
  'weekly_activity': Icons.insights_outlined,
  'top_performers': Icons.emoji_events_outlined,
  'inactive_users': Icons.person_off_outlined,
};
const _reportNotes = {
  'weekly_activity': 'Active learners, submissions and lessons read per class this week.',
  'top_performers': 'The ten learners with the most game XP, with their quiz average.',
  'inactive_users': 'Learners and teachers with no activity during the week.',
};

/// The newest week's three reports, in a fixed order.
List<Map<String, dynamic>> newestWeek(List<Map<String, dynamic>> rows) {
  if (rows.isEmpty) return const [];
  final end = rows.first['period_end'];
  final week = rows.where((r) => r['period_end'] == end).toList();
  week.sort((a, b) => reportTitles.keys.toList().indexOf('${a['kind']}').compareTo(reportTitles.keys.toList().indexOf('${b['kind']}')));
  return week;
}

ReportTable tableOf(Map<String, dynamic> report) {
  final data = Map<String, dynamic>.from(report['data'] as Map);
  return ReportTable(
    [for (final c in (data['columns'] as List)) '$c'],
    [
      for (final r in (data['rows'] as List)) [for (final c in (r as List)) c == null ? '' : '$c'],
    ],
  );
}

String _date(String? iso) {
  final d = DateTime.tryParse(iso ?? '');
  if (d == null) return iso ?? '';
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${months[d.month - 1]} ${d.day}, ${d.year}';
}

String _dateTime(String? iso) {
  final d = DateTime.tryParse(iso ?? '')?.toLocal();
  if (d == null) return '';
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${_date(iso)} at $h:${'${d.minute}'.padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

class AutomatedReportsPanel extends StatefulWidget {
  const AutomatedReportsPanel({super.key, this.api = const SupabaseSchoolReportsApi(), this.open});
  final SchoolReportsApi api;

  /// Opens a download link; replaced in tests.
  final Future<void> Function(String url)? open;
  @override
  State<AutomatedReportsPanel> createState() => _AutomatedReportsPanelState();
}

enum _Busy { none, building, excel, pdf }

class _AutomatedReportsPanelState extends State<AutomatedReportsPanel> {
  List<Map<String, dynamic>> week = [];
  bool loading = true;
  _Busy busy = _Busy.none;
  String? loadError, actionError, notice;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      loadError = null;
    });
    try {
      final rows = await widget.api.latest();
      if (mounted) setState(() => week = newestWeek(rows));
    } catch (_) {
      if (mounted) setState(() => loadError = 'School reports could not be loaded. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> act(_Busy what, Future<void> Function() op) async {
    setState(() {
      busy = what;
      actionError = null;
      notice = null;
    });
    try {
      await op();
    } catch (e) {
      if (mounted) {
        setState(() => actionError = e is BackendFailure
            ? e.message
            : e is PostgrestException && ['22023', '42501'].contains(e.code)
                ? e.message
                : 'That did not work. Check your connection and try again.');
      }
    } finally {
      if (mounted) setState(() => busy = _Busy.none);
    }
  }

  String get period => week.isEmpty ? '' : '${_date('${week.first['period_start']}')} – ${_date('${week.first['period_end']}')}';

  Future<void> download({required bool pdf}) => act(pdf ? _Busy.pdf : _Busy.excel, () async {
        final slug = fileSlug('edulearn school reports ${week.first['period_start']} ${week.first['period_end']}');
        final Uint8List bytes;
        if (pdf) {
          bytes = await reportPdfBytes(
            title: 'EduLearn school reports',
            subtitle: 'Week $period · built ${week.first['generated_by'] == 'schedule' ? 'automatically' : 'by an administrator'}',
            sections: [for (final r in week) ReportSection(reportTitles['${r['kind']}'] ?? '${r['kind']}', table: tableOf(r))],
          );
        } else {
          bytes = reportXlsxBytes([for (final r in week) (reportTitles['${r['kind']}'] ?? '${r['kind']}', tableOf(r))]);
        }
        final url = await widget.api.store(
          bytes,
          '$slug.${pdf ? 'pdf' : 'xlsx'}',
          pdf ? 'application/pdf' : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        );
        await (widget.open ?? (u) => launchUrl(Uri.parse(u), webOnlyWindowName: '_self'))(url);
        if (mounted) setState(() => notice = '${pdf ? 'PDF' : 'Excel file'} downloaded.');
      });

  Widget _button(String label, IconData icon, _Busy kind, VoidCallback? onPressed, {bool filled = false}) {
    final working = busy == kind;
    final child = working
        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
        : Icon(icon, size: 18);
    final text = Text(working ? '$label…' : label);
    final enabled = busy == _Busy.none ? onPressed : null;
    return filled
        ? FilledButton.icon(onPressed: enabled, icon: child, label: text)
        : OutlinedButton.icon(
            style: OutlinedButton.styleFrom(backgroundColor: Colors.white),
            onPressed: enabled,
            icon: child,
            label: text,
          );
  }

  @override
  Widget build(BuildContext context) {
    final header = SectionCard(
      title: 'Automated school reports',
      icon: Icons.schedule_outlined,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Built automatically every Monday at 6:00 AM (Philippine time) for the previous week. '
              'Build them now to see this week so far.',
              style: AppText.body,
            ),
            if (week.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                Pill('Week: $period', tone: Tone.blue, icon: Icons.date_range_outlined),
                Pill(
                  week.first['generated_by'] == 'schedule' ? 'Built automatically' : 'Built by an administrator',
                  tone: Tone.green,
                  icon: Icons.check_circle_outline,
                ),
                if (_dateTime('${week.first['created_at']}').isNotEmpty)
                  Pill('Updated ${_dateTime('${week.first['created_at']}')}', tone: Tone.neutral),
              ]),
            ],
            const SizedBox(height: 14),
            Wrap(spacing: 10, runSpacing: 10, children: [
              _button('Build reports now', Icons.refresh_rounded, _Busy.building, () => act(_Busy.building, () async {
                    await widget.api.generateNow();
                    await load();
                    if (mounted) setState(() => notice = 'Reports rebuilt for $period.');
                  }), filled: true),
              _button('Download Excel', Icons.table_view_outlined, _Busy.excel, week.isEmpty || loading ? null : () => download(pdf: false)),
              _button('Download PDF', Icons.picture_as_pdf_outlined, _Busy.pdf, week.isEmpty || loading ? null : () => download(pdf: true)),
            ]),
            if (actionError != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(actionError!, style: AppText.meta.copyWith(color: AppColors.red)),
              ),
            if (notice != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(notice!, style: AppText.meta.copyWith(color: AppColors.primary)),
              ),
          ],
        ),
      ),
    );

    final Widget body;
    if (loading) {
      body = const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: Column(children: [CircularProgressIndicator(), SizedBox(height: 12), Text('Loading school reports…')])),
      );
    } else if (loadError != null) {
      body = EmptyNote(loadError!, icon: Icons.cloud_off_outlined, actionLabel: 'Try again', onAction: load);
    } else if (week.isEmpty) {
      body = const EmptyNote(
        'No reports yet. They are built every Monday at 6:00 AM, or press "Build reports now".',
        icon: Icons.assessment_outlined,
      );
    } else {
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final r in week) ...[
          const SizedBox(height: 20),
          _ReportSection(report: r),
        ],
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [header, body]);
  }
}

class _ReportSection extends StatelessWidget {
  const _ReportSection({required this.report});
  final Map<String, dynamic> report;

  @override
  Widget build(BuildContext context) {
    final kind = '${report['kind']}';
    final t = tableOf(report);
    return SectionCard(
      title: reportTitles[kind] ?? kind,
      icon: _reportIcons[kind] ?? Icons.table_chart_outlined,
      trailing: Pill('${t.rows.length} ${t.rows.length == 1 ? 'row' : 'rows'}', tone: Tone.neutral),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(_reportNotes[kind] ?? '', style: AppText.meta),
          const SizedBox(height: 12),
          if (t.rows.isEmpty)
            Text('Nothing to report this week.', style: AppText.body)
          else
            LayoutBuilder(builder: (context, box) {
              // Narrow screens: one card per row instead of a wide table.
              if (box.maxWidth < 640) {
                return Column(children: [
                  for (final row in t.rows)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.chip,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        for (var i = 0; i < t.headers.length && i < row.length; i++)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              SizedBox(width: 130, child: Text(t.headers[i], style: AppText.meta)),
                              Expanded(child: Text(row[i], style: AppText.body)),
                            ]),
                          ),
                      ]),
                    ),
                ]);
              }
              return Scrollbar(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: box.maxWidth),
                    child: DataTable(
                      headingRowColor: WidgetStatePropertyAll(AppColors.chip),
                      headingTextStyle: AppText.meta.copyWith(fontWeight: FontWeight.w700, color: AppColors.ink),
                      dataTextStyle: AppText.body,
                      columnSpacing: 28,
                      columns: [
                        for (final h in t.headers)
                          DataColumn(label: Text(h), numeric: t.rows.every((r) => r.length > t.headers.indexOf(h) &&
                              RegExp(r'^-?\d+(\.\d+)?$').hasMatch(r[t.headers.indexOf(h)]))),
                      ],
                      rows: [for (final row in t.rows) DataRow(cells: [for (final c in row) DataCell(Text(c))])],
                    ),
                  ),
                ),
              );
            }),
        ]),
      ),
    );
  }
}
