import 'kst.dart';

/// 정기 접수 규칙. 뜻은 site/courts-data.js의 schedule과 같다.
class Schedule {
  Schedule.fromJson(Map<String, dynamic> j)
    : type = j['type'] as String,
      time = j['time'] as String,
      monthOffset = j['monthOffset'] as int? ?? 0,
      day = _day(j['day']),
      first = _half(j['first']),
      second = _half(j['second']),
      days = j['days'] as int? ?? 0,
      openDow = j['openDow'] as int? ?? 0,
      weekdayWeeks = j['weekdayWeeks'] as int? ?? 1,
      weekendWeeks = j['weekendWeeks'] as int? ?? 1,
      shiftSunday = j['shiftSunday'] == true,
      onlyWeekend = j['onlyWeekend'] == true,
      closeMonthEnd = j['closeMonthEnd'] == true,
      confirmed = j['confirmed'] == true,
      source = j['source'] as String? ?? '';

  /// 말일을 뜻하는 값 ("last")
  static const lastDay = -1;

  final String type, time, source;
  final int monthOffset, day, days, openDow, weekdayWeeks, weekendWeeks;
  final ({int monthOffset, int day})? first, second;
  final bool shiftSunday, onlyWeekend, closeMonthEnd, confirmed;

  bool get isDaily => type == 'daysBefore';

  static int _day(Object? v) => v == 'last' ? lastDay : (v as int? ?? 1);
  static ({int monthOffset, int day})? _half(Object? v) {
    if (v is! Map) return null;
    return (monthOffset: v['monthOffset'] as int, day: _day(v['day']));
  }
}

class Court {
  Court.fromJson(Map<String, dynamic> j, this.order)
    : id = j['id'] as String,
      name = j['name'] as String,
      district = j['district'] as String,
      env = j['env'] as String,
      surfaces = List<String>.from(j['surfaces'] as List),
      note = j['note'] as String? ?? '',
      bookingUrl = j['bookingUrl'] as String,
      schedule = j['schedule'] == null
          ? null
          : Schedule.fromJson(j['schedule'] as Map<String, dynamic>);

  final int order;
  final String id, name, district, env, note, bookingUrl;
  final List<String> surfaces;
  final Schedule? schedule;

  String get cleanName => name.replaceAll(RegExp(r'\(.*?\)'), '').trim();

  /// 좁은 자리에 쓰는 이름. "목동테니스장 실내 (4~6번)" → "목동 실내"
  String get shortName =>
      cleanName.replaceAll('테니스장', '').replaceAll(RegExp(r'\s+'), ' ').trim();

  String get meta => '$district · $env · ${surfaces.join('·')}';

  /// 예약 사이트를 몰라서 네이버 지도 검색을 대신 넣어 둔 코트
  bool get bookingIsMap => bookingUrl.startsWith('https://map.naver.com/');

  /// site/app.js의 getNaverMapUrl()과 같은 방식
  String get mapUrl {
    if (bookingIsMap) return bookingUrl;
    final query = cleanName.contains('테니스')
        ? '서울 $cleanName'
        : '서울 $cleanName 테니스장';
    return 'https://map.naver.com/p/search/${Uri.encodeComponent(query)}';
  }
}

class CourtData {
  CourtData.fromJson(Map<String, dynamic> j)
    : courts = [
        for (final (i, c) in (j['courts'] as List).indexed)
          Court.fromJson(c as Map<String, dynamic>, i),
      ],
      holidays = (j['holidays'] as List).cast<String>().toSet();

  final List<Court> courts;
  final Set<String> holidays;
  late final Map<String, Court> byId = {for (final c in courts) c.id: c};

  /// 토·일과 공휴일
  bool isWeekend(String day) =>
      holidays.contains(day) || const [0, 6].contains(dowOf(day));
}
