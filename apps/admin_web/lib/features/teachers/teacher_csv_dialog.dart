import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/admin_providers.dart';
import '../../providers/core_providers.dart';
import 'teacher_csv.dart';

/// Bulk teacher accounts from a CSV: preview with validation, then create each
/// account (EduLearn emails every teacher a password-setup link). Safe to run
/// again: teachers who already exist are skipped, and failed rows can be retried.
Future<void> showTeacherCsvDialog(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const TeacherCsvDialog());

typedef CreateTeacher = Future<({bool emailed, String? message})> Function(String name, String email);

class TeacherCsvDialog extends ConsumerStatefulWidget {
  const TeacherCsvDialog({super.key, this.create, this.existingEmails});

  /// Injected in tests; defaults to the staff-admin Edge Function.
  final CreateTeacher? create;
  final Set<String>? existingEmails;

  @override
  ConsumerState<TeacherCsvDialog> createState() => _TeacherCsvDialogState();
}

enum _RowState { pending, created, emailFailed, failed }

class _TeacherCsvDialogState extends ConsumerState<TeacherCsvDialog> {
  final text = TextEditingController();
  List<TeacherCsvRow> rows = [];
  final results = <int, (_RowState, String)>{};
  bool importing = false;

  Set<String> get existing =>
      widget.existingEmails ??
      {for (final t in ref.read(teachersProvider).valueOrNull ?? const []) if (t.email != null) t.email!.toLowerCase()};

  void preview() => setState(() {
        rows = parseTeacherCsv(text.text, existingEmails: existing);
        results.clear();
      });

  Future<void> pick() async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['csv', 'txt'], withData: true);
    final bytes = picked?.files.single.bytes;
    if (bytes == null) return;
    text.text = utf8.decode(bytes, allowMalformed: true);
    preview();
  }

  Future<void> import({bool retryOnly = false}) async {
    final create = widget.create ??
        (String name, String email) async {
          final r = await ref.read(adminFunctionsProvider).createTeacherAccount(displayName: name, email: email);
          return (emailed: r.emailed, message: r.message);
        };
    setState(() => importing = true);
    for (final row in rows.where((r) => r.ok)) {
      final previous = results[row.line]?.$1;
      if (previous == _RowState.created || previous == _RowState.emailFailed) continue;
      if (retryOnly && previous != _RowState.failed) continue;
      setState(() => results[row.line] = (_RowState.pending, 'Creating…'));
      try {
        final r = await create(row.name, row.email);
        results[row.line] = r.emailed
            ? (_RowState.created, 'Created · password link emailed')
            : (_RowState.emailFailed, r.message ?? 'Created · email not sent (use "Email password link")');
      } catch (e) {
        results[row.line] = (_RowState.failed, '$e'.replaceFirst('Exception: ', ''));
      }
      if (mounted) setState(() {});
    }
    if (mounted) setState(() => importing = false);
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = rows.where((r) => r.ok).length;
    final failed = results.values.where((r) => r.$1 == _RowState.failed).length;
    final created = results.values.where((r) => r.$1 == _RowState.created || r.$1 == _RowState.emailFailed).length;
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return AlertDialog(
      insetPadding: EdgeInsets.symmetric(horizontal: narrow ? 12 : 40, vertical: 24),
      title: const Text('Import teachers from CSV'),
      content: SizedBox(
        width: 720,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Columns: name, email (header row optional). Each teacher receives an email to set their own password.'),
              const SizedBox(height: 12),
              Wrap(spacing: 12, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                OutlinedButton.icon(onPressed: importing ? null : pick, icon: const Icon(Icons.upload_file), label: const Text('Choose CSV file')),
                const Text('or paste below'),
              ]),
              const SizedBox(height: 8),
              TextField(
                controller: text,
                minLines: 4,
                maxLines: 8,
                enabled: !importing,
                decoration: const InputDecoration(labelText: 'CSV text', border: OutlineInputBorder(), hintText: 'name,email'),
                onChanged: (_) => preview(),
              ),
              const SizedBox(height: 12),
              if (rows.isNotEmpty)
                Text('$ready ready · ${rows.length - ready} need attention'
                    '${results.isEmpty ? '' : ' · $created created${failed > 0 ? ' · $failed failed' : ''}'}'),
              for (final r in rows)
                ListTile(
                  dense: true,
                  leading: Icon(
                    switch (results[r.line]?.$1) {
                      _RowState.created => Icons.check_circle,
                      _RowState.emailFailed => Icons.mark_email_unread_outlined,
                      _RowState.failed => Icons.error_outline,
                      _RowState.pending => Icons.hourglass_top,
                      null => r.ok ? Icons.person_add_alt_1_outlined : Icons.warning_amber_rounded,
                    },
                    color: r.ok ? null : Colors.orange.shade800,
                  ),
                  title: Text('${r.name.isEmpty ? '(no name)' : r.name} · ${r.email.isEmpty ? '(no email)' : r.email}'),
                  subtitle: Text(results[r.line]?.$2 ?? r.problem ?? 'Ready (line ${r.line})'),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: importing ? null : () => Navigator.pop(context), child: const Text('Close')),
        if (failed > 0)
          OutlinedButton(onPressed: importing ? null : () => import(retryOnly: true), child: Text('Retry $failed failed')),
        FilledButton.icon(
          onPressed: importing || ready == 0 || created == ready ? null : () => import(),
          icon: const Icon(Icons.group_add_outlined),
          label: Text(importing ? 'Importing…' : 'Create $ready teacher accounts'),
        ),
      ],
    );
  }
}

