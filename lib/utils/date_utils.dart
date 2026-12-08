/// 날짜/시간 관련 공용 함수
library;

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

bool isSameDate(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

const List<String> weekdayLabels = ['월', '화', '수', '목', '금', '토', '일'];

/// DateTime.weekday(1~7) → '월' ~ '일'
String weekdayLabel(int weekday) => weekdayLabels[weekday - 1];

/// 570 → '09:30', 1440 → '24:00'
String formatMinute(int minute) {
  final h = minute ~/ 60;
  final m = minute % 60;
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
}

String formatTimeRange(int start, int end) =>
    '${formatMinute(start)} - ${formatMinute(end)}';

/// 90 → '1시간 30분', 60 → '1시간', 40 → '40분'
String formatDuration(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m분';
  if (m == 0) return '$h시간';
  return '$h시간 $m분';
}

/// '12월 8일 (화)'
String formatDateShort(DateTime d) =>
    '${d.month}월 ${d.day}일 (${weekdayLabel(d.weekday)})';

/// '2026년 12월 8일 (화)'
String formatDateLong(DateTime d) =>
    '${d.year}년 ${d.month}월 ${d.day}일 (${weekdayLabel(d.weekday)})';

/// '2026.12.08'
String formatDateDot(DateTime d) =>
    '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

/// 오늘/내일 등 상대 날짜 표현
String formatRelativeDate(DateTime d, {DateTime? now}) {
  final today = dateOnly(now ?? DateTime.now());
  final diff = dateOnly(d).difference(today).inDays;
  if (diff == 0) return '오늘';
  if (diff == 1) return '내일';
  if (diff == 2) return '모레';
  return formatDateShort(d);
}

/// 해당 주의 월요일
DateTime mondayOf(DateTime d) =>
    dateOnly(d).subtract(Duration(days: d.weekday - 1));
