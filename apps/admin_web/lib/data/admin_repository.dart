import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:edulearn_core/edulearn_core.dart';

/// School-wide Firestore reads and the few direct writes an admin may make
/// (the rules allow them only for users with the `admin` role).
class AdminRepository {
  AdminRepository(this._firebaseDb);
  AdminRepository.supabase() : _firebaseDb = null;

  final FirebaseFirestore? _firebaseDb;
  FirebaseFirestore get _db => _firebaseDb!;

  CollectionReference<Json> get _classes => _db.collection('classes');
  CollectionReference<Json> get _students => _db.collection('students');

  Stream<List<Teacher>> watchTeachers() => _firebaseDb == null
      ? EdulearnBackend.watch('profiles').map(
          (rows) => rows
              .where((r) => r['role'] == 'teacher')
              .map(teacherFromSupabase)
              .toList(),
        )
      : _db
            .collection('teachers')
            .orderBy('displayName')
            .snapshots()
            .map((s) => s.docs.map(Teacher.fromDoc).toList());

  Stream<List<ClassRoom>> watchClasses() => _firebaseDb == null
      ? EdulearnBackend.watch(
          'classes',
          order: 'grade_level',
          // Classwork and roster submissions give live completion and scores.
          // Student activity bumps classroom_events, which refreshes this read.
          select:
              '*, classwork(id,status,config), roster!roster_class_id_fkey(id,active,submissions(work_id,score,max_score))',
          dependencies: const ['classroom_events', 'roster'],
        ).map((rows) => rows.map(classFromSupabase).toList())
      : _classes
            .orderBy('gradeLevel')
            .snapshots()
            .map(
              (s) => s.docs.map(ClassRoom.fromDoc).toList()
                ..sort((a, b) {
                  final g = a.gradeLevel.compareTo(b.gradeLevel);
                  return g != 0 ? g : a.section.compareTo(b.section);
                }),
            );

  Stream<List<Student>> watchStudents() => _firebaseDb == null
      ? EdulearnBackend.watch(
          'roster',
          select:
              '*, classes!roster_class_id_fkey(grade_level,classwork(id,status,config)), student_progress(summary,updated_at), attendance(status,confirmed,day), submissions(work_id,score,max_score)',
          dependencies: const ['classroom_events', 'classes', 'attendance'],
          order: 'name',
        ).map(
          (rows) => rows
              .where((r) => r['active'] == true)
              .map(studentFromSupabase)
              .toList(),
        )
      : _students
            .orderBy('name')
            .snapshots()
            .map((s) => s.docs.map(Student.fromDoc).toList());

  Stream<List<ClassRequest>> watchRequests() => _firebaseDb == null
      ? EdulearnBackend.watch(
          'class_requests',
        ).map((rows) => rows.map(classRequestFromSupabase).toList())
      : _db
            .collection('classRequests')
            .orderBy('createdAt', descending: true)
            .limit(300)
            .snapshots()
            .map((s) => s.docs.map(ClassRequest.fromDoc).toList());

  Stream<List<AdminUser>> watchAdmins() => _firebaseDb == null
      ? EdulearnBackend.watch('profiles').map(
          (rows) => rows
              .where((r) => r['role'] == 'admin' || r['admin'] == true)
              .map(adminFromSupabase)
              .toList(),
        )
      : _db
            .collection('admins')
            .snapshots()
            .map((s) => s.docs.map(AdminUser.fromDoc).toList());

  Stream<SchoolSettings> watchSettings() => _firebaseDb == null
      ? EdulearnBackend.watch('school_settings', order: 'id').map(
          (rows) => rows.isEmpty
              ? const SchoolSettings()
              : schoolFromSupabase(rows.single),
        )
      : _db
            .collection('settings')
            .doc('school')
            .snapshots()
            .map(
              (d) =>
                  d.exists ? SchoolSettings.fromDoc(d) : const SchoolSettings(),
            );

  Stream<List<MonthlyStat>> watchMonthlyStats(String classId) =>
      _firebaseDb == null
      ? Stream.error(
          const BackendFailure(
            'migration_pending',
            'School report migration is not complete.',
          ),
        )
      : _classes
            .doc(classId)
            .collection('monthlyStats')
            .orderBy('month', descending: true)
            .limit(24)
            .snapshots()
            .map((s) => s.docs.map(MonthlyStat.fromDoc).toList());

