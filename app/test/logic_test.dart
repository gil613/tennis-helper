import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tennisbot/logic/courts.dart';
import 'package:tennisbot/logic/kst.dart';
import 'package:tennisbot/logic/openings.dart';
import 'package:tennisbot/logic/slots.dart';

Object? readJson(String path) => jsonDecode(File(path).readAsStringSync());

void main() {
  final data = CourtData.fromJson(
    readJson('assets/data/courts.json') as Map<String, dynamic>,
  );
  final slots = SlotData.fromJson(
    readJson('assets/data/slots.json') as Map<String, dynamic>,
    data,
  );
  final now = kst(2027, 1, 1, '22:36');
  List<Slot> find(SlotQuery q) => findSlots(slots, data, q, now);

  test('접수 시작 계산이 정답 2,047줄과 같다', () {
    final rows = readJson('test/fixtures/openings_expected.json') as List;
    expect(rows.length, 2047);
    final wrong = <String>[];
    for (final r in rows) {
      final [id, day, want] = r as List;
      final open = openWindow(
        data.byId[id]!.schedule,
        day as String,
        data,
      )?.open;
      final got = open == null ? null : '${ymdOf(open)}T${timeLabel(open)}';
      if (got != want) wrong.add('$id $day 정답 $want 계산 $got');
    }
    expect(wrong, isEmpty);
  });

  test('예약 가능한 자리 수가 기준과 같다', () {
    (int, int) count(DateMode d, TimeMode t) {
      final r = find(SlotQuery(dateMode: d, timeMode: t));
      return (r.length, courtCount(r));
    }

    expect(count(DateMode.weekend, TimeMode.day), (50, 8));
    expect(count(DateMode.weekend, TimeMode.night), (71, 7));
    expect(count(DateMode.weekday, TimeMode.day), (2133, 16));
    expect(count(DateMode.weekday, TimeMode.night), (304, 10));
    final all = find(
      const SlotQuery(dateMode: DateMode.dow, dows: {0, 1, 2, 3, 4, 5, 6}),
    );
    expect(all.length, 2558);
  });

  test('2027-01-03 야간은 23자리 6곳이다', () {
    final r = find(
      const SlotQuery(
        dateMode: DateMode.date,
        date: '2027-01-03',
        timeMode: TimeMode.night,
      ),
    );
    expect(r.length, 23);
    final got = {
      for (final g in groupByCourtDay(r))
        g.court.id: [for (final s in g.byTime.values) s.first.start],
    };
    expect(got, {
      'ttukseom': ['18:00', '20:00'],
      'nanji': ['18:00', '20:00'],
      'gajwa': ['18:00', '19:00', '20:00', '21:00'],
      'worldcup': ['18:00', '19:00', '20:00'],
      'hannam': ['18:00', '20:00', '21:00'],
      'seonam': ['19:00', '21:00'],
    });
  });

  test('2027-01-09 14시는 0자리다', () {
    final r = find(
      const SlotQuery(
        dateMode: DateMode.date,
        date: '2027-01-09',
        timeMode: TimeMode.hour,
        hour: 14,
      ),
    );
    expect(r, isEmpty);
  });

  test('이미 시작한 자리는 뺀다', () {
    const q = SlotQuery(dateMode: DateMode.date, date: '2027-01-03');
    final r = findSlots(slots, data, q, kst(2027, 1, 3, '20:00'));
    expect(r, isNotEmpty);
    expect(r.every((s) => s.startMin > 20 * 60), isTrue);
  });

  test('다가오는 접수 순서', () {
    final list = upcomingOpenings(data, kst(2027, 1, 1, '22:28'));
    String key(Opening o) =>
        '${ymdOf(o.at)} ${timeLabel(o.at)} ${o.courts.map((c) => c.id).join(',')}';
    expect(list.take(3).map(key), [
      '2027-01-05 10:00 uos',
      '2027-01-10 09:00 hyeonjeo,gajwa',
      '2027-01-10 10:00 jangchung',
    ]);
    expect(list.take(3).map((o) => o.allGuess), [false, false, false]);
    expect(dailyCourts(data).length, 6);
    expect(
      remainLabel(list.first.at.difference(kst(2027, 1, 1, '22:28'))),
      '3일 11시간',
    );
  });

  test('빈자리 정보 없는 9곳과 확인이 필요한 코트는 서버 값으로 나온다', () {
    expect([
      for (final c in data.courts)
        if (!slots.covered.contains(c.id)) c.id,
    ], hasLength(9));
    expect(slots.checkCourts, {'children-park'});
  });

  test('시간 버튼 문구', () {
    expect(slotLabel('18:00', '20:00'), '18~20시');
    expect(slotLabel('09:00', '10:00'), '9~10시');
    expect(slotLabel('18:30', '20:30'), '18:30~20:30');
    expect(slotLabel('18:00', '19:30'), '18:00~19:30');
  });

  test('시작이 같아도 끝이 다르면 따로 묶는다', () {
    final mixed = SlotData.fromJson({
      'fetchedAt': '2027-01-01T22:36:02+09:00',
      'covered': ['gajwa'],
      'checkCourts': <String>[],
      'services': [
        for (final (id, end) in [
          ('a', '20:00'),
          ('b', '19:00'),
          ('c', '20:00'),
        ])
          {
            'id': id,
            'court': 'gajwa',
            'state': 'open',
            'free': {
              '2027-01-03': [
                ['18:00', end, 1],
              ],
            },
          },
      ],
    }, data);
    final day = groupByCourtDay(mixed.slots).single;
    expect(day.byTime.map((k, v) => MapEntry(k, v.length)), {
      '18~19시': 1,
      '18~20시': 2,
    });
  });

  test('없어진 코트를 고른 조건도 오류 없이 보인다', () {
    const q = SlotQuery(courtIds: {'gone'});
    expect(q.summary(data), '주말·공휴일 · 시간 전체 · 지금은 없는 코트');
    expect(find(q), isEmpty);
  });

  final cases = readJson('test/fixtures/filter_cases.json') as Map;
  for (final c in cases['cases'] as List) {
    test('필터 정답: ${c['name']}', () {
      final at = DateTime.parse(cases['now'] as String);
      final q = SlotQuery.fromJson(c['query'] as Map<String, dynamic>);
      final open = findSlots(slots, data, q, at);
      final days = groupByCourtDay(open);
      expect(
        {
          'text': q.summary(data),
          'slots': open.length,
          'courts': courtCount(open),
          'courtDays': days.length,
          'days': {for (final d in days) d.day}.length,
          'paused': findSlots(slots, data, q, at, state: 'paused').length,
        },
        {
          for (final k in [
            'text',
            'slots',
            'courts',
            'courtDays',
            'days',
            'paused',
          ])
            k: c[k],
        },
      );
    });
  }

  test('env와 districts가 없는 옛 조건도 읽는다', () {
    final q = SlotQuery.fromJson({
      'dateMode': 'weekend',
      'dows': [6],
      'date': null,
      'timeMode': 'all',
      'hour': 19,
      'courts': ['hannam'],
    });
    expect(q.sameAs(const SlotQuery(courtIds: {'hannam'})), isTrue);
    expect(q.toJson()['env'], 'all');
    expect(q.toJson()['districts'], isEmpty);
  });

  test('실내외나 지역을 바꾸면 맞지 않는 코트만 빠진다', () {
    const q = SlotQuery(districts: {'마포구'}, courtIds: {'worldcup', 'nanji'});
    final indoor = q.withPlace(data, env: '실내');
    expect(indoor.courtIds, isEmpty);
    expect(indoor.districts, {'마포구'});
    final two = const SlotQuery(courtIds: {'worldcup', 'hannam'})
        .withPlace(data, districts: {'용산구'});
    expect(two.courtIds, {'hannam'});
    expect(q.sameAs(q.copyWith(env: '실외')), isFalse);
    expect(q.sameAs(q.copyWith(districts: {})), isFalse);
  });

  test('처음에는 첫 날짜와, 카드가 모두 6개 이하인 날짜까지만 펼친다', () {
    List<CourtDay> days(List<int> counts) => [
      for (final (i, n) in counts.indexed)
        for (var k = 0; k < n; k++)
          CourtDay('2027-01-0${i + 1}', data.courts[k]),
    ];
    expect(firstOpenDays(days([9, 1])).length, 1);
    expect(firstOpenDays(days([2, 3, 1, 1])).length, 3);
    expect(firstOpenDays(days([2, 5, 1])).length, 1);
    expect(firstOpenDays([]), isEmpty);
  });

  test('알림 조건은 저장했다가 그대로 읽는다', () {
    const q = SlotQuery(
      dateMode: DateMode.dow,
      dows: {1, 3},
      timeMode: TimeMode.hour,
      hour: 20,
      courtIds: {'gajwa'},
    );
    final back = SlotQuery.fromJson(
      jsonDecode(jsonEncode(q.toJson())) as Map<String, dynamic>,
    );
    expect(back.sameAs(q), isTrue);
    expect(back.summary(data), '월·수 · 20시 · 가좌');
  });
}
