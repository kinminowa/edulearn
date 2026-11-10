import 'package:edulearn/features/classroom/connected_classroom.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('deadlines show in school time whatever the phone time zone', () {
    // 18 Nov 2026, 15:59 UTC is 11:59 PM on 18 Nov in the Philippines.
    final ms = DateTime.utc(2026, 11, 18, 15, 59).millisecondsSinceEpoch;
    expect(classroomDate(ms), 'Nov 18, 11:59 PM');
    // 16:00 UTC is already the next school day.
    expect(classroomDate(DateTime.utc(2026, 11, 18, 16, 0).millisecondsSinceEpoch), 'Nov 19, 12:00 AM');
    expect(classroomDate(null), 'No due date');
  });
}
