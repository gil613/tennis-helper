import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tennisbot/app.dart';
import 'package:tennisbot/data/app_state.dart';
import 'package:tennisbot/data/server.dart';
import 'package:tennisbot/data/weather.dart';
import 'package:tennisbot/logic/kst.dart';
import 'package:tennisbot/logic/slots.dart';
import 'package:tennisbot/router.dart';
import 'package:tennisbot/screens/court_cards.dart';
import 'package:tennisbot/ui/widgets.dart';

import 'helper.dart' show words, weatherResponse;

/// 화면 사진을 남길 폴더: flutter test --dart-define=SHOTS=폴더
const _shots = String.fromEnvironment('SHOTS');
final _now = kst(2027, 1, 1, '22:36');

/// 실제 날씨 서버를 부르지 않게 가짜 응답을 쓴다.
http.Client _weather({bool fail = false}) =>
    MockClient((_) async => fail ? _bad : weatherResponse());

/// 서버가 없는 상태. 앱에 든 파일로 보여야 한다.
Server _noServer() =>
    Server(client: MockClient((_) async => http.Response('', 404)));

late AppState _state;

Future<void> _start(
  WidgetTester tester, {
  double width = 360,
  double height = 780,
  bool failWeather = false,
  double textScale = 1,
  Server? server,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = Size(width, height);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  _state = AppState(clock: () => _now, server: server ?? _noServer());
  final weather = WeatherController(
    client: _weather(fail: failWeather),
    clock: () => _now,
  );
  await tester.runAsync(() => Future.wait([_state.load(), weather.load()]));
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('shot'),
      child: TennisApp(state: _state, weather: weather),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _shot(WidgetTester tester, String name) async {
  if (_shots.isEmpty) return;
  final box = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('shot')),
  );
  await tester.runAsync(() async {
    final image = await box.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_shots/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
  });
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  if (f.hitTestable().evaluate().isEmpty) {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
  }
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder _nav(String label) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

/// 입력 창 아래에 고정된 단추
Finder _save(String label) => find.descendant(
  of: find.byType(SheetLayout),
  matching: find.widgetWithText(FilledButton, label),
);

/// 아래 탭 바로 위에 고정된 단추
Finder _pinned(String label) => find.widgetWithText(BottomButton, label);

final _bad = http.Response('', 500);

void main() {
  setUpAll(() async {
    Future<void> font(String family, List<String> files) {
      final loader = FontLoader(family);
      for (final f in files) {
        loader.addFont(rootBundle.load(f));
      }
      return loader.load();
    }

    await font('Pretendard', [
      for (final w in ['Regular', 'SemiBold', 'Bold'])
        'assets/fonts/Pretendard-$w.subset.ttf',
    ]);
    await font('MaterialIcons', ['fonts/MaterialIcons-Regular.otf']);
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // 글자가 넘치면 Flutter가 오류를 내서 이 테스트가 실패한다.
  for (final (width, scale) in [
    (360.0, 1.0),
    (390.0, 1.0),
    (430.0, 1.0),
    (360.0, 1.3),
  ]) {
    final tag = '${width.toInt()}-$scale';
    testWidgets('네 탭이 폭 $width, 글자 $scale배에서 넘치지 않는다', (tester) async {
      await _start(tester, width: width, textScale: scale);
      expect(find.text('22:36'), findsOneWidget);
      expect(find.textContaining('3일 11시간'), findsOneWidget);
      await _shot(tester, 'home-$tag');
      await tester.drag(find.byType(ListView).first, const Offset(0, -600));
      await tester.pumpAndSettle();
      await _shot(tester, 'home-bottom-$tag');

      await _tap(tester, _nav('코트'));
      expect(find.text('121자리 · 11곳'), findsOneWidget);
      await _shot(tester, 'finder-$tag');
      for (var i = 0; i < 12; i++) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -700));
        await tester.pumpAndSettle();
      }
      await _shot(tester, 'finder-bottom-$tag');
      // 보기 전환 단추는 목록 맨 위에 있다.
      tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byType(ListView).last,
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position
          .jumpTo(0);
      await tester.pumpAndSettle();
      await _tap(tester, find.text('코트별'));
      await _shot(tester, 'list-$tag');
      for (var i = 0; i < 12; i++) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -700));
        await tester.pumpAndSettle();
      }
      await _shot(tester, 'list-bottom-$tag');

      await _tap(tester, _nav('일정'));
      await _shot(tester, 'schedule-$tag');
      await _tap(tester, find.text('양도·취소표'));
      await _shot(tester, 'notices-$tag');
      await _tap(tester, _nav('전적'));
      await _shot(tester, 'matches-$tag');
    });
  }

  testWidgets('넓은 화면은 가운데 560만 쓴다', (tester) async {
    await _start(tester, width: 1200);
    expect(tester.getSize(find.byType(ListView).first).width, 560);
    expect(tester.getTopLeft(find.byType(ListView).first).dx, 320);
    await _shot(tester, 'home-wide');
  });

  testWidgets('날씨를 못 받으면 다시 시도 버튼이 나온다', (tester) async {
    await _start(tester, failWeather: true);
    expect(words('날씨를 못 불러왔어. 다시 눌러 줘.'), findsOneWidget);
    expect(find.text('다시 시도'), findsOneWidget);
    await _shot(tester, 'home-no-weather');
  });

  testWidgets('홈에서 일정을 누르면 일정 탭에서 그 일정이 열린다', (tester) async {
    await _start(tester);
    await _tap(tester, find.text('(예시) 단식 연습'));
    expect(find.text('일정 삭제'), findsOneWidget);
    await _shot(tester, 'event-detail');
    await _tap(tester, find.text('참석').last);
    expect(words('참석 명단에 적을 이름을 알려 줘'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '가나다');
    await _tap(tester, find.text('이 이름으로 투표하기'));
    expect(_state.eventById('sample-e2')!.statusOf('가나다'), '참석');

    // 이름을 바꾸면 투표도 따라간다.
    _state.setMyName('라마바');
    expect(_state.eventById('sample-e2')!.statusOf('라마바'), '참석');
    expect(_state.eventById('sample-e2')!.statusOf('가나다'), isNull);
    await tester.pumpAndSettle();
  });

  testWidgets('조건을 바꾸고 알림 조건으로 저장한다', (tester) async {
    await _start(tester);
    await _tap(tester, _nav('코트'));
    await _tap(tester, find.text('야간'));
    expect(find.text('71자리 · 7곳'), findsOneWidget);
    await _tap(tester, find.text('조건 저장'));
    expect(words('조건을 저장했어. 알림은 아직 안 와. 준비 중이야.'), findsOneWidget);
    await _tap(tester, find.text('조건 저장'));
    expect(words('이미 저장한 조건이야. 날짜나 시간을 바꿔 줘.'), findsOneWidget);
    expect(find.text('내 조건 보기'), findsNothing);
    expect(_state.alerts.length, 1);

    await _tap(tester, find.text('시간 선택'));
    await _shot(tester, 'hour-sheet');
    await _tap(tester, find.text('20시'));
    await _tap(tester, find.text('코트 전체'));
    await _shot(tester, 'court-sheet');
    await _tap(tester, find.text('가좌'));
    await _tap(tester, find.text('이 코트로 정하기'));
    expect(_state.query.summary(_state.courts), '주말·공휴일 · 20시 · 가좌');
    await _tap(tester, find.text('날짜 선택'));
    await _shot(tester, 'calendar');
  });

  testWidgets('새로고침은 도는 표시를 보이고 실패하면 짧게 알린다', (tester) async {
    Completer<http.Response>? wait;
    await _start(
      tester,
      server: Server(
        client: MockClient((_) async => await wait?.future ?? _bad),
      ),
    );
    await _tap(tester, _nav('코트'));
    expect(words(RegExp(r'1/1 22:36에 저장한 정보야')), findsOneWidget);
    wait = Completer();
    await tester.tap(find.text('새로고침'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('121자리 · 11곳'), findsOneWidget);
    wait.complete(_bad);
    await tester.pumpAndSettle();
    expect(words('새 빈자리를 못 받았어. 잠시 뒤에 새로고침을 눌러 줘.'), findsOneWidget);
    expect(find.text('121자리 · 11곳'), findsOneWidget);
  });

  testWidgets('지역 창은 360x740에서 스크롤 없이 15개 지역을 보여 준다', (tester) async {
    await _start(tester, height: 740);
    await _tap(tester, _nav('코트'));
    await _tap(tester, find.text('지역 전체'));
    await _shot(tester, 'district-sheet');
    final scroll = tester.state<ScrollableState>(
      find
          .ancestor(of: find.text('마포구'), matching: find.byType(Scrollable))
          .first,
    );
    expect(scroll.position.maxScrollExtent, 0);
    expect(find.text('53자리 · 3곳'), findsOneWidget);
    expect(find.text('빈자리 정보 없음'), findsWidgets);
    await _tap(tester, find.text('마포구'));
    await _tap(tester, find.text('이 지역으로 정하기'));
    expect(find.text('53자리 · 3곳'), findsOneWidget);
    await _shot(tester, 'district-result');

    // 지역은 남고, 맞는 코트가 없으면 이유가 나온다.
    await _tap(tester, find.text('실내'));
    expect(words(RegExp(r'조건에 맞는 코트가 없어\. 지역이나')), findsOneWidget);
    await _shot(tester, 'no-court');
    expect(find.text('조건 저장').hitTestable(), findsNothing);
    expect(_state.alertProblem(_state.query), '조건에 맞는 코트가 없어서 저장하지 않았어.');
    await _tap(tester, find.text('실내외 전체'));
    await _tap(tester, find.text('마포구'));
    await _tap(tester, find.text('마포구').last);
    await _tap(tester, find.text('송파구'));
    await _tap(tester, find.text('이 지역으로 정하기'));
    expect(words(RegExp(r'이 코트는 빈자리 정보가 없어\.')), findsOneWidget);
    expect(find.text('조건 저장').hitTestable(), findsNothing);
    expect(
      _state.alertProblem(_state.query),
      '빈자리 정보가 없는 코트라 알림을 보낼 수 없어. 다른 코트를 골라 줘.',
    );
    expect(_state.alerts, isEmpty);
  });

  testWidgets('날짜를 접고 펴고, 조건을 바꾸면 처음 상태로 돌아간다', (tester) async {
    await _start(tester);
    await _tap(tester, _nav('코트'));
    Finder cards() => find.byType(CourtDayCard, skipOffstage: false);
    expect(cards(), findsWidgets);
    await _tap(tester, find.text('1/2(토)'));
    expect(_state.folds, {'open|2027-01-02': false});
    await _state.refreshSlots();
    await tester.pumpAndSettle();
    expect(_state.folds, hasLength(1));
    await _shot(tester, 'folded');
    await _tap(tester, find.text('야간'));
    expect(_state.folds, isEmpty);
    expect(cards(), findsWidgets);
  });

  testWidgets('코트별에서 빈자리를 누르면 시간이 펼쳐지고 필터가 유지된다', (tester) async {
    await _start(tester);
    await _tap(tester, _nav('코트'));
    _state.setQuery(const SlotQuery(districts: {'용산구'}));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('코트별'));
    expect(find.text('용산구'), findsOneWidget);
    final open = find.text('빈자리 8자리');
    await tester.scrollUntilVisible(
      open,
      200,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .last,
    );
    expect(find.text('18~19시'), findsNothing);
    await _tap(tester, open);
    expect(find.text('18~19시'), findsWidgets);
    await _shot(tester, 'court-open');
  });

  testWidgets('알림 조건을 여러 개 만들고 고친다', (tester) async {
    await _start(tester);
    await _tap(tester, _nav('코트'));
    await _tap(tester, find.byTooltip('내 알림 조건 0개'));
    expect(find.text('알림 조건 만들기'), findsOneWidget);
    await _shot(tester, 'alerts-empty');
    for (final (i, pick) in ['야간', '실외', '주중'].indexed) {
      await _tap(tester, find.text('알림 조건 만들기'));
      expect(find.text('알림 조건 만들기'), findsOneWidget);
      await _tap(tester, find.text(pick));
      if (i == 0) {
        expect(find.text('71자리 · 7곳'), findsOneWidget);
        expect(words('빈자리 정보가 없는 9곳은 알림에서 빠져.'), findsOneWidget);
        await _shot(tester, 'alert-new');
      }
      await _tap(tester, find.text('이 조건 저장하기'));
      expect(_state.alerts.length, i + 1);
    }
    expect(find.text('내 알림 조건'), findsOneWidget);
    await _shot(tester, 'alerts');

    // 같은 조건으로는 고칠 수 없다.
    await _tap(tester, find.text('수정').first);
    expect(find.text('알림 조건 수정'), findsOneWidget);
    await _tap(tester, find.text('주말·공휴일'));
    await _tap(tester, find.text('야간'));
    await _tap(tester, find.text('바꾼 조건 저장하기'));
    expect(words('이미 저장한 조건이야. 날짜나 시간을 바꿔 줘.'), findsOneWidget);

    // 고친 내용이 있으면 나가기 전에 묻는다.
    await _tap(tester, find.byType(BackButton));
    expect(words('저장하지 않고 나갈까?'), findsOneWidget);
    await _tap(tester, find.text('계속 고치기'));
    await _tap(tester, find.text('주간'));
    await _tap(tester, find.text('바꾼 조건 저장하기'));
    expect(_state.alerts.length, 3);
    expect(
      _state.alerts.first.query.summary(_state.courts),
      '주말·공휴일 · 주간 · 코트 전체',
    );
    // 코트 탭의 검색 조건은 그대로다.
    expect(_state.query.sameAs(const SlotQuery()), isTrue);

    await _tap(tester, find.text('빈자리 보기').first);
    expect(find.text('50자리 · 8곳'), findsOneWidget);
  });

  testWidgets('접힌 묶음과 면 고르기 창이 열린다', (tester) async {
    await _start(tester);
    await _tap(tester, _nav('코트'));
    final list = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .last;
    _state.setQuery(
      const SlotQuery(
        dateMode: DateMode.date,
        date: '2027-01-03',
        timeMode: TimeMode.night,
        courtIds: {'nanji'},
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.text('18~20시 · 2면'));
    expect(find.byType(LinkRow), findsNWidgets(2));
    await _shot(tester, 'unit-sheet');
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    _state.setQuery(const SlotQuery());
    await tester.pumpAndSettle();
    for (final title in ['예약이 잠시 멈춘 자리', '확인이 필요한 자리', '빈자리 정보가 없는 코트']) {
      await tester.scrollUntilVisible(find.text(title), 500, scrollable: list);
      await _tap(tester, find.text(title));
    }
    await _shot(tester, 'groups');
  });

  testWidgets('일정, 글, 전적 입력 창이 넘치지 않고 저장된다', (tester) async {
    await _start(tester);
    await _tap(tester, _nav('일정'));
    await _tap(tester, _pinned('일정 만들기'));
    await _tap(tester, _save('일정 만들기'));
    expect(words('제목을 적어 줘'), findsOneWidget);
    await _shot(tester, 'event-form');
    await _tap(tester, find.text('19:00').last);
    await _shot(tester, 'time-picker');
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '새 모임');
    await tester.enterText(find.byType(TextField).at(1), '가좌');
    await _tap(tester, _save('일정 만들기'));
    expect(_state.events.first.title, '새 모임');
    expect(_state.events.first.time, '19:00 ~ 21:00');

    await _tap(tester, find.text('양도·취소표'));
    await _tap(tester, _pinned('양도·취소표 올리기'));
    await _shot(tester, 'notice-form');
    await tester.enterText(find.byType(TextField).first, '양도해');
    await _tap(tester, _save('양도·취소표 올리기'));
    expect(_state.notices.first.author, '익명');

    await _tap(tester, _nav('전적'));
    await _tap(tester, find.text('6-4'));
    await _shot(tester, 'match-form');
    await tester.enterText(find.byType(TextField).first, '6-0');
    await _tap(tester, _save('바꾼 기록 저장하기'));
    expect(_state.matches.any((m) => m.score == '6-0'), isTrue);

    // 예시를 지우면 직접 만든 것만 남고, 다시 켜도 예시가 돌아오지 않는다.
    await _tap(tester, find.text('예시 지우기'));
    await _tap(tester, find.text('지우기'));
    expect(_state.hasSamples, isFalse);
    final again = AppState(clock: () => _now, server: _noServer());
    await tester.runAsync(again.load);
    expect(again.events.map((e) => e.title), ['새 모임']);
    expect(again.matches, isEmpty);
    await _shot(tester, 'matches-empty');
  });

  testWidgets('컴퓨터 브라우저에서도 버튼 높이가 48이다', (tester) async {
    await _start(tester);
    await _tap(tester, _nav('일정'));
    final button = find.widgetWithText(FilledButton, '일정 만들기');
    expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  test('웹 주소마다 맞는 화면이 열린다', () {
    for (final r in AppRoute.values) {
      expect(AppRoute.fromPath(r.path), r);
    }
    expect(AppRoute.fromPath('/없는주소'), AppRoute.home);
  });

  test('http와 https 주소만 연다', () {
    expect(safeUri('https://example.com/a'), isNotNull);
    expect(safeUri('http://example.com'), isNotNull);
    expect(safeUri('javascript:alert(1)'), isNull);
    expect(safeUri('example.com'), isNull);
    expect(safeUri(''), isNull);
  });
}
