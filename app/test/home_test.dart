import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tennisbot/data/app_state.dart';
import 'package:tennisbot/data/models.dart';
import 'package:tennisbot/data/store.dart';
import 'package:tennisbot/logic/kst.dart';
import 'package:tennisbot/logic/slots.dart';
import 'package:tennisbot/screens/court_cards.dart';
import 'package:tennisbot/ui/theme.dart';
import 'package:tennisbot/ui/widgets.dart';

import 'helper.dart';

Finder _tab(String label) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

final _scroll = find
    .descendant(of: find.byType(ListView), matching: find.byType(Scrollable))
    .first;

/// 당겨서 새로고침. 둥근 표시가 돌기 시작할 때까지만 기다린다.
Future<void> _pull(WidgetTester tester) async {
  await tester.fling(find.byType(ListView).first, const Offset(0, 300), 1000);
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

final _bad = http.Response('', 500);

/// 저장이나 열기가 실패하는 저장소
class _BadStore extends Store {
  _BadStore({this.open = true});
  final bool open;
  bool fail = true;
  int saves = 0;
  Completer<void>? wait;

  @override
  Future<StoredData> load() => open ? super.load() : throw StateError('열기 실패');

  @override
  Future<void> saveAll(StoredData d) async {
    saves++;
    await wait?.future;
    if (fail) throw StateError('저장 실패');
    await super.saveAll(d);
  }
}

class _EmptyBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) => throw StateError('파일 없음');
}

/// 화면에 보이는 줄. 안 보이는 글자는 빼고, 묶은 빈칸은 빈칸으로 바꾼다.
List<String> _lines(WidgetTester tester, Finder words) {
  final f = find.descendant(of: words, matching: find.byType(RichText));
  final rich = tester.widget<RichText>(f);
  final painter = TextPainter(
    text: rich.text,
    textAlign: rich.textAlign,
    textScaler: rich.textScaler,
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: tester.renderObject<RenderBox>(f).constraints.maxWidth);
  final text = rich.text.toPlainText();
  final out = <String>[];
  for (var at = 0; at < text.length;) {
    final end = painter.getLineBoundary(TextPosition(offset: at)).end;
    out.add(text.substring(at, end));
    at = end;
    if (at < text.length && text[at] == ' ') at++;
  }
  painter.dispose();
  return [
    for (final l in out)
      l.replaceAll('\u2060', '').replaceAll('\u00A0', ' ').trim(),
  ];
}

const _saveText = '저장하지 못했어. 앱을 닫지 말고 다시 저장을 눌러 줘.';
const _openText = '저장한 내용을 못 불러왔어. 지금 바꾸는 것은 저장되지 않아. 앱을 껐다가 다시 켜 줘.';
const _weatherText = '날씨를 못 불러왔어. 다시 눌러 줘.';
const _pullText = '새 날씨를 못 받았어. 잠시 뒤에 다시 당겨 줘.';

/// 줄을 바꾸려고 넣는 글자
final _marks = RegExp('[\u2060\u00A0]');

const _again = '다시 저장';

