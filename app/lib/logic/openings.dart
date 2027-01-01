import 'courts.dart';
import 'kst.dart';

typedef OpenWindow = ({DateTime open, DateTime? close});

/// site/court-logic.js의 openWindow()를 옮긴 것.
OpenWindow? openWindow(Schedule? sc, String day, CourtData data) {
  if (sc == null || (sc.onlyWeekend && !data.isWeekend(day))) return null;
  final [y, m, d] = splitYmd(day);
  DateTime at(int month, int dd) => dd == Schedule.lastDay
      ? kst(y, month + 1, 0, sc.time)
      : kst(y, month, dd, sc.time);
  switch (sc.type) {
    case 'monthly':
      var open = at(m + sc.monthOffset, sc.day);
      if (sc.shiftSunday && dowOf(ymdOf(open)) == 0) {
        open = open.add(const Duration(days: 1));
      }
      final close = sc.closeMonthEnd
          ? kst(
              y,
              m + sc.monthOffset + 1,
              1,
            ).subtract(const Duration(minutes: 1))
          : null;
      return (open: open, close: close);
    case 'halfMonthly':
      final h = d <= 15 ? sc.first! : sc.second!;
      return (open: at(m + h.monthOffset, h.day), close: null);
    case 'daysBefore':
      return (open: kst(y, m, d - sc.days, sc.time), close: null);
    case 'weekly':
      final sinceMonday = (dowOf(day) + 6) % 7;
      final weeks = data.isWeekend(day) ? sc.weekendWeeks : sc.weekdayWeeks;
      final shift = (sc.openDow + 6) % 7;
      return (
        open: kst(y, m, d - sinceMonday - (weeks - 1) * 7 + shift, sc.time),
        close: null,
      );
  }
  return null;
}

/// 오늘부터 70일 뒤까지의 이용일을 보고, 지금보다 뒤인 가장 빠른 접수 시작을 찾는다.
DateTime? nextOpening(Court court, CourtData data, DateTime now) {
  if (court.schedule == null) return null;
  final today = ymdOf(now);
  DateTime? best;
  for (var i = 0; i <= 70; i++) {
    final day = addDays(today, i);
    final open = openWindow(court.schedule, day, data)?.open;
    if (open == null || !open.isAfter(now)) continue;
    final [y, m, d] = splitYmd(day);
    if (open.isAfter(kst(y, m, d))) continue; // 이용일보다 늦은 접수는 잘못된 계산
    if (best == null || open.isBefore(best)) best = open;
  }
  return best;
}

/// 같은 시각에 접수가 열리는 코트 묶음
class Opening {
  Opening(this.at, this.courts);
  final DateTime at;
  final List<Court> courts;

  bool get allGuess => courts.every((c) => !c.schedule!.confirmed);

  /// 모두 추정이면 이름에는 붙이지 않고 줄에 한 번만 붙인다.
  String get names => courts
      .map(
        (c) => !allGuess && !c.schedule!.confirmed
            ? '${c.shortName}(추정)'
            : c.shortName,
      )
      .join(', ');

  String get when => '${dayLabel(ymdOf(at))} ${timeLabel(at)}';
}

/// 매일 접수하는 코트를 뺀 다가오는 접수. 빠른 순서.
List<Opening> upcomingOpenings(CourtData data, DateTime now) {
  final map = <DateTime, List<Court>>{};
  for (final c in data.courts) {
    if (c.schedule == null || c.schedule!.isDaily) continue;
    final at = nextOpening(c, data, now);
    if (at != null) map.putIfAbsent(at, () => []).add(c);
  }
  return [for (final e in map.entries) Opening(e.key, e.value)]
    ..sort((a, b) => a.at.compareTo(b.at));
}

List<Court> dailyCourts(CourtData data) =>
    data.courts.where((c) => c.schedule?.isDaily ?? false).toList();
