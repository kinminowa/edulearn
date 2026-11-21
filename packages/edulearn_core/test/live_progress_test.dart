import 'package:edulearn_core/edulearn_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final roster = <String, dynamic>{
    'id': 's',
    'name': 'Learner',
    'class_id': 'c',
    'student_number': '1',
  };
  test('admin reads game summary and activity time from progress relation', () {
    final student = studentFromSupabase({
      ...roster,
      'student_progress': {
        'summary': {
          'xp': 120,
          'coins': 8,
          'collectibles': 2,
          'completedDays': 3,
          'totalDays': 120,
        },
        'updated_at': '2026-11-21T01:00:00Z',
      },
    });
    expect(student.xp, 120);
    expect(student.coins, 8);
    expect(student.collectibles, 2);
    expect(student.questProgress, 3 / 120);
    expect(student.lastActiveAt, DateTime.utc(2026, 11, 21, 1));
    expect(student.averageScore, isNull);
  });
  test('unenrolled learner has no progress relation', () {
    final student = studentFromSupabase({...roster, 'student_progress': null});
    expect(student.xp, 0);
    expect(student.questProgress, 0);
    expect(student.lastActiveAt, isNull);
  });
}
