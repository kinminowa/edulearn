import 'class_room.dart';
import 'student.dart';
import 'teacher.dart';
import 'admin_user.dart';
import 'class_request.dart';
import 'school_settings.dart';

Teacher teacherFromSupabase(Map<String, dynamic> row) => Teacher(
  uid: row['user_id'] as String,
  displayName: row['display_name'] as String,
  email: row['email'] as String?,
  photoUrl: row['photo_url'] as String?,
  status: row['active'] == true ? AccountStatus.active : AccountStatus.disabled,
  createdAt: DateTime.tryParse(row['created_at'] as String? ?? ''),
);

List<Map> _rows(Object? value) => [for (final r in (value as List? ?? const [])) r as Map];

/// Whether a student is expected to turn in [work]: published or closed work
/// for the whole class, or work assigned to them by name. Mirrors
/// private.work_assigned(), plus closed work, which still counts as missing.
bool classworkAssigned(Map work, String studentId) {
  if (work['status'] != 'published' && work['status'] != 'closed') return false;
  final ids = (work['config'] as Map?)?['assignedStudentIds'] as List? ?? const [];
  return ids.isEmpty || ids.contains(studentId);
}

/// Score as a 0–1 ratio, or null when ungraded. Same rule as the teacher portal.
double? submissionRatio(Map submission) {
  final score = submission['score'], max = submission['max_score'];
  if (score is! num || max is! num || max <= 0) return null;
  return (score / max).toDouble();
}

/// One student's classwork standing from their submissions and their class's work.
({double? average, int missing, int assigned, int turnedIn}) classworkStanding(
  String studentId,
  List<Map> work,
  List<Map> submissions,
) {
  final ratios = submissions.map(submissionRatio).whereType<double>().toList();
  final turnedIn = {for (final s in submissions) s['work_id']};
  final assigned = work.where((w) => classworkAssigned(w, studentId)).toList();
  final done = assigned.where((w) => turnedIn.contains(w['id'])).length;
  return (
    average: ratios.isEmpty ? null : ratios.reduce((a, b) => a + b) / ratios.length,
    missing: assigned.length - done,
    assigned: assigned.length,
    turnedIn: done,
  );
}

ClassRoom classFromSupabase(Map<String, dynamic> row) {
  // Live figures when the read embeds classwork and the roster's submissions.
  final work = _rows(row['classwork']);
  var assigned = 0, turnedIn = 0;
  final averages = <double>[];
  for (final student in _rows(row['roster']).where((r) => r['active'] != false)) {
    final standing = classworkStanding('${student['id']}', work, _rows(student['submissions']));
    assigned += standing.assigned;
    turnedIn += standing.turnedIn;
    if (standing.average != null) averages.add(standing.average!);
  }
  return ClassRoom(
    id: row['id'] as String,
    teacherId: row['teacher_id'] as String,
    gradeLevel: row['grade_level'] as int,
    section: row['section'] as String,
    subject: row['subject'] as String,
    classCode: row['class_code'] as String,
    status: ClassStatus.parse(row['status']),
    studentCount: row['student_count'] as int? ?? 0,
    completionRate: assigned == 0 ? 0 : turnedIn / assigned,
    averageScore: averages.isEmpty ? 0 : averages.reduce((a, b) => a + b) / averages.length,
  );
}

Student studentFromSupabase(Map<String, dynamic> row) {
  final progress = row['student_progress'] as Map?;
  final summary = progress?['summary'] as Map? ?? const {};
  int number(String key) => (summary[key] as num?)?.toInt() ?? 0;
  final total = number('totalDays'), completed = number('completedDays');
  // Only teacher-confirmed attendance is final; pending quest marks are counted separately.
  final attendance = [for (final a in (row['attendance'] as List? ?? const [])) a as Map];
  final confirmed = attendance.where((a) => a['confirmed'] != false).toList();
  int countOf(String status) => confirmed.where((a) => a['status'] == status).length;
  final standing = classworkStanding(
    row['id'] as String,
    _rows((row['classes'] as Map?)?['classwork']),
    _rows(row['submissions']),
  );
  return Student(
    id: row['id'] as String,
    name: row['name'] as String,
    classId: row['class_id'] as String,
    studentNumber: row['student_number'] as String,
    gradeLevel: (row['classes'] as Map?)?['grade_level'] as int? ?? 0,
    questProgress: total > 0 ? (completed / total).clamp(0.0, 1.0) : 0,
    xp: number('xp'),
    coins: number('coins'),
    collectibles: number('collectibles'),
    completedDays: completed,
    totalDays: total,
    gameSummary: Map<String, dynamic>.from(summary),
    lastActiveAt: DateTime.tryParse(progress?['updated_at'] as String? ?? ''),
    attendanceRate: confirmed.isEmpty ? null : (countOf('present') + countOf('late')) / confirmed.length,
    absences: countOf('absent'),
    lateCount: countOf('late'),
    pendingAttendance: attendance.length - confirmed.length,
    averageScore: standing.average,
    missingCount: standing.missing,
  );
}

AdminUser adminFromSupabase(Map<String, dynamic> row) => AdminUser(
  uid: row['user_id'] as String,
  displayName: row['display_name'] as String,
  email: row['email'] as String? ?? '',
  photoPath: row['photo_path'] as String?,
);

ClassRequest classRequestFromSupabase(Map<String, dynamic> row) => ClassRequest(
  id: row['id'] as String,
  teacherId: row['teacher_id'] as String,
  gradeLevel: row['grade_level'] as int,
  section: row['section'] as String,
  subject: row['subject'] as String,
  note: row['note'] as String? ?? '',
  status: RequestStatus.parse(row['status']),
  createdAt: DateTime.tryParse(row['created_at'] as String? ?? ''),
  decidedAt: DateTime.tryParse(row['decided_at'] as String? ?? ''),
  decisionNote: row['decision_note'] as String? ?? '',
  classId: row['class_id'] as String?,
);

SchoolSettings schoolFromSupabase(Map<String, dynamic> row) => SchoolSettings(
  schoolName: row['school_name'] as String? ?? 'EduLearn School',
  schoolYear: row['school_year'] as String? ?? '',
  contactEmail: row['contact_email'] as String? ?? '',
);
