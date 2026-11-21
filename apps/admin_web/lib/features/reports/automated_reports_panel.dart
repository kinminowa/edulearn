import 'dart:typed_data';

import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:edulearn_core/edulearn_core.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// School reports built automatically every Monday 6:00 AM (Asia/Manila) by
/// the database scheduler: weekly activity, top performers and inactive users.
/// Administrators can also build them now and download PDF or Excel files.
abstract class SchoolReportsApi {
  Future<List<Map<String, dynamic>>> latest();
  Future<void> generateNow();

  /// Stores [bytes] privately and returns a short-lived download link.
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
    return bucket.createSignedUrl(path, 600);
  }
}

const reportTitles = {
  'weekly_activity': 'Weekly activity',
  'top_performers': 'Top performers',
  'inactive_users': 'Inactive users',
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

class AutomatedReportsPanel extends StatefulWidget {
  const AutomatedReportsPanel({super.key, this.api = const SupabaseSchoolReportsApi(), this.open});
  final SchoolReportsApi api;

  /// Opens a download link; replaced in tests.
  final Future<void> Function(String url)? open;
  @override
  State<AutomatedReportsPanel> createState() => _AutomatedReportsPanelState();
}

class _AutomatedReportsPanelState extends State<AutomatedReportsPanel> {
  List<Map<String, dynamic>> week = [];
  bool loading = true, busy = false;
  String? error, notice;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final rows = await widget.api.latest();
      if (mounted) setState(() => week = newestWeek(rows));
    } catch (_) {
      if (mounted) setState(() => error = 'Could not load school reports.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> act(Future<void> Function() op) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await op();
    } catch (e) {
      if (mounted) setState(() => error = e is BackendFailure ? e.message : 'Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String get period => week.isEmpty ? '' : '${week.first['period_start']} to ${week.first['period_end']}';

  Future<void> download({required bool pdf}) => act(() async {
        final slug = fileSlug('edulearn school reports $period');
        final Uint8List bytes;
        if (pdf) {
          bytes = await reportPdfBytes(
            title: 'EduLearn school reports',
            subtitle: 'Week $period · generated ${week.first['generated_by'] == 'schedule' ? 'automatically' : 'by an administrator'}',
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
        await (widget.open ?? (u) => launchUrl(Uri.parse(u)))(url);
        if (mounted) setState(() => notice = '${pdf ? 'PDF' : 'Excel file'} is ready. The download link works for 10 minutes.');
      });

  @override
  Widget build(BuildContext context) {
    if (loading) return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Reports are built automatically every Monday at 6:00 AM for the previous week. '
          'You can also build them now.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          FilledButton.icon(
            onPressed: busy
                ? null
                : () => act(() async {
                      await widget.api.generateNow();
                      await load();
                      notice = 'Reports rebuilt for $period.';
                    }),
            icon: const Icon(Icons.refresh),
            label: const Text('Build reports now'),
          ),
          OutlinedButton.icon(
            onPressed: busy || week.isEmpty ? null : () => download(pdf: false),
            icon: const Icon(Icons.table_view_outlined),
            label: const Text('Download Excel'),
          ),
          OutlinedButton.icon(
            onPressed: busy || week.isEmpty ? null : () => download(pdf: true),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('Download PDF'),
          ),
          if (week.isNotEmpty) Text('Week: $period'),
        ]),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: TextStyle(color: Colors.red.shade800))),
        if (notice != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(notice!)),
        if (week.isEmpty)
          const Padding(padding: EdgeInsets.all(24), child: Text('No reports yet. Build them now or wait for Monday.')),
        for (final r in week) ...[
          const SizedBox(height: 20),
          Text(reportTitles['${r['kind']}'] ?? '${r['kind']}', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Builder(builder: (context) {
            final t = tableOf(r);
            if (t.rows.isEmpty) return const Text('Nothing to report this week.');
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: [for (final h in t.headers) DataColumn(label: Text(h))],
                rows: [for (final row in t.rows) DataRow(cells: [for (final c in row) DataCell(Text(c))])],
              ),
            );
          }),
        ],
      ],
    );
  }
}
