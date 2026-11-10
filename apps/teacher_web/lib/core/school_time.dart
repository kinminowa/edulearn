/// The school's clock (Philippines, UTC+8, no daylight saving time).
///
/// Due dates are chosen and shown in school time regardless of the teacher's
/// device settings, and stored in UTC. The server uses the same zone
/// (`Asia/Manila`) for school days.
abstract final class SchoolTime {
  static const offset = Duration(hours: 8);
  static const label = 'Philippine time';

  /// The school wall-clock reading of [instant], as a UTC-tagged value whose
  /// fields (year, month, day, hour, minute) are the school's local reading.
  static DateTime wallClock(DateTime instant) => instant.toUtc().add(offset);

  /// The UTC instant for a school wall-clock date and time.
  static DateTime toUtc(int year, int month, int day, int hour, int minute) =>
      DateTime.utc(year, month, day, hour, minute).subtract(offset);

  /// Today's date at the school.
  static DateTime today([DateTime? now]) {
    final w = wallClock(now ?? DateTime.now());
    return DateTime.utc(w.year, w.month, w.day);
  }

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  /// e.g. "Tue, 18 Nov 2026".
  static String formatDate(DateTime instant) {
    final w = wallClock(instant);
    return '${_days[w.weekday - 1]}, ${w.day} ${_months[w.month - 1]} ${w.year}';
  }

  /// e.g. "11:59 PM".
  static String formatTime(DateTime instant) {
    final w = wallClock(instant);
    final h = w.hour % 12 == 0 ? 12 : w.hour % 12;
    return '$h:${w.minute.toString().padLeft(2, '0')} ${w.hour < 12 ? 'AM' : 'PM'}';
  }
}
