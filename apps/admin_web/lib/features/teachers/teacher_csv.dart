import '../students/roster_csv.dart' show splitCsvLine;

/// One teacher row from a CSV, with why it cannot be imported (if anything).
class TeacherCsvRow {
  const TeacherCsvRow(this.line, this.name, this.email, [this.problem]);
  final int line;
  final String name, email;
  final String? problem;
  bool get ok => problem == null;
}

final _email = RegExp(r'^[^\s@,;]+@[^\s@,;]+\.[^\s@,;]+$');

/// Parses a teacher CSV for bulk account creation.
///
///   name,email
///   Rosa Dizon,rosa.dizon@school.edu.ph
///   "Santos, Ana",ana.santos@school.edu.ph
///
/// Header optional (columns found by name when present). Rows with a missing
/// name, an invalid email, a duplicate inside the file, or an email that
/// already belongs to a teacher are kept with a [TeacherCsvRow.problem] so the
/// preview can show them; only `ok` rows are imported.
List<TeacherCsvRow> parseTeacherCsv(String text, {Set<String> existingEmails = const {}}) {
  final lines = text.replaceAll('﻿', '').split(RegExp(r'\r\n|\n|\r'));
  var nameCol = 0, emailCol = 1, start = 0;
  final firstIndex = lines.indexWhere((l) => l.trim().isNotEmpty);
  if (firstIndex < 0) return const [];
  final header = splitCsvLine(lines[firstIndex]).map((h) => h.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '')).toList();
  if (header.any((h) => h.contains('email') || h.contains('name'))) {
    nameCol = header.indexWhere((h) => h.contains('name'));
    emailCol = header.indexWhere((h) => h.contains('email') || h.contains('mail'));
    start = firstIndex + 1;
  } else {
    start = firstIndex;
  }
  final taken = {for (final e in existingEmails) e.trim().toLowerCase()};
  final seen = <String>{};
  final rows = <TeacherCsvRow>[];
  for (var i = start; i < lines.length; i++) {
    if (lines[i].trim().isEmpty) continue;
    final cells = splitCsvLine(lines[i]);
    final name = nameCol >= 0 && nameCol < cells.length ? cells[nameCol].trim() : '';
    final email = emailCol >= 0 && emailCol < cells.length ? cells[emailCol].trim().toLowerCase() : '';
    final problem = name.isEmpty
        ? 'Missing name'
        : name.length > 100
            ? 'Name is too long'
            : !_email.hasMatch(email) || email.length > 254
                ? 'Invalid email'
                : taken.contains(email)
                    ? 'Already a teacher — skipped'
                    : seen.contains(email)
                        ? 'Duplicate in this file'
                        : null;
    if (problem == null) seen.add(email);
    rows.add(TeacherCsvRow(i + 1, name, email, problem));
  }
  return rows;
}