void main() {
  setUpAll(loadFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  void answerLinks(WidgetTester tester, FutureOr<bool> Function() answer) {
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => answer());
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  for (final scale in [1.0, 1.3]) {
    testWidgets('날씨의 세 상태에서 아래 내용의 자리가 같다 ($scale배)', (tester) async {
      Completer<http.Response>? wait;
      await start(
        tester,
        textScale: scale,
        weather: () => wait?.future ?? _bad,
      );
      double below() => tester.getRect(find.textContaining('다음 접수까지')).top;
      final top = below();
      expect(words(_weatherText), findsOneWidget);
      await shot(tester, 'weather-fail-$scale');

      wait = Completer();
      await tap(tester, find.text('다시 시도'));
      expect(words(_weatherText), findsNothing);
      expect(find.bySemanticsLabel('날씨 불러오는 중'), findsOneWidget);
      expect(find.text('날씨 불러오는 중'), findsNothing);
      expect(below(), top);
      await shot(tester, 'weather-wait-$scale');

      wait.complete(weatherResponse());
      await tester.pumpAndSettle();
      expect(find.text('-12°'), findsOneWidget);
      expect(below(), top);
      // 비 100%도 한 줄이다.
      for (final e in find.text('비 100%').evaluate()) {
        expect(e.size!.height, closeTo(12 * 1.4 * scale, .5));
      }
      await shot(tester, 'weather-$scale');
    });
  }

  testWidgets('홈을 당기면 날씨를 한 번 받고, 실패하면 30분까지 둔다', (tester) async {
    var asked = 0;
    Completer<http.Response>? wait;
    FutureOr<http.Response> answer = weatherResponse();
    await start(
      tester,
      weather: () {
        asked++;
        return wait?.future ?? answer;
      },
    );
    expect(asked, 1);
    final received = clock;
    clock = received.add(const Duration(minutes: 2));
    wait = Completer();
    await _pull(tester);
    expect(asked, 2);
    expect(find.byType(RefreshProgressIndicator), findsOneWidget);
    expect(find.text('-12°'), findsOneWidget);
    await _pull(tester);
    expect(asked, 2);
    wait.complete(_bad);
    await tester.pumpAndSettle();
    expect(find.byType(RefreshProgressIndicator), findsNothing);
    expect(find.text('-12°'), findsOneWidget);
    expect(words(_pullText), findsOneWidget);
    await shot(tester, 'pull-fail');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // 받은 지 30분이 되면 스스로 받고, 실패하면 안내 없이 지운다.
    wait = null;
    answer = _bad;
    clock = received.add(const Duration(minutes: 29));
    await tester.pump(const Duration(seconds: 61));
    expect(asked, 2);
    clock = received.add(const Duration(minutes: 30));
    await tester.pump(const Duration(seconds: 61));
    await tester.pumpAndSettle();
    expect(asked, 3);
    expect(find.text('-12°'), findsNothing);
    expect(words(_weatherText), findsOneWidget);
    expect(words(_pullText), findsNothing);

    // 날씨가 없을 때 당겨서 실패하면 그 자리의 글만 알린다.
    await _pull(tester);
    await tester.pumpAndSettle();
    expect(asked, 4);
    expect(words(_pullText), findsNothing);
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('코트 탭을 당기면 빈자리를 한 번 받고 실패를 알린다 ($scale배)', (tester) async {
      var asked = 0;
      Completer<http.Response>? wait;
      await start(
        tester,
        textScale: scale,
        slots: () {
          asked++;
          return wait?.future ?? _bad;
        },
      );
      await tap(tester, _tab('코트'));
      final bar = tester.getRect(find.byType(SwitchBar));
      expect(asked, 1);
      wait = Completer();
      await _pull(tester);
      expect(asked, 2);
      expect(find.byType(RefreshProgressIndicator), findsNothing);
      expect(words('새 빈자리를 찾는 중이야. 조금 걸릴 수 있어.'), findsOneWidget);
      expect(tester.getRect(find.byType(SwitchBar)), bar);
      await shot(tester, 'refreshing-$scale');
      await _pull(tester);
      expect(asked, 2);
      wait.complete(_bad);
      await tester.pumpAndSettle();
      expect(words('새 빈자리를 못 받았어. 잠시 뒤에 새로고침을 눌러 줘.'), findsOneWidget);
      expect(tester.getRect(find.byType(SwitchBar)), bar);
    });
  }

  testWidgets('짧은 화면도 당겨지고, 오류 상자가 있으면 다시 시도와 같다', (tester) async {
    var asked = 0;
    await start(
      tester,
      slots: () {
        asked++;
        return _bad;
      },
    );
    await tap(tester, _tab('코트'));
    state.setQuery(const SlotQuery(districts: {'마포구'}, env: '실내'));
    await tester.pumpAndSettle();
    expect(tester.state<ScrollableState>(_scroll).position.maxScrollExtent, 0);
    await _pull(tester);
    await tester.pumpAndSettle();
    expect(asked, 2);

    state
      ..slots = null
      ..slotStatus = LoadState.failed
      ..setQuery(const SlotQuery());
    await tester.pumpAndSettle();
    expect(find.text('다시 시도'), findsOneWidget);
    await tester.runAsync(() async {
      await _pull(tester);
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    expect(asked, 3);
    expect(find.text('다시 시도'), findsNothing);
  });

  testWidgets('접수가 1곳이면 나가는 아이콘, 여러 곳이면 여는 아이콘이다', (tester) async {
    await start(tester, height: 1400);
    // 첫 줄은 연두색 띠, 마지막 줄은 매일 접수
    List<IconData> icons() => [
      for (final i in tester.widgetList<Icon>(
        find.descendant(
          of: find.byType(ListView),
          matching: find.byWidgetPredicate(
            (w) =>
                w is Icon &&
                (w.icon == Icons.open_in_new || w.icon == Icons.chevron_right),
          ),
        ),
      ))
        i.icon!,
    ];
    final events = state.upcomingEvents.take(3).length;
    final all = icons();
    expect(all.skip(1).take(events), everyElement(Icons.chevron_right));
    final openings = all.skip(1 + events).toList();
    expect(openings, hasLength(4));
    expect(all.first, openings.first);
    expect(openings.toSet(), {Icons.open_in_new, Icons.chevron_right});
    expect(openings.last, Icons.chevron_right);
    await shot(tester, 'home-full');

    await tap(tester, find.text('매일'));
    expect(words('매일 접수'), findsOneWidget);
    expect(
      find.textContaining(RegExp(r'^매일 \d\d:\d\d에 \d+일 뒤 자리 접수')),
      findsWidgets,
    );
    await shot(tester, 'daily');
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    final many = find.byIcon(Icons.chevron_right).evaluate().length;
    expect(many, greaterThan(events));
    final row = find.ancestor(
      of: find.descendant(
        of: find.byType(AppCard).last,
        matching: find.byIcon(Icons.chevron_right),
      ),
      matching: find.byType(InkWell),
    );
    await tap(tester, row.first);
    expect(words(RegExp(r'^\d+/\d+\(.\) \d\d:\d\d 접수 시작$')), findsOneWidget);
    await shot(tester, 'opening');
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    // 다음 접수 2줄이 추정인 때로 옮긴다.
    clock = kst(2027, 1, 31, '21:00');
    state.setFold('test', false);
    await tester.pumpAndSettle();
    expect(find.byType(Tag), findsNWidgets(2));
    await shot(tester, 'home-guess');

    // 추정의 오른쪽 끝과 아이콘 자리가 줄마다 같다.
    final rights = {
      for (var i = 0; i < find.byType(Tag).evaluate().length; i++)
        tester.getRect(find.byType(Tag).at(i)).right,
    };
    expect(rights, {360 - 16 - 8 - 24 - 4});

    const guess = '추정은 공고로 확인하지 못한 시각이야.';
    expect(words(guess), findsOneWidget);

    // 추정이 하나도 없으면 설명도 없다.
    state.courts.courts.removeWhere((c) => !(c.schedule?.confirmed ?? true));
    state.setFold('test', true);
    await tester.pumpAndSettle();
    expect(find.byType(Tag), findsNothing);
    expect(words(guess), findsNothing);
  });

  testWidgets('링크를 못 열면 확인 창으로 알리고 아래 창은 남는다', (tester) async {
    await start(tester);
    Completer<bool>? wait;
    answerLinks(tester, () => wait?.future ?? false);
    const noApp = '링크를 열 앱이 없어. 크롬 같은 인터넷 앱을 설치하거나 켜 줘.';
    Future<void> openDaily() async {
      await tap(tester, find.text('매일'));
      expect(find.byType(LinkRow), findsWidgets);
    }

    await openDaily();
    await tap(tester, find.byType(LinkRow).first);
    expect(words(noApp).hitTestable(), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    await shot(tester, 'link-failed');
    await tap(tester, find.text('닫기'));
    expect(words(noApp), findsNothing);
    expect(find.byType(LinkRow), findsWidgets);

    // 여는 동안 아래 창을 닫아도 알린다.
    wait = Completer();
    await tap(tester, find.byType(LinkRow).first);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.byType(LinkRow), findsNothing);
    wait.complete(false);
    await tester.pumpAndSettle();
    expect(words(noApp), findsOneWidget);
    await tap(tester, find.text('닫기'));

    wait = Completer()..complete(true);
    await openDaily();
    await tap(tester, find.byType(LinkRow).first);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    state.setDriveUrl('없는 주소');
    await tap(tester, _tab('전적'));
    await tester.scrollUntilVisible(
      find.text('드라이브 열기'),
      300,
      scrollable: _scroll,
    );
    await tap(tester, find.text('드라이브 열기'));
    expect(words('주소가 잘못됐어. 저장한 주소를 다시 확인해 줘.'), findsOneWidget);
  });

  void clockArea(WidgetTester tester) => tester.view
    ..padding = const FakeViewPadding(top: 40, bottom: 48)
    ..viewPadding = const FakeViewPadding(top: 40, bottom: 48);

  testWidgets('저장에 실패하면 다시 저장할 수 있다', (tester) async {
    final store = _BadStore();
    clockArea(tester);
    await start(tester, height: 640, textScale: 1.3, store: store);
    clockArea(tester);
    await tester.pumpAndSettle();
    final notice = words(_saveText);
    final box = find.ancestor(of: notice, matching: find.byType(Container));
    for (final label in ['홈', '코트', '일정', '전적']) {
      await tap(tester, _tab(label));
      expect(notice, findsOneWidget);
      if (label != '홈') {
        // 시계 자리는 한 번만 비운다.
        expect(
          tester.getRect(find.byType(PageTitle)).top,
          tester.getRect(box.first).bottom + 4,
          reason: label,
        );
      }
      await shot(tester, 'save-failed-$label');
    }

    // 저장하는 동안 또 눌러도 한 번만 저장한다.
    final before = store.saves;
    store.wait = Completer();
    await tester.tap(find.text(_again));
    await tester.pump();
    await tester.tap(find.text(_again));
    await tester.pump();
    expect(store.saves, before + 1);
    store.wait!.complete();
    await tester.pumpAndSettle();
    expect(words('이번에도 저장하지 못했어. 잠시 뒤에 다시 저장을 눌러 줘.'), findsOneWidget);
    expect(notice, findsOneWidget);
    await shot(tester, 'save-failed-again');

    store.fail = false;
    await tap(tester, find.text(_again));
    expect(notice, findsNothing);
    expect(find.text(_again), findsNothing);
    final saved = await Store().load();
    expect(saved.events, hasLength(state.events.length));
  });

  testWidgets('저장소를 못 열면 저장하지 않고 안내가 남는다', (tester) async {
    final store = _BadStore(open: false)..fail = false;
    await start(tester, store: store);
    await shot(tester, 'open-failed');
    for (var i = 0; i < 2; i++) {
      expect(words(_openText), findsOneWidget);
      expect(words(_saveText), findsNothing);
      expect(find.text(_again), findsNothing);
      state.setMyName('가나다');
      await tester.pumpAndSettle();
    }
    expect(store.saves, 0);
  });

  testWidgets('코트 정보 오류 상자는 내용만큼만 높고 시계와 겹치지 않는다', (tester) async {
    clockArea(tester);
    await start(tester, height: 640, textScale: 1.3, bundle: _EmptyBundle());
    clockArea(tester);
    await tester.pumpAndSettle();
    expect(words('코트 정보를 못 읽었어. 인터넷에 연결하고 다시 시도를 눌러 줘.'), findsOneWidget);
    final box = tester.getRect(find.byType(EmptyBox));
    expect(box.height, lessThan(220));
    expect(box.top, greaterThan(40));
    final bar = tester.getRect(find.byType(NavigationBar)).top;
    expect(box.center.dy, closeTo((40 + bar) / 2, 1));
    await shot(tester, 'courts-failed');
  });

  testWidgets('안내 문구는 빈칸에서만 줄이 바뀌고 원래 글로 읽힌다', (tester) async {
    const text = '조건에 맞는 빈자리가 없어. 날짜나 시간을 바꿔 봐.';
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: SizedBox(width: 90, child: WordText(text, style: T.body)),
        ),
      ),
    );
    final lines = _lines(tester, find.byType(WordText));
    expect(lines.length, greaterThan(2));
    // 낱말이 나뉘었으면 빈칸으로 이어도 원래 글이 되지 않는다.
    expect(lines.join(' '), text);
    expect(find.bySemanticsLabel(text), findsOneWidget);
  });

  testWidgets('마지막의 짧은 낱말은 앞 낱말과 같이 있다', (tester) async {
    for (final (text, bound) in [
      ('다른 클럽원은 못 봐.', true),
      ('지금과 다를 네글자야', true),
      ('지금과 다를 다섯글자야', false),
      ('20시 · 실외 · 마포구', false),
      ('마포구', false),
      ('', false),
    ]) {
      await tester.pumpWidget(MaterialApp(home: WordText(text)));
      final shown = tester.widget<Text>(find.byType(Text)).data!;
      final plain = shown.replaceAll('\u2060', '');
      final at = text.lastIndexOf(' ');
      expect(
        plain,
        bound ? text.replaceRange(at, at + 1, '\u00A0') : text,
        reason: text,
      );
    }
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('홈, 일정, 알림의 문장이 낱말 단위로 나뉜다 ($scale배)', (tester) async {
      await start(tester, textScale: scale, weather: weatherResponse);
      await tester.scrollUntilVisible(
        find.text('매일'),
        200,
        scrollable: _scroll,
      );
      await tester.drag(find.byType(ListView).first, const Offset(0, -900));
      await tester.pumpAndSettle();
      final daily = words(RegExp('목동 실내, '));
      expect(_lines(tester, daily).length, greaterThan(1));
      expect(
        _lines(tester, daily).join(' '),
        tester.widget<WordText>(daily).text,
      );
      await shot(tester, 'home-end-$scale');

      await tap(tester, _tab('일정'));
      final local = _lines(tester, words('지금은 이 휴대폰에만 저장돼. 다른 클럽원은 못 봐.'));
      if (scale == 1.3) expect(local.last, '못 봐.');
      await shot(tester, 'schedule-$scale');

      await tap(tester, _tab('코트'));
      await shot(tester, 'courts-$scale');
      await tap(tester, find.byTooltip('내 알림 조건 0개'));
      await shot(tester, 'alerts-$scale');
      await tap(tester, find.text('알림 조건 만들기'));
      final missing = words(RegExp(r'^빈자리 정보가 없는 \d+곳은 알림에서 빠져\.$'));
      expect(
        _lines(tester, missing).join(' '),
        tester.widget<WordText>(missing).text,
      );
      await shot(tester, 'alert-new-$scale');
    });

    testWidgets('저장소를 못 연 안내가 시계 아래에서 다 보인다 ($scale배)', (tester) async {
      clockArea(tester);
      await start(tester, textScale: scale, store: _BadStore(open: false));
      clockArea(tester);
      await tester.pumpAndSettle();
      final notice = words(_openText);
      expect(_lines(tester, notice), hasLength(2));
      expect(_lines(tester, notice).join(' '), _openText);
      expect(tester.getRect(notice).top, 50);
      final home = tester.getRect(find.byType(ListView).first);
      expect(tester.getRect(notice).bottom + 10, home.top);
      await shot(tester, 'open-failed-$scale');
    });
  }

  testWidgets('사용자가 적은 글과 저장한 값에는 안 보이는 글자가 없다', (tester) async {
    await start(tester, height: 2400);
    List<String> hidden() => [
      for (final t in tester.widgetList<Text>(find.byType(Text)))
        if ((t.data ?? '').contains(_marks)) t.semanticsLabel ?? '이름 없음',
    ];
    // 장소는 그대로 두고 참석 인원만 나눈다.
    final place = find.byWidgetPredicate(
      (w) => w is Text && (w.data ?? '').startsWith('가좌테니스장 · 2\u2060/'),
    );
    expect(place, findsOneWidget);
    for (final label in ['홈', '코트', '일정', '전적']) {
      await tap(tester, _tab(label));
      expect(hidden(), isNot(contains('이름 없음')));
      for (final e in state.events) {
        expect(hidden(), isNot(contains(e.title)));
      }
      for (final n in state.notices) {
        expect(hidden(), isNot(contains(n.content)));
      }
    }
    state.saveAlert(const SlotQuery(env: '실외'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    for (final k in prefs.getKeys()) {
      expect('${prefs.get(k)}', isNot(contains(_marks)));
    }
    expect(state.alerts.single, isA<AlertRule>());
  });

  testWidgets('예약 사이트 7줄은 이름이 한 줄, 단추 2개가 한 줄이다', (tester) async {
    await start(tester, height: 780, textScale: 1.3);
    await tap(tester, _tab('코트'));
    await tap(tester, find.text('코트별'));
    state.setQuery(const SlotQuery(districts: {'마포구'}, env: '실내'));
    await tester.pumpAndSettle();
    var seen = 0;
    for (final site in bookingSites) {
      final row = find.byWidgetPredicate((w) => w is SiteRow && w.site == site);
      await tester.scrollUntilVisible(row, 100, scrollable: _scroll);
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      Finder at(String t) => find.descendant(of: row, matching: find.text(t));
      final name = tester.getRect(at(site.$1));
      final open = tester.getRect(at('사이트 열기'));
      final time = tester.getRect(at('서버 시간 보기'));
      expect(name.height, lessThan(16 * 1.4 * 1.3 * 1.5));
      expect(open.left, closeTo(name.left, .5));
      expect((open.top, open.right < time.left), (time.top, true));
      seen++;
    }
    expect(seen, 7);
    await shot(tester, 'sites');
  });

  testWidgets('빈자리 정보가 없는 코트만 있으면 그 묶음을 펼쳐 둔다', (tester) async {
    await start(tester);
    await tap(tester, _tab('코트'));
    state.setQuery(const SlotQuery(districts: {'송파구'}));
    await tester.pumpAndSettle();
    expect(find.byType(LinkRow), findsOneWidget);
    await shot(tester, 'no-data-open');
    await tap(tester, find.text('빈자리 정보가 없는 코트'));
    expect(find.byType(LinkRow), findsNothing);
    await tap(tester, find.text('필터 처음으로'));
    await tester.scrollUntilVisible(
      find.text('빈자리 정보가 없는 코트'),
      500,
      scrollable: _scroll,
    );
    await tester.pumpAndSettle();
    final fold = tester.widget<FoldRow>(
      find.ancestor(
        of: find.text('빈자리 정보가 없는 코트'),
        matching: find.byType(FoldRow),
      ),
    );
    expect(fold.open, isFalse);
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('코트별 카드의 긴 안내는 2줄이다 ($scale배)', (tester) async {
      await start(tester, textScale: scale);
      await tap(tester, _tab('코트'));
      await tap(tester, find.text('코트별'));
      state.setQuery(const SlotQuery(districts: {'광진구'}));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        words(checkCourtText),
        200,
        scrollable: _scroll,
      );
      await tester.pumpAndSettle();
      expect(
        tester.getSize(words(checkCourtText)).height,
        closeTo(15 * 1.4 * scale * 2, 1),
      );
      await shot(tester, 'check-card-$scale');
    });
  }

  testWidgets('달력과 코트 카드의 단추가 잘리지 않는다', (tester) async {
    await start(tester, textScale: 1.3);
    await tap(tester, _tab('코트'));
    await tap(tester, find.text('날짜 선택'));
    for (final label in ['취소', '이 날짜로 정하기']) {
      expect(find.text(label).hitTestable(), findsOneWidget);
      expect(tester.getSize(find.text(label)).height, lessThan(30));
    }
    await shot(tester, 'calendar-1.3');
    await tap(tester, find.text('취소'));
    await tap(tester, find.text('코트별'));
    for (final label in ['예약 사이트 열기', '지도 보기']) {
      expect(tester.getSize(find.text(label).first).height, lessThan(30));
    }
    await shot(tester, 'card-buttons-1.3');
  });
}
