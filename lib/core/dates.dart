/// Small date helpers (no intl dependency).
library;

const monthsShort = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const monthsLong = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December'
];
const weekdaysShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

DateTime dayStart(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime monthStart(DateTime d) => DateTime(d.year, d.month);
DateTime nextMonthStart(DateTime d) => DateTime(d.year, d.month + 1);
int daysInMonth(DateTime d) => DateTime(d.year, d.month + 1, 0).day;

DateTime fromMs(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);

String two(int n) => n.toString().padLeft(2, '0');

/// "7 Dec"
String dayMonth(DateTime d) => '${d.day} ${monthsShort[d.month - 1]}';

/// "7 Dec 2026"
String fullDate(DateTime d) => '${d.day} ${monthsShort[d.month - 1]} ${d.year}';

/// "4:12 pm"
String timeOfDay(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${two(d.minute)} ${d.hour < 12 ? 'am' : 'pm'}';
}

/// "Today", "Yesterday", or "7 Dec"
String relativeDay(DateTime d, {DateTime? now}) {
  final n = dayStart(now ?? DateTime.now());
  final x = dayStart(d);
  final diff = n.difference(x).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return d.year == n.year ? dayMonth(d) : fullDate(d);
}

/// Adds [months] calendar months, clamping the day.
DateTime addMonths(DateTime d, int months) {
  final y = d.year + ((d.month - 1 + months) ~/ 12);
  final m = (d.month - 1 + months) % 12 + 1;
  final last = DateTime(y, m + 1, 0).day;
  return DateTime(y, m, d.day > last ? last : d.day, d.hour, d.minute);
}
