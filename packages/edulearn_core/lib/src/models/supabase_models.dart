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

ClassRoom classFromSupabase(Map<String, dynamic> row) => ClassRoom(
  id: row['id'] as String,
  teacherId: row['teacher_id'] as String,
  gradeLevel: row['grade_level'] as int,
  section: row['section'] as String,
  subject: row['subject'] as String,
  classCode: row['class_code'] as String,
  status: ClassStatus.parse(row['status']),
  studentCount: row['student_count'] as int? ?? 0,
);

Student studentFromSupabase(Map<String, dynamic> row) {
  final progress = row['student_progress'] as Map?;
  final summary = progress?['summary'] as Map? ?? const {};
  int number(String key) => (summary[key] as num?)?.toInt() ?? 0;
  final total = number('totalDays'), completed = number('completedDays');
  // Only teacher-confirmed attendance is final; pending quest marks are counted separately.
  final attendance = [for (final a in (row['attendance'] as List? ?? const [])) a as Map];
  final confirmed = attendance.where((a) => a['confirmed'] != false).toList();
  int countOf(String status) => confirmed.where((a) => a['status'] == status).length;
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
