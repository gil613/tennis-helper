import 'courts.dart';
import 'kst.dart';

/// 공고 하나
class Service {
  Service.fromJson(Map<String, dynamic> j, this.court)
    : id = j['id'] as String,
      unit = j['unit'] as String? ?? '',
      name = j['name'] as String? ?? '',
      state = j['state'] as String,
      fee = (j['fee'] as num?)?.toInt();

  final Court court;
  final String id, unit, name, state;
  final int? fee;

  String get url =>
      'https://yeyak.seoul.go.kr/web/reservation/selectReservView.do'
      '?rsv_svc_id=${Uri.encodeQueryComponent(id)}';
}

/// 1자리 = 공고 하나의 한 시간대
class Slot {
  Slot(this.service, this.day, this.start, this.end, this.left)
    : startMin = minutesOf(start),
      endMin = minutesOf(end) {
    final [y, m, d] = splitYmd(day);
    startAt = kst(y, m, d, start);
  }
  final Service service;
  final String day, start, end;
  final int startMin, endMin, left;
  late final DateTime startAt;

  Court get court => service.court;
}

class SlotData {
  SlotData({
    required this.fetchedAt,
    required this.slots,
    required this.covered,
    required this.checkCourts,
  });

  factory SlotData.fromJson(Map<String, dynamic> j, CourtData data) {
    final slots = <Slot>[];
    for (final raw in j['services'] as List) {
      final s = raw as Map<String, dynamic>;
      final court = data.byId[s['court']];
      if (court == null) continue;
      final service = Service.fromJson(s, court);
      for (final e in (s['free'] as Map<String, dynamic>).entries) {
        for (final f in e.value as List) {
          slots.add(
            Slot(service, e.key, f[0] as String, f[1] as String, f[2] as int),
          );
        }
      }
    }
    slots.sort((a, b) {
      var c = a.day.compareTo(b.day);
      if (c == 0) c = a.court.order.compareTo(b.court.order);
      if (c == 0) c = a.startMin.compareTo(b.startMin);
      if (c == 0) c = a.endMin.compareTo(b.endMin);
      if (c == 0) c = _unitNo(a).compareTo(_unitNo(b));
      return c;
    });
    return SlotData(
      fetchedAt: DateTime.parse(j['fetchedAt'] as String),
      slots: slots,
      covered: Set<String>.from(j['covered'] as List),
      checkCourts: Set<String>.from(j['checkCourts'] as List),
    );
  }

  static int _unitNo(Slot s) =>
      int.tryParse(RegExp(r'\d+').stringMatch(s.service.unit) ?? '') ?? 0;

  final DateTime fetchedAt;
  final List<Slot> slots;

  /// 빈자리 데이터가 있는 코트
  final Set<String> covered;

  /// 공고는 마감인데 빈자리 데이터에는 남아 있는 코트
  final Set<String> checkCourts;
}

enum DateMode { weekend, weekday, dow, date }

enum TimeMode { all, day, night, hour }

/// 조회 조건. 알림 조건도 같은 값을 저장한다.
class SlotQuery {
  const SlotQuery({
    this.dateMode = DateMode.weekend,
    this.dows = const {6},
    this.date,
    this.timeMode = TimeMode.all,
    this.hour = 19,
    this.env = allEnv,
    this.districts = const {},
    this.courtIds = const {},
  });

  factory SlotQuery.fromJson(Map<String, dynamic> j) => SlotQuery(
    dateMode: DateMode.values.byName(j['dateMode'] as String),
    dows: (j['dows'] as List).cast<int>().toSet(),
    date: j['date'] as String?,
    timeMode: TimeMode.values.byName(j['timeMode'] as String),
    hour: j['hour'] as int,
    // 예전에 저장한 조건에는 env와 districts가 없다.
    env: const {'실내', '실외'}.contains(j['env']) ? j['env'] as String : allEnv,
    districts: Set<String>.from(j['districts'] as List? ?? const []),
    courtIds: (j['courts'] as List).cast<String>().toSet(),
  );

  static const allEnv = 'all';

  final DateMode dateMode;
  final Set<int> dows;
  final String? date;
  final TimeMode timeMode;
  final int hour;

  /// 'all', '실내', '실외'
  final String env;

  /// 비어 있으면 지역 전체
  final Set<String> districts;

  /// 비어 있으면 코트 전체
  final Set<String> courtIds;

  SlotQuery copyWith({
    DateMode? dateMode,
    Set<int>? dows,
    String? date,
    TimeMode? timeMode,
    int? hour,
    String? env,
    Set<String>? districts,
    Set<String>? courtIds,
  }) => SlotQuery(
    dateMode: dateMode ?? this.dateMode,
    dows: dows ?? this.dows,
    date: date ?? this.date,
    timeMode: timeMode ?? this.timeMode,
    hour: hour ?? this.hour,
    env: env ?? this.env,
    districts: districts ?? this.districts,
    courtIds: courtIds ?? this.courtIds,
  );

  /// 실내외나 지역을 바꾼다. 고른 코트 중 맞지 않게 된 코트는 뺀다.
  SlotQuery withPlace(CourtData data, {String? env, Set<String>? districts}) {
    final next = copyWith(env: env, districts: districts);
    final fits = next.copyWith(courtIds: const {}).courtsIn(data);
    return next.copyWith(
      courtIds: {
        for (final c in fits)
          if (courtIds.contains(c.id)) c.id,
      },
    );
  }

