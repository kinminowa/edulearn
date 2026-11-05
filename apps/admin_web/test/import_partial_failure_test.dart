import 'package:admin_web/data/admin_repository.dart';
import 'package:edulearn_core/edulearn_core.dart';
import 'package:flutter_test/flutter_test.dart';

class FailingImportRepository extends AdminRepository {
  FailingImportRepository() : super.supabase();
  @override
  Future<String> addStudent(
    ClassRoom c, {
    required String name,
    required String number,
  }) async {
    if (number == '2') throw StateError('student_number_exists');
    return 'test-only-code';
  }
}

void main() {
  test(
    'successful import codes remain available when a later row fails',
    () async {
      final codes = <String>[];
      final repository = FailingImportRepository();
      const room = ClassRoom(
        id: 'c',
        teacherId: 't',
        gradeLevel: 4,
        section: 'A',
        classCode: 'c',
        studentCount: 0,
        completionRate: 0,
        averageScore: 0,
      );
      await expectLater(
        repository.importStudents(room, [
          (name: 'First', number: '1'),
          (name: 'Duplicate', number: '2'),
        ], onCode: codes.add),
        throwsStateError,
      );
      expect(codes, ['1: test-only-code']);
    },
  );
}
