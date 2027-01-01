/// 한국 시간(UTC+9) 도우미. 기기의 시간대 설정에 기대지 않는다.
library;

const _offset = Duration(hours: 9);

/// 한국 시간으로 적은 날짜와 시각을 실제 시각(UTC)으로 바꾼다.
/// 월과 일이 범위를 넘으면 자동으로 넘어간다.
DateTime kst(int y, int m, int d, [String time = '00:00']) {
  final min = minutesOf(time);
  return DateTime.utc(y, m, d, 0, min).subtract(_offset);
}

/// 한국 시각을 year·month·day·hour·minute로 읽을 수 있는 값.
DateTime wallOf(DateTime t) => t.toUtc().add(_offset);

int minutesOf(String hhmm) {
  final p = hhmm.split(':');
  return int.parse(p[0]) * 60 + int.parse(p[1]);
}

String pad2(int n) => n.toString().padLeft(2, '0');
String ymd(int y, int m, int d) => '$y-${pad2(m)}-${pad2(d)}';

String ymdOf(DateTime t) {
  final w = wallOf(t);
  return ymd(w.year, w.month, w.day);
}

List<int> splitYmd(String s) => s.split('-').map(int.parse).toList();

/// 0=일요일 … 6=토요일
int dowOf(String day) {
  final [y, m, d] = splitYmd(day);
  return DateTime.utc(y, m, d).weekday % 7;
}

String addDays(String day, int n) {
  final [y, m, d] = splitYmd(day);
  final t = DateTime.utc(y, m, d + n);
  return ymd(t.year, t.month, t.day);
}

const dowNames = ['일', '월', '화', '수', '목', '금', '토'];

/// 1/5(화)
String dayLabel(String day) {
  final [_, m, d] = splitYmd(day);
  return '$m/$d(${dowNames[dowOf(day)]})';
}

String timeLabel(DateTime t) {
  final w = wallOf(t);
  return '${pad2(w.hour)}:${pad2(w.minute)}';
}

/// 18:00, 20:00 → 18~20시. 분이 있으면 18:30~20:30
String slotLabel(String start, String end) {
  final a = minutesOf(start), b = minutesOf(end);
  return a % 60 == 0 && b % 60 == 0 ? '${a ~/ 60}~${b ~/ 60}시' : '$start~$end';
}

String remainLabel(Duration d) {
  if (d.inMinutes < 1) return '곧 열려';
  if (d.inDays > 0) return '${d.inDays}일 ${d.inHours % 24}시간';
  if (d.inHours > 0) return '${d.inHours}시간 ${d.inMinutes % 60}분';
  return '${d.inMinutes}분';
}
