import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tennisbot/logic/slots.dart';
import 'package:tennisbot/ui/theme.dart';
import 'package:tennisbot/ui/widgets.dart';

import 'helper.dart';

Finder _tab(String label) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label));
Finder _pinned(String label) => find.widgetWithText(BottomButton, label);

ScrollPosition _list(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;

int _view(WidgetTester tester) =>
    tester.widget<SwitchBar>(find.byType(SwitchBar)).index;

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// WCAG 대비
double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + .05, y = b.computeLuminance() + .05;
  return x > y ? x / y : y / x;
}

void main() {
  setUpAll(loadFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final scale in [1.0, 1.3]) {
    testWidgets('360x640에서 일정 카드 1개가 고정 단추 위에 다 보인다 ($scale배)', (tester) async {
      await start(tester, height: 640, textScale: scale);
      tester.view
        ..padding = const FakeViewPadding(top: 24, bottom: 48)
        ..viewPadding = const FakeViewPadding(top: 24, bottom: 48);
      await tap(tester, _tab('일정'));
      final button = tester.getRect(_pinned('일정 만들기'));
      expect(button.height, 64);
      expect(button.bottom, tester.getRect(find.byType(NavigationBar)).top - 1);
      final card = find.ancestor(
        of: find.text('(예시) 저녁 복식 모임'),
        matching: find.byType(AppCard),
      );
      expect(tester.getRect(card).bottom, lessThanOrEqualTo(button.top));
      await shot(tester, 'small-schedule-$scale');
      await tap(tester, _tab('전적'));
      expect(tester.getRect(_pinned('경기 기록하기')).height, 64);
      await shot(tester, 'small-matches-$scale');
      await tap(tester, _tab('코트'));
      expect(find.byType(BottomButton), findsNothing);
      await shot(tester, 'small-courts-$scale');
      await tap(tester, _tab('홈'));
      expect(find.byType(BottomButton), findsNothing);
    });
  }

  testWidgets('고정 단추는 넓은 화면에서 가운데 560만 쓴다', (tester) async {
    await start(tester, width: 900);
    await tap(tester, _tab('일정'));
    final button = tester.getRect(find.widgetWithText(FilledButton, '일정 만들기'));
    expect((button.left, button.right), (170 + 16, 730 - 16));
    await shot(tester, 'wide-schedule');
  });

  testWidgets('일정 탭은 보던 보기를 유지하고, 홈에서 오면 일정을 보인다', (tester) async {
    await start(tester);
    await tap(tester, _tab('일정'));
    await tap(tester, find.text('양도·취소표'));
    expect(_pinned('양도·취소표 올리기'), findsOneWidget);
    await shot(tester, 'notices');
    await tap(tester, _tab('전적'));
    await tap(tester, _tab('일정'));
    expect(_view(tester), 1);
    expect(_pinned('양도·취소표 올리기'), findsOneWidget);
    await tap(tester, _tab('일정'));
    expect(_view(tester), 1);

    await tap(tester, _tab('홈'));
    await tap(tester, find.text('(예시) 단식 연습'));
    expect(find.text('일정 삭제'), findsOneWidget);
    await _back(tester);
    expect(_view(tester), 0);
    expect(_pinned('일정 만들기'), findsOneWidget);
    await tap(tester, _tab('홈'));
    await tap(tester, _tab('일정'));
    expect(_view(tester), 0);

    // 홈의 일정 만들기도 일정을 보인다.
    await tap(tester, find.text('양도·취소표'));
    state.events.clear();
    await tap(tester, _tab('홈'));
    await tap(tester, find.widgetWithText(FilledButton, '일정 만들기'));
    expect(find.byType(SheetLayout), findsOneWidget);
    await _back(tester);
    expect(_view(tester), 0);
    expect(find.byType(FilledButton), findsOneWidget);
    await shot(tester, 'no-event');
  });

  testWidgets('코트 탭은 보던 보기를 유지하고, 다시 누르면 맨 위로 간다', (tester) async {
    await start(tester);
    await tap(tester, _tab('코트'));
    await tap(tester, find.text('코트별'));
    _list(tester).jumpTo(900);
    await tester.pumpAndSettle();
    await tester.tap(_tab('코트'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(_list(tester).pixels, inExclusiveRange(0, 900)); // 부드럽게 올린다.
    await tester.pumpAndSettle();
    expect(_list(tester).pixels, 0);
    expect(_view(tester), 1);
    await tap(tester, _tab('홈'));
    await tap(tester, _tab('코트'));
    expect(_view(tester), 1);

    // 알림 조건의 빈자리 보기는 날짜별을 맨 위부터 연다.
    await tap(tester, find.text('조건 저장'));
    _list(tester).jumpTo(900);
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('내 알림 조건 1개'));
    await tap(tester, find.text('빈자리 보기'));
    expect(_list(tester).pixels, 0);
    expect(_view(tester), 0);
    await tap(tester, _tab('홈'));
    await tap(tester, _tab('코트'));
    expect(_view(tester), 0);
  });

  testWidgets('보던 탭을 다시 누르면 네 탭 모두 맨 위로 간다', (tester) async {
    await start(tester, height: 640);
    for (final label in ['홈', '코트', '일정', '전적']) {
      await tap(tester, _tab(label));
      _list(tester).jumpTo(100);
      await tester.pumpAndSettle();
      await tap(tester, _tab(label));
      expect(_list(tester).pixels, 0, reason: label);
    }
  });

  testWidgets('조건 저장 안내는 단추로 조건 화면을 열고 4초 뒤에 사라진다', (tester) async {
    await start(tester);
    await tap(tester, _tab('코트'));
    await tap(tester, find.text('조건 저장'));
    final notice = words('조건을 저장했어. 알림은 아직 안 와. 준비 중이야.');
    expect(notice, findsOneWidget);
    await shot(tester, 'saved');
    await tester.pump(const Duration(seconds: 3));
    expect(notice, findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(notice, findsNothing);

    // 다른 탭에서 눌러도 결과를 맨 위부터 보인다.
    await tap(tester, find.text('주중'));
    await tap(tester, find.text('조건 저장'));
    _list(tester).jumpTo(900);
    await tester.pumpAndSettle();
    await tap(tester, _tab('일정'));
    await tap(tester, find.text('내 조건 보기'));
    expect(find.text('내 알림 조건'), findsOneWidget);
    expect(notice, findsNothing);
    await tap(tester, find.text('빈자리 보기').first);
    expect(_list(tester).pixels, 0);
    expect(find.byType(SwitchBar), findsOneWidget);
    expect(state.query.dateMode, DateMode.weekday);
  });

  testWidgets('짧은 안내는 고정 단추 바로 위에 뜨고 단추는 움직이지 않는다', (tester) async {
    await start(tester);
    await tap(tester, _tab('일정'));
    final button = tester.getRect(_pinned('일정 만들기'));
    final e = state.events.first;
    state.events.addAll([for (var i = 0; i < 100; i++) e]);
    await tap(tester, _pinned('일정 만들기'));
    final notice = words(RegExp(r'100개까지야'));
    expect(notice, findsOneWidget);
    final box = tester.getRect(
      find.ancestor(of: notice, matching: find.byType(Material)).first,
    );
    expect(box.bottom, lessThanOrEqualTo(button.top));
    expect(tester.getRect(_pinned('일정 만들기')), button);
    await shot(tester, 'notice-above');
  });

  testWidgets('지역과 코트 창은 단추를 눌렀을 때만 적용한다', (tester) async {
    await start(tester);
    await tap(tester, _tab('코트'));
    Future<void> outside() async {
      await tester.tapAt(const Offset(180, 10));
      await tester.pumpAndSettle();
    }

    Future<void> swipe() async {
      final top = tester.getTopLeft(find.byType(SheetLayout));
      await tester.flingFrom(
        top + const Offset(180, -20),
        const Offset(0, 500),
        2000,
      );
      await tester.pumpAndSettle();
    }

    for (final close in [outside, swipe, () => _back(tester)]) {
      await tap(tester, find.text('지역 전체'));
      await tap(tester, find.text('마포구'));
      await close();
      expect(find.byType(SheetLayout), findsNothing);
      expect(state.query.sameAs(const SlotQuery()), isTrue);
    }
    await tap(tester, find.text('지역 전체'));
    await tap(tester, find.text('마포구'));
    await shot(tester, 'region');
    await tap(tester, find.text('이 지역으로 정하기'));
    expect(state.query.districts, {'마포구'});

    await tap(tester, find.text('코트 전체'));
    await tap(tester, find.byType(CheckboxListTile).first);
    await outside();
    expect(state.query.courtIds, isEmpty);
    await tap(tester, find.text('코트 전체'));
    await tap(tester, find.byType(CheckboxListTile).first);
    await tap(tester, find.text('이 코트로 정하기'));
    expect(state.query.courtIds, hasLength(1));
  });

  testWidgets('빈 결과에서 필터를 처음으로 되돌린다', (tester) async {
    await start(tester);
    await tap(tester, _tab('코트'));
    final reset = find.widgetWithText(OutlinedButton, '필터 처음으로');
    final save = find.text('조건 저장').hitTestable();
    double barTop() => tester.getRect(find.byType(SwitchBar)).top;
    final top = barTop();
    expect(reset, findsNothing);
    for (final (name, q, canSave) in [
      (
        'no-slot',
        const SlotQuery(
          dateMode: DateMode.date,
          date: '2027-01-01',
          timeMode: TimeMode.hour,
          hour: 6,
        ),
        true,
      ),
      ('no-court', const SlotQuery(districts: {'마포구'}, env: '실내'), false),
      ('no-data', const SlotQuery(districts: {'송파구'}), false),
    ]) {
      state.setQuery(q);
      await tester.pumpAndSettle();
      expect(save, canSave ? findsOneWidget : findsNothing, reason: name);
      expect(barTop(), top, reason: name);
      await shot(tester, name);
      if (name == 'no-court') {
        await tap(tester, find.text('코트별'));
        expect(reset, findsOneWidget);
      }
      await tap(tester, reset);
      expect(state.query.sameAs(const SlotQuery()), isTrue);
      expect(reset, findsNothing);
      expect(_view(tester), name == 'no-court' ? 1 : 0);
      await tap(tester, find.text('날짜별'));
    }

    // 기본 조건인데 빈자리가 없으면 되돌릴 것이 없다.
    state.slots!.slots.clear();
    state.setQuery(const SlotQuery());
    await tester.pumpAndSettle();
    expect(words(RegExp(r'조건에 맞는 빈자리가 없어')), findsOneWidget);
    expect(reset, findsNothing);
  });

  testWidgets('지난 날짜의 알림은 꺼진 모양이고, 날짜를 바꾸면 다시 켜진다', (tester) async {
    await start(tester);
    state.saveAlert(
      const SlotQuery(dateMode: DateMode.date, date: '2026-12-31'),
    );
    await tap(tester, _tab('코트'));
    await tap(tester, find.byTooltip('내 알림 조건 1개'));
    Switch toggle() => tester.widget<Switch>(find.byType(Switch));
    expect((toggle().value, toggle().onChanged), (false, null));
    expect(find.text('빈자리 보기'), findsNothing);
    expect(words('지난 날짜야. 수정을 눌러 날짜를 바꿔 줘.'), findsOneWidget);
    expect(state.alerts.single.enabled, isTrue);
    await shot(tester, 'past-alert');
    await tap(tester, find.text('수정'));
    await tap(tester, find.text('야간'));
    await tap(tester, find.text('주중'));
    await tap(tester, find.text('바꾼 조건 저장하기'));
    expect(toggle().value, isTrue);
    expect(toggle().onChanged, isNotNull);
    expect(find.text('빈자리 보기'), findsOneWidget);
  });

  testWidgets('카드에서 미정을 고르면 상세 창도 같다', (tester) async {
    await start(tester);
    state.setMyName('가나다');
    await tap(tester, _tab('일정'));
    List<(String, bool)> picks(Finder scope) => [
      for (final b in tester.widgetList<ChoiceButton>(
        find.descendant(of: scope, matching: find.byType(ChoiceButton)),
      ))
        (b.label, b.selected),
    ];
    final card = find.ancestor(
      of: find.text('(예시) 저녁 복식 모임'),
      matching: find.byType(AppCard),
    );
    await tap(tester, find.descendant(of: card, matching: find.text('미정')));
    const expected = [('참석', false), ('미정', true), ('불참', false)];
    expect(picks(card), expected);
    await shot(tester, 'maybe');
    await tap(tester, find.text('(예시) 저녁 복식 모임'));
    expect(picks(find.byType(SheetLayout)), expected);
  });

  testWidgets('고르면 칩의 크기와 글자 자리가 그대로다', (tester) async {
    await start(tester);
    await tap(tester, _tab('코트'));
    final chip = find.widgetWithText(ChoiceButton, '야간');
    final text = find.text('야간');
    final before = (tester.getRect(chip), tester.getRect(text));
    await tap(tester, chip);
    expect((tester.getRect(chip), tester.getRect(text)), before);
  });

  testWidgets('확인이 필요한 코트의 안내가 두 보기에서 넘치지 않는다', (tester) async {
    await start(tester, textScale: 1.3);
    await tap(tester, _tab('코트'));
    const text = '공고는 마감인데 빈자리가 남아 있어. 예약 사이트에서 확인해 줘.';
    state.setQuery(const SlotQuery(districts: {'광진구'}));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('확인이 필요한 자리'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tap(tester, find.text('확인이 필요한 자리'));
    expect(words(text), findsWidgets);
    await tester.ensureVisible(words(text).first);
    await tester.pumpAndSettle();
    await shot(tester, 'check-day');
    _list(tester).jumpTo(0);
    await tester.pumpAndSettle();
    await tap(tester, find.text('코트별'));
    await tester.scrollUntilVisible(
      words(text),
      200,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await shot(tester, 'check-court');
  });

  test('고른 칩과 안내 단추의 글자가 읽힌다', () {
    for (final (name, a, b) in [
      ('칩 글자', C.deep, C.soft),
      ('칩의 작은 글자', C.sub, C.soft),
      ('안내 단추', C.ball, C.ink),
    ]) {
      final ratio = _contrast(a, b);
      printOnFailure('$name $ratio');
      expect(ratio, greaterThanOrEqualTo(4.5), reason: name);
    }
    final bar = buildTheme().snackBarTheme;
    expect((bar.actionTextColor, bar.backgroundColor), (C.ball, C.ink));
  });
}
