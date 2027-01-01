import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tennisbot/app.dart';
import 'package:tennisbot/data/app_state.dart';
import 'package:tennisbot/data/server.dart';
import 'package:tennisbot/data/weather.dart';
import 'package:tennisbot/logic/kst.dart';
import 'package:tennisbot/logic/slots.dart';

Map<String, dynamic> _read(String name) =>
    jsonDecode(File('assets/data/$name.json').readAsStringSync())
        as Map<String, dynamic>;

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  var now = kst(2027, 1, 1, '22:50');
  final asked = <String>[];

  Server server(Future<http.Response> Function(String path) answer) {
    asked.clear();
    return Server(
      client: MockClient((r) {
        asked.add('${r.method} ${r.url}');
        return answer(r.url.path);
      }),
    );
  }

  Future<AppState> start(Server s) async {
    final state = AppState(clock: () => now, server: s);
    await state.load();
    return state;
  }

  /// 코트 이름 하나와 빈자리 시각을 바꾼 응답
  Map<String, dynamic> newCourts() {
    final j = _read('courts')..['ok'] = true;
    (j['courts'] as List).first['name'] = '새 이름';
    return j;
  }

  Map<String, dynamic> newSlots([String time = '22:46']) =>
      _read('slots')..['fetchedAt'] = '2027-01-01T$time:00+09:00';

  Server good() => server(
    (path) async => _json(path == '/api/courts' ? newCourts() : newSlots()),
  );
  Server dead() => server((_) => throw http.ClientException('연결 안 됨'));

  setUp(() => now = kst(2027, 1, 1, '22:50'));

  test('성공하면 화면 값을 바꾸고, 다음에는 저장한 응답으로 시작한다', () async {
    final a = await start(good());
    expect(a.courts.courts.first.name, '새 이름');
    expect(a.slotTimeText, '1/1 22:46 기준');
    expect(a.find(const SlotQuery()).length, 121);
    // 빈자리는 새 코트 정보와 이어져 있어야 한다.
    for (final s in a.slots!.slots) {
      expect(identical(s.court, a.courts.byId[s.court.id]), isTrue);
    }
    expect(asked.toSet(), {
      'GET https://yeonnam-tennisbot.vercel.app/api/courts',
      'GET https://yeonnam-tennisbot.vercel.app/api/slots',
    });

    now = kst(2027, 1, 1, '23:30');
    final b = await start(dead());
    expect(b.courts.courts.first.name, '새 이름');
    expect(b.slotTimeText, '1/1 22:46 기준 · 지금과 다를 수 있어');
  });

  final failures = <String, Server Function()>{
    '연결 안 됨': dead,
    '500': () => server((_) async => http.Response('', 500)),
    '깨진 JSON': () => server((_) async => http.Response('{"ok":true,', 200)),
    '형식이 다름': () => server(
      (_) async => _json({
        'ok': true,
        'mode': 'live',
        'courts': [
          {'id': 1},
        ],
        'services': <Object>[],
      }),
    ),
    'not_configured': () => server(
      (path) async => path == '/api/courts'
          ? http.Response('', 500)
          : _json({
              'ok': true,
              'mode': 'not_configured',
              'services': <Object>[],
              'covered': <Object>[],
              'checkCourts': <Object>[],
            }),
    ),
  };
  for (final e in failures.entries) {
    test('${e.key}: 앱에 든 파일을 그대로 보여 준다', () async {
      final s = await start(e.value());
      expect(s.status, LoadState.ready);
      expect(s.slotStatus, LoadState.ready);
      expect(s.refreshing, isFalse);
      expect(s.courts.courts.length, 28);
      expect(s.find(const SlotQuery()).length, 121);
      expect(s.slotTimeText, '1/1 22:36에 저장한 정보야. 지금과 다를 수 있어.');
      expect(await s.refreshSlots(), isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys().where((k) => k.contains('response')), isEmpty);
    });
  }

  test('저장한 응답이 깨졌으면 앱에 든 파일로 시작한다', () async {
    SharedPreferences.setMockInitialValues({
      'tennisbot_v1_response_courts': '{',
      'tennisbot_v1_response_slots': '{"services":3}',
    });
    final s = await start(dead());
    expect(s.courts.courts.length, 28);
    expect(s.find(const SlotQuery()).length, 121);
  });

  test('더 오래된 서버 응답은 쓰지 않는다', () async {
    final times = ['22:46', '22:40'];
    final s = await start(
      server(
        (path) async => path == '/api/courts'
            ? http.Response('', 404)
            : _json(newSlots(times.removeAt(0))),
      ),
    );
    await s.refreshSlots();
    expect(s.slotTimeText, '1/1 22:46 기준');
    now = kst(2027, 1, 1, '22:51');
    final again = await start(dead());
    expect(again.slotTimeText, '1/1 22:46 기준');
  });

  test('다시 앞으로 나왔을 때 10분보다 오래된 것만 새로 받는다', () async {
    final s = await start(good());
    asked.clear();
    s.refreshSlotsIfOld();
    expect(s.refreshing, isFalse);
    now = kst(2027, 1, 1, '22:57');
    s.refreshSlotsIfOld();
    expect(s.refreshing, isTrue);
    await s.refreshSlots(); // 이미 받는 중인 요청을 같이 기다린다.
    expect(asked.length, 1);
  });

  test('코트 정보가 바뀌어도 조건과 알림은 남는다', () async {
    final s = await start(dead());
    const q = SlotQuery(courtIds: {'gyenam'});
    s.setQuery(q);
    expect(s.saveAlert(q), isNull);
    final j = newCourts();
    (j['courts'] as List).removeAt(0);
    final after = await start(
      server(
        (path) async =>
            path == '/api/courts' ? _json(j) : http.Response('', 500),
      ),
    );
    after.setQuery(q);
    expect(after.courts.byId['gyenam'], isNull);
    expect(after.alerts.single.query.courtIds, {'gyenam'});
    expect(after.find(after.query), isEmpty);
    expect(after.query.courtText(after.courts), '지금은 없는 코트');
  });

  group('오래된 빈자리를 받으면', () {
    /// 22:36 데이터를 보이는 상태에서 시작한다. 답은 [answer]가 정한다.
    Future<AppState> begin(
      WidgetTester tester,
      Future<http.Response> Function() answer,
    ) async {
      var ready = false;
      final s = server(
        (_) async => ready ? await answer() : http.Response('', 404),
      );
      final state = (await tester.runAsync(() => start(s)))!;
      ready = true;
      asked.clear();
      now = kst(2027, 1, 1, '22:55');
      return state;
    }

    const wait = Duration(seconds: 20);
    http.Response old() => _json(newSlots('22:36'));

    testWidgets('20초 뒤 다시 받고, 새 데이터가 오면 멈춘다', (tester) async {
      final s = await begin(
        tester,
        () async => asked.length < 2 ? old() : _json(newSlots('22:54')),
      );
      expect(await s.refreshSlots(), isTrue);
      expect(s.refreshing, isTrue);
      await tester.pump(const Duration(seconds: 19));
      expect(asked.length, 1);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(asked.length, 2);
      expect(s.refreshing, isFalse);
      expect(s.slotTimeText, '1/1 22:54 기준');
      await tester.pump(wait * 10);
      expect(asked.length, 2);
    });

    testWidgets('계속 오래됐으면 6번 다시 받고 멈춘다', (tester) async {
      final s = await begin(tester, () async => old());
      await s.refreshSlots();
      for (var i = 0; i < 10; i++) {
        await tester.pump(wait);
        await tester.pump();
      }
      expect(asked.length, 1 + 6);
      expect(s.refreshing, isFalse);
      now = kst(2027, 1, 1, '23:10');
      expect(s.slotTimeText, '1/1 22:36 기준 · 지금과 다를 수 있어');
    });

    testWidgets('연결에 실패하면 반복하지 않는다', (tester) async {
      final s = await begin(tester, () => throw http.ClientException('끊김'));
      expect(await s.refreshSlots(), isFalse);
      expect(s.refreshing, isFalse);
      await tester.pump(wait * 10);
      expect(asked.length, 1);
    });

    testWidgets('앱이 뒤로 가면 멈추고, 돌아오면 다시 시작한다', (tester) async {
      final s = await begin(tester, () async => old());
      final weather = WeatherController(
        client: MockClient((_) async => http.Response('', 500)),
      );
      await tester.pumpWidget(TennisApp(state: s, weather: weather));
      await s.refreshSlots();
      void life(List<AppLifecycleState> states) =>
          states.forEach(tester.binding.handleAppLifecycleStateChanged);
      life([AppLifecycleState.inactive, AppLifecycleState.hidden]);
      expect(s.refreshing, isFalse);
      await tester.pump(wait * 10);
      expect(asked.length, 1);

      life([AppLifecycleState.inactive, AppLifecycleState.resumed]);
      await tester.pump();
      expect(asked.length, 2);
      await tester.pump(wait);
      await tester.pump();
      expect(asked.length, 3);
      s.pauseRefresh();
    });
  });

  test('env와 districts 없이 저장된 알림 조건이 사라지지 않는다', () async {
    SharedPreferences.setMockInitialValues({
      'tennisbot_v1_alerts': jsonEncode([
        {
          'id': 'old',
          'enabled': false,
          'query': {
            'dateMode': 'weekday',
            'dows': [6],
            'date': null,
            'timeMode': 'night',
            'hour': 19,
            'courts': ['gyenam'],
          },
        },
      ]),
    });
    final a = (await start(dead())).alerts.single;
    expect((a.id, a.enabled), ('old', false));
    expect(
      a.query.sameAs(
        const SlotQuery(
          dateMode: DateMode.weekday,
          timeMode: TimeMode.night,
          courtIds: {'gyenam'},
        ),
      ),
      isTrue,
    );
  });
}
