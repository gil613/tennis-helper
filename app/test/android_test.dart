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

import 'helper.dart' show words;

const _top = 40.0, _bottom = 48.0, _height = 780.0;

/// 앱이 Android에 보낸 요청
final _calls = <MethodCall>[];

Object? _last(String method) =>
    _calls.where((c) => c.method == method).lastOrNull?.arguments;

Object? get _handlesBack => _last('SystemNavigator.setFrameworkHandlesBack');
bool get _closed => _calls.any((c) => c.method == 'SystemNavigator.pop');

/// 시계 글자와 아래쪽 단추의 밝기. 같은 값은 다시 보내지 않으므로 마지막 값을 읽는다.
(Brightness?, Brightness?) get _bars {
  final style = SystemChrome.latestStyle!;
  return (
    style.statusBarIconBrightness,
    style.systemNavigationBarIconBrightness,
  );
}

const _light = Brightness.light, _dark = Brightness.dark;

late AppState _state;

Future<void> _start(
  WidgetTester tester, {
  double width = 360,
  bool saveFailed = false,
}) async {
  _calls.clear();
  const padding = FakeViewPadding(top: _top, bottom: _bottom);
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = Size(width, _height)
    ..padding = padding
    ..viewPadding = padding;
  addTearDown(tester.view.reset);
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
    _calls.add(c);
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  final now = kst(2027, 1, 1, '22:36');
  final state = _state = AppState(
    clock: () => now,
    server: Server(client: MockClient((_) async => http.Response('', 404))),
  );
  final weather = WeatherController(
    client: MockClient((_) async => http.Response('', 500)),
    clock: () => now,
  );
  await tester.runAsync(() => Future.wait([state.load(), weather.load()]));
  if (saveFailed) state.saveFailed = true;
  // 앱이 앞에 있을 때만 setFrameworkHandlesBack이 나간다.
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpWidget(TennisApp(state: state, weather: weather));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _tab(WidgetTester tester, String label) => _tap(
  tester,
  find.descendant(of: find.byType(NavigationBar), matching: find.text(label)),
);

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

int _selected(WidgetTester tester) =>
    tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

final _band = find.byKey(const ValueKey('clock-band'));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final android = TargetPlatformVariant.only(TargetPlatform.android);

  testWidgets('홈이 아닌 탭에서 뒤로 가면 홈으로, 홈에서는 앱이 닫힌다', (tester) async {
    await _start(tester);
    expect(_handlesBack, isFalse);
    for (final tab in ['코트', '코트별', '일정', '전적']) {
      if (tab == '코트별') {
        await _tab(tester, '코트');
        await _tap(tester, find.text(tab));
      } else {
        await _tab(tester, tab);
      }
      expect(_handlesBack, isTrue, reason: tab);
      await _back(tester);
      expect(_selected(tester), 0, reason: tab);
      expect(_handlesBack, isFalse, reason: tab);
      expect(_closed, isFalse, reason: tab);
    }
    await _back(tester);
    expect(_closed, isTrue);
  }, variant: android);

  testWidgets('열린 창과 화면부터 하나씩 닫는다', (tester) async {
    await _start(tester);
    await _tab(tester, '코트');
    await _tap(tester, find.text('지역 전체'));
    expect(_handlesBack, isTrue);
    await _back(tester);
    expect(find.text('이 지역으로 정하기'), findsNothing);
    expect(_selected(tester), 1);

    await _tap(tester, find.byTooltip('내 알림 조건 0개'));
    await _tap(tester, find.text('알림 조건 만들기'));
    await _tap(tester, find.text('야간'));
    expect(_handlesBack, isTrue);
    await _back(tester);
    expect(words('저장하지 않고 나갈까?'), findsOneWidget);
    await _back(tester);
    expect(words('저장하지 않고 나갈까?'), findsNothing);
    expect(find.text('알림 조건 만들기'), findsOneWidget);
    await _back(tester);
    await _tap(tester, find.text('저장하지 않고 나가기'));
    expect(find.text('내 알림 조건'), findsOneWidget);
    expect(_handlesBack, isTrue);

    await _back(tester);
    expect(_selected(tester), 1);
    expect(_handlesBack, isTrue);
    await _back(tester);
    expect(_selected(tester), 0);
    expect(_handlesBack, isFalse);
    expect(_closed, isFalse);
  }, variant: android);

  testWidgets('시계 글자는 홈에서만 밝고 아래쪽 단추는 항상 어둡다', (tester) async {
    await _start(tester);
    expect(_bars, (_light, _dark));
    final style = SystemChrome.latestStyle!;
    expect(style.statusBarColor, Colors.transparent);
    expect(style.systemNavigationBarColor, Colors.white);
    expect(style.systemNavigationBarContrastEnforced, isFalse);

    final home = find.byType(ListView).first;
    await tester.drag(home, const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(_bars, (_light, _dark));

    // 내려도 본문은 시계 자리의 띠 아래에서 잘린다.
    final position = tester
        .state<ScrollableState>(
          find.descendant(of: home, matching: find.byType(Scrollable)),
        )
        .position;
    expect(position.pixels, greaterThan(_top));
    expect(tester.getRect(_band), const Rect.fromLTWH(0, 0, 360, _top));
    expect(tester.getRect(home).top, _top);
    expect(tester.widget<ListView>(home).clipBehavior, Clip.hardEdge);

    await _tab(tester, '코트');
    expect(_bars, (_dark, _dark));
    await _tap(tester, find.byTooltip('내 알림 조건 0개'));
    expect(_bars, (_dark, _dark));
    await _back(tester);
    await _back(tester);
    expect(_bars, (_light, _dark));
  }, variant: android);

  for (final width in [600.0, 780.0]) {
    testWidgets('폭 $width에서 띠는 화면 전체, 본문은 가운데 560', (tester) async {
      await _start(tester, width: width);
      final band = Rect.fromLTWH(0, 0, width, _top);
      expect(tester.getRect(_band), band);
      final home = tester.getRect(find.byType(ListView).first);
      expect((home.left, home.top), ((width - 560) / 2, _top));
      expect(home.width, 560);
      expect(_bars, (_light, _dark));

      await _tab(tester, '코트');
      expect(_band, findsNothing);
      expect(_bars, (_dark, _dark));
      await _tab(tester, '홈');
      expect(tester.getRect(_band), band);
      expect(_bars, (_light, _dark));
    }, variant: android);
  }

  testWidgets('저장 실패 안내가 나타나고 사라져도 홈의 스크롤 위치가 남는다', (tester) async {
    await _start(tester);
    final home = find.byType(ListView).first;
    await tester.drag(home, const Offset(0, -100));
    await tester.pumpAndSettle();
    ScrollPosition position() => tester
        .state<ScrollableState>(
          find.descendant(of: home, matching: find.byType(Scrollable)),
        )
        .position;
    final before = position();
    expect(before.pixels, greaterThan(0));
    final pixels = before.pixels;
    for (final failed in [true, false]) {
      _state.saveFailed = failed;
      // 화면을 다시 그리게 한다.
      _state.setFold('test', failed);
      await tester.pumpAndSettle();
      expect(tester.getSize(_band).height, failed ? 0 : _top);
      expect(_bars, (failed ? _dark : _light, _dark));
      expect(position(), same(before));
      expect(position().pixels, pixels);
    }
  }, variant: android);

  testWidgets('저장 실패 안내가 뜨면 초록 띠가 없고 시계 글자가 어둡다', (tester) async {
    await _start(tester, saveFailed: true);
    final notice = words(RegExp(r'저장하지 못했어'));
    final button = tester.getRect(find.widgetWithText(OutlinedButton, '다시 저장'));
    expect(button.top, _top + 8);
    expect(tester.getRect(notice).center.dy, button.center.dy);
    expect(tester.getSize(_band).height, 0);
    expect(_bars, (_dark, _dark));
    await tester.drag(find.byType(ListView).first, const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(_bars, (_dark, _dark));
  }, variant: android);

  testWidgets('아래 창의 단추가 시스템 단추와 키보드 위에 있다', (tester) async {
    await _start(tester);
    double bottomOf(Finder button) => tester.getRect(button).bottom;
    await _tab(tester, '코트');
    await _tap(tester, find.text('지역 전체'));
    expect(
      bottomOf(find.widgetWithText(FilledButton, '이 지역으로 정하기')),
      _height - _bottom - 16,
    );
    await _back(tester);

    await _tap(tester, find.text('시간 선택'));
    final hour = find.ancestor(
      of: find.text('21시'),
      matching: find.byType(InkWell),
    );
    expect(bottomOf(hour.first), lessThanOrEqualTo(_height - _bottom));
    await _back(tester);

    await _tab(tester, '일정');
    await _tap(tester, find.text('참석').first);
    final save = find.widgetWithText(FilledButton, '이 이름으로 투표하기');
    final closed = bottomOf(save);
    expect(closed, lessThanOrEqualTo(_height - _bottom));
    // 키보드가 열리면 Android는 아래쪽 padding을 0으로 준다.
    tester.view
      ..viewInsets = const FakeViewPadding(bottom: 300)
      ..padding = const FakeViewPadding(top: _top);
    await tester.pumpAndSettle();
    // 시스템 단추 자리를 키보드 높이에 두 번 더하지 않는다.
    expect(closed - bottomOf(save), 300 - _bottom);
  }, variant: android);
}