  Future<void> saveSettings(SchoolSettings s) async {
    if (_firebaseDb == null) {
      await EdulearnBackend.rpc('save_school_settings', {
        'school_name': s.schoolName,
        'school_year': s.schoolYear,
        'contact_email': s.contactEmail,
      });
      return;
    }
    await _db.collection('settings').doc('school').set(s.toMap());
  }

  /// #4: how a student number becomes the student's school email, e.g.
  /// `{student_number}@school.edu.ph`. Empty turns email alerts off.
  Future<String> loadStudentEmailTemplate() async {
    final row = await EdulearnBackend.client
        .from('school_settings')
        .select('student_email_template')
        .eq('id', 'school')
        .maybeSingle();
    return '${row?['student_email_template'] ?? ''}';
  }

  Future<String?> saveStudentEmailTemplate(String template) async {
    final result = await EdulearnBackend.rpc('save_student_email_template', {
      'template': template.trim(),
    });
    return result['example'] as String?;
  }

  // ---- classes (reassign / rename / archive; codes via functions)
  Future<void> updateClass(
    ClassRoom c, {
    required String teacherId,
    required int gradeLevel,
    required String section,
    required String subject,
  }) async {
    if (_firebaseDb == null) {
      await EdulearnBackend.rpc('update_class', {
        'class_id': c.id,
        'teacher_id': teacherId,
        'grade_level': gradeLevel,
        'section': section.trim(),
        'subject': subject.trim(),
      });
      return;
    }
    await _classes.doc(c.id).update({
      'teacherId': teacherId,
      'gradeLevel': gradeLevel,
      'section': section.trim(),
      'subject': subject.trim(),
    });
  }

  Future<void> setArchived(ClassRoom c, bool archived) async {
    if (_firebaseDb == null) {
      await EdulearnBackend.rpc('set_class_archived', {
        'class_id': c.id,
        'archived': archived,
      });
      return;
    }
    await _classes.doc(c.id).update({
      'status': archived ? ClassStatus.archived.name : ClassStatus.active.name,
      'archivedAt': archived ? FieldValue.serverTimestamp() : null,
    });
  }

  // ---- students (class rosters)
  Future<String> addStudent(
    ClassRoom c, {
    required String name,
    required String number,
  }) async {
    if (_firebaseDb == null) {
      return (await EdulearnBackend.rpc('provision_student', {
            'class_id': c.id,
            'name': name.trim(),
            'student_number': number.trim(),
          }))['code']
          as String;
    }
    final result =
        await FirebaseFunctions.instanceFor(
          region: 'asia-southeast1',
        ).httpsCallable('provisionStudentAccount').call({
          'classId': c.id,
          'teacherId': c.teacherId,
          'name': name.trim(),
          'studentNumber': number.trim(),
        });
    return (result.data as Map)['code'] as String;
  }

  /// Rename, renumber, or move to another class.
  Future<void> updateStudent(
    Student s,
    ClassRoom c, {
    required String name,
    required String number,
  }) async {
    if (_firebaseDb == null) {
      await EdulearnBackend.rpc('update_student_roster', {
        'student_id': s.id,
        'class_id': c.id,
        'name': name.trim(),
        'student_number': number.trim(),
      });
      return;
    }
    await FirebaseFunctions.instanceFor(
      region: 'asia-southeast1',
    ).httpsCallable('updateStudentRoster').call({
      'recordId': s.id,
      'classId': c.id,
      'name': name.trim(),
      'studentNumber': number.trim(),
    });
  }

  Future<void> deleteStudent(String studentId) async {
    if (_firebaseDb == null) {
      await EdulearnBackend.rpc('deactivate_student', {
        'student_id': studentId,
      });
      return;
    }
    await _students.doc(studentId).delete();
  }

  /// Each row uses the trusted account endpoint; no client-generated identities.
  Future<List<String>> importStudents(
    ClassRoom c,
    List<({String name, String number})> rows, {
    void Function(String code)? onCode,
  }) async {
    if (rows.length > 25) {
      throw StateError(
        'Import at most 25 students per minute. Split larger files to keep account provisioning rate limited.',
      );
    }
    final codes = <String>[];
    for (final row in rows) {
      final code = await addStudent(c, name: row.name, number: row.number);
      final entry = '${row.number}: $code';
      codes.add(entry);
      onCode?.call(entry);
    }
    return codes;
  }
}
