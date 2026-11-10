import 'package:flutter_test/flutter_test.dart';
import 'package:teacher_web/core/school_time.dart';

void main() {
  test('a school wall-clock deadline is stored as the right UTC instant', () {
    // 18 Nov 2026, 11:59 PM in the Philippines is 15:59 UTC the same day.
    expect(SchoolTime.toUtc(2026, 11, 18, 23, 59), DateTime.utc(2026, 11, 18, 15, 59));
    // 7:30 AM school time is the previous evening in UTC.
    expect(SchoolTime.toUtc(2026, 11, 18, 7, 30), DateTime.utc(2026, 11, 17, 23, 30));
  });

  test('a stored deadline reopens as the same school date and time', () {
    final stored = SchoolTime.toUtc(2026, 11, 18, 23, 59);
    final reopened = SchoolTime.wallClock(DateTime.parse(stored.toIso8601String()));
    expect([reopened.year, reopened.month, reopened.day, reopened.hour, reopened.minute], [2026, 11, 18, 23, 59]);
    expect(SchoolTime.formatDate(stored), 'Wed, 18 Nov 2026');
    expect(SchoolTime.formatTime(stored), '11:59 PM');
  });

  test('display does not depend on the device time zone', () {
    // The same instant parsed with an explicit offset reads the same school time.
    final fromServer = DateTime.parse('2026-11-18T15:59:00+00:00');
    final asLocal = fromServer.toLocal();
    expect(SchoolTime.formatTime(asLocal), '11:59 PM');
    expect(SchoolTime.formatTime(SchoolTime.toUtc(2026, 1, 1, 0, 5)), '12:05 AM');
    expect(SchoolTime.formatTime(SchoolTime.toUtc(2026, 1, 1, 12, 0)), '12:00 PM');
  });

  test('school "today" rolls over at midnight Philippine time', () {
    expect(SchoolTime.today(DateTime.utc(2026, 11, 18, 15, 59)), DateTime.utc(2026, 11, 18));
    expect(SchoolTime.today(DateTime.utc(2026, 11, 18, 16, 0)), DateTime.utc(2026, 11, 19));
  });
}