  Map<String, dynamic> toJson() => {
    'dateMode': dateMode.name,
    'dows': dows.toList()..sort(),
    'date': date,
    'timeMode': timeMode.name,
    'hour': hour,
    'env': env,
    'districts': districts.toList()..sort(),
    'courts': courtIds.toList()..sort(),
  };

  bool matchesCourt(Court c) =>
      (env == allEnv || c.env == env) &&
      (districts.isEmpty || districts.contains(c.district)) &&
      (courtIds.isEmpty || courtIds.contains(c.id));

  List<Court> courtsIn(CourtData data) =>
      data.courts.where(matchesCourt).toList();

  bool matches(Slot s, CourtData data) {
    if (!matchesCourt(s.court)) return false;
    final dayOk = switch (dateMode) {
      DateMode.weekend => data.isWeekend(s.day),
      DateMode.weekday => !data.isWeekend(s.day),
      DateMode.dow => dows.contains(dowOf(s.day)),
      DateMode.date => s.day == date,
    };
    if (!dayOk) return false;
    return switch (timeMode) {
      TimeMode.all => true,
      TimeMode.day => s.startMin < 18 * 60,
      TimeMode.night => s.startMin >= 18 * 60,
      TimeMode.hour => s.startMin <= hour * 60 && hour * 60 < s.endMin,
    };
  }

  String get dateText => switch (dateMode) {
    DateMode.weekend => '주말·공휴일',
    DateMode.weekday => '주중',
    DateMode.dow => [
      for (final d in const [1, 2, 3, 4, 5, 6, 0])
        if (dows.contains(d)) dowNames[d],
    ].join('·'),
    DateMode.date => dayLabel(date!),
  };

  String get timeText => switch (timeMode) {
    TimeMode.all => '시간 전체',
    TimeMode.day => '주간',
    TimeMode.night => '야간',
    TimeMode.hour => '$hour시',
  };

  String courtText(CourtData data) {
    final names = [
      for (final c in data.courts)
        if (courtIds.contains(c.id)) c.shortName,
    ];
    if (courtIds.isEmpty) return '코트 전체';
    if (names.isEmpty) return '지금은 없는 코트';
    if (names.length == 1) return names.first;
    return '${names.first} 외 ${names.length - 1}곳';
  }

  String placeText(CourtData data) {
    if (courtIds.isNotEmpty || districts.isEmpty) return courtText(data);
    final names = districts.toList()..sort();
    return names.length <= 2
        ? names.join('·')
        : '${names.first} 외 ${names.length - 1}개 지역';
  }

  String summary(CourtData data) =>
      [dateText, timeText, if (env != allEnv) env, placeText(data)].join(' · ');

  /// 쓰지 않는 값(예: 야간일 때 hour)은 빼고 비교한다.
  bool sameAs(SlotQuery o) =>
      dateMode == o.dateMode &&
      timeMode == o.timeMode &&
      env == o.env &&
      _same(districts, o.districts) &&
      _same(courtIds, o.courtIds) &&
      (dateMode != DateMode.dow || _same(dows, o.dows)) &&
      (dateMode != DateMode.date || date == o.date) &&
      (timeMode != TimeMode.hour || hour == o.hour);

  static bool _same(Set<Object> a, Set<Object> b) =>
      a.length == b.length && a.containsAll(b);
}

/// 조건에 맞고 아직 시작하지 않은 자리
List<Slot> findSlots(
  SlotData slots,
  CourtData data,
  SlotQuery q,
  DateTime now, {
  String state = 'open',
}) => [
  for (final s in slots.slots)
    if (s.service.state == state &&
        s.startAt.isAfter(now) &&
        q.matches(s, data))
      s,
];

int courtCount(Iterable<Slot> slots) =>
    slots.map((s) => s.court.id).toSet().length;

/// 하루·코트 하나의 자리. 시작과 끝이 모두 같은 자리끼리 묶는다.
class CourtDay {
  CourtDay(this.day, this.court);
  final String day;
  final Court court;
  final Map<String, List<Slot>> byTime = {};
}

/// 처음에 펼칠 날짜. 첫 날짜는 항상 펼치고, 카드가 모두 6개 이하인 동안만 이어서 펼친다.
Set<String> firstOpenDays(List<CourtDay> groups) {
  final cards = <String, int>{};
  for (final g in groups) {
    cards.update(g.day, (n) => n + 1, ifAbsent: () => 1);
  }
  final open = <String>{};
  var sum = 0;
  for (final e in cards.entries) {
    sum += e.value;
    if (open.isNotEmpty && sum > 6) break;
    open.add(e.key);
  }
  return open;
}

/// [slots]는 날짜, 코트, 시각 순으로 정렬돼 있어야 한다.
List<CourtDay> groupByCourtDay(List<Slot> slots) {
  final out = <CourtDay>[];
  for (final s in slots) {
    if (out.isEmpty || out.last.day != s.day || out.last.court != s.court) {
      out.add(CourtDay(s.day, s.court));
    }
    out.last.byTime.putIfAbsent(slotLabel(s.start, s.end), () => []).add(s);
  }
  return out;
}
