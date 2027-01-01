import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tennisbot/data/models.dart';
import 'package:tennisbot/ui/theme.dart';
import 'package:tennisbot/ui/widgets.dart';

import 'helper.dart';

const _ask = '적던 내용을 버리고 나갈까?';

Finder _tab(String label) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

/// 창 아래에 고정된 단추
Finder _button(String label) => find.descendant(
  of: find.byType(SheetLayout),
  matching: find.widgetWithText(FilledButton, label),
);

/// 아래 탭 바로 위에 고정된 단추
Finder _pinned(String label) => find.widgetWithText(BottomButton, label);
Finder _field(String label) => find.descendant(
  of: find.widgetWithText(LabeledField, label),
  matching: find.byType(TextField),
);
Finder _picker(String label) => find.widgetWithText(PickerField, label);

/// 달력에서 하루를 고른다.
Future<void> _pickDay(WidgetTester tester, String label, int day) async {
  await tap(tester, _picker(label));
  await tap(
    tester,
    find.descendant(of: find.byType(Dialog), matching: find.text('$day')),
  );
  await tap(tester, find.text('이 날짜로 정하기'));
}

Future<void> _pickHour(WidgetTester tester, String label, int hour) async {
  await tap(tester, _picker(label));
  await tap(tester, find.text('$hour시'));
}

Future<void> _openEvent(WidgetTester tester) async {
  await tap(tester, _tab('일정'));
  await tap(tester, _pinned('일정 만들기'));
}

Future<void> _openNotice(WidgetTester tester) async {
  await tap(tester, _tab('일정'));
  await tap(tester, find.text('양도·취소표'));
  await tap(tester, _pinned('양도·취소표 올리기'));
}

Future<void> _openMatch(WidgetTester tester) async {
  await tap(tester, _tab('전적'));
  await tap(tester, _pinned('경기 기록하기'));
}

Future<void> _openDrive(WidgetTester tester) async {
  await tap(tester, _tab('전적'));
  await tester.scrollUntilVisible(
    find.text('주소 넣기'),
    300,
    scrollable: find.byType(Scrollable).last,
  );
  await tap(tester, find.text('주소 넣기'));
}

Future<void> _openName(WidgetTester tester) async {
  await tap(tester, _tab('일정'));
  await tap(tester, find.text('참석').first);
}

/// 입력 창 5개: 여는 방법, 고정 단추, 적어 볼 칸
final _forms = {
  'name': (_openName, '이 이름으로 투표하기', '이름'),
  'event': (_openEvent, '일정 만들기', '정원 (선택)'),
  'notice': (_openNotice, '양도·취소표 올리기', '올린 사람'),
  'match': (_openMatch, '경기 기록 저장하기', '코트 장소'),
  'drive': (_openDrive, '주소 저장하기', '주소 (비우면 지워져)'),
};

Future<void> _tapOutside(WidgetTester tester) async {
  await tester.tapAt(const Offset(180, 10));
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

Future<void> _swipe(WidgetTester tester) async {
  final top = tester.getTopLeft(find.byType(SheetLayout));
  await tester.flingFrom(
    top + const Offset(180, -20),
    const Offset(0, 500),
    2000,
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (name, close) in [
    ('바깥 누르기', _tapOutside),
    ('아래로 밀기', _swipe),
    ('뒤로 가기', _back),
  ]) {
    testWidgets('$name: 바뀐 것이 있을 때만 묻는다', (tester) async {
      await start(tester);
      await _openEvent(tester);
      await close(tester);
      expect(find.byType(SheetLayout), findsNothing);

      await tap(tester, _pinned('일정 만들기'));
      final place = tester.getRect(find.byType(SheetLayout));
      await tester.enterText(_field('제목'), '새 모임');
      await close(tester);
      expect(words(_ask), findsOneWidget);
      if (name == '바깥 누르기') await shot(tester, 'ask');
      await _back(tester); // 확인 창만 닫힌다.
      expect(words(_ask), findsNothing);
      expect(find.text('새 모임'), findsOneWidget);
      expect(tester.getRect(find.byType(SheetLayout)), place);

      await close(tester);
      await tap(tester, find.text('계속 적기'));
      expect(find.text('새 모임'), findsOneWidget);

      // 원래 값으로 되돌리면 묻지 않는다.
      await tester.enterText(_field('제목'), '');
      await close(tester);
      expect(find.byType(SheetLayout), findsNothing);

      await tap(tester, _pinned('일정 만들기'));
      await tester.enterText(_field('제목'), '새 모임');
      await close(tester);
      await tap(tester, find.text('버리고 나가기'));
      expect(find.byType(SheetLayout), findsNothing);
      expect(state.events.any((e) => e.title == '새 모임'), isFalse);
    });
  }

  testWidgets('종류, 승패, 날짜, 시각만 바꿔도 닫기 전에 묻는다', (tester) async {
    await start(tester);
    Future<void> asks() async {
      await _back(tester);
      expect(words(_ask), findsOneWidget);
      await tap(tester, find.text('버리고 나가기'));
    }

    await _openNotice(tester);
    await tap(tester, find.text('취소표 제보').last);
    await asks();
    await _openMatch(tester);
    await tap(tester, find.widgetWithText(ChoiceButton, '패'));
    await asks();
    // 일정 탭은 아까 본 양도·취소표를 보인다.
    await tap(tester, _tab('일정'));
    await tap(
      tester,
      find.descendant(of: find.byType(SwitchBar), matching: find.text('일정')),
    );
    await _openEvent(tester);
    await _pickDay(tester, '날짜', 15);
    expect(find.text('1/15(금)'), findsOneWidget);
    await asks();
    await _openEvent(tester);
    await _pickHour(tester, '끝', 22);
    await asks();
  });

  for (final MapEntry(key: name, value: (open, button, field))
      in _forms.entries) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('$name 창: 작은 화면과 키보드에서 칸과 단추가 보인다 ($scale배)', (tester) async {
        await start(tester, textScale: scale);
        await open(tester);
        expect(_button(button).hitTestable(), findsOneWidget);
        await shot(tester, '$name-$scale');

        tester.view.physicalSize = const Size(360, 640);
        await tester.pumpAndSettle();
        await tap(tester, _field(field));
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pumpAndSettle();
        await tester.enterText(_field(field), '1');
        await tester.pumpAndSettle();
        expect(_button(button).hitTestable(), findsOneWidget);
        expect(tester.getRect(_button(button)).bottom, 640 - 300 - 16);
        final text = tester.getRect(
          find.descendant(
            of: _field(field),
            matching: find.byType(EditableText),
          ),
        );
        final body = tester.getRect(
          find.descendant(
            of: find.byType(SheetLayout),
            matching: find.byType(SingleChildScrollView),
          ),
        );
        expect(text.top, greaterThanOrEqualTo(body.top));
        expect(text.bottom, lessThanOrEqualTo(body.bottom));
        await shot(tester, '$name-keyboard-$scale');

        await _back(tester);
        expect(words(_ask), findsOneWidget);
      });
    }
  }

  testWidgets('오류는 그 칸 아래에 보이고 글자를 적으면 사라진다', (tester) async {
    await start(tester, height: 640);
    await _openMatch(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    await tester.ensureVisible(_field('코트 장소'));
    await tester.pumpAndSettle();
    expect(_field('스코어').hitTestable(), findsNothing);
    await tap(tester, _button('경기 기록 저장하기'));
    final error = words('스코어를 적어 줘');
    expect(error.hitTestable(), findsOneWidget);
    expect(_field('스코어').hitTestable(), findsOneWidget);
    expect(
      tester.getTopLeft(error).dy - tester.getBottomLeft(_field('스코어')).dy,
      4,
    );
    final box = tester.widget<TextField>(_field('스코어')).decoration!;
    expect(box.enabledBorder!.borderSide.color, C.danger);
    await shot(tester, 'match-error');
    await tester.enterText(_field('스코어'), '6-4');
    await tester.pumpAndSettle();
    expect(error, findsNothing);
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('오류가 나면 그 칸에 커서가 가고 다 보인다 ($scale배)', (tester) async {
      await start(tester, height: 640, textScale: scale);
      await _openEvent(tester);
      await tester.showKeyboard(_field('제목'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      tester.testTextInput.enterText('모임');
      await tester.pumpAndSettle();
      await tap(tester, _button('일정 만들기'));
      void visible() {
        final body = tester.getRect(
          find.descendant(
            of: find.byType(SheetLayout),
            matching: find.byType(SingleChildScrollView),
          ),
        );
        for (final f in [
          find.text('코트 장소'),
          _field('코트 장소'),
          words('코트 장소를 적어 줘'),
        ]) {
          expect(tester.getRect(f).top, greaterThanOrEqualTo(body.top));
          expect(tester.getRect(f).bottom, lessThanOrEqualTo(body.bottom));
        }
      }

      visible();
      await shot(tester, 'focus-$scale');
      // 키보드가 닫혀 있다가 열려도 다 보인다.
      tester.testTextInput.hide();
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await tap(tester, _button('일정 만들기'));
      expect(tester.testTextInput.isVisible, isTrue);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      visible();

      tester.testTextInput.enterText('가좌');
      await tester.pumpAndSettle();
      String text(String label) =>
          tester.widget<TextField>(_field(label)).controller!.text;
      expect((text('제목'), text('코트 장소')), ('모임', '가좌'));
      expect(words('코트 장소를 적어 줘'), findsNothing);
    });
  }

  testWidgets('날짜나 시각 칸을 누르면 키보드가 닫힌 채로 있다', (tester) async {
    await start(tester, height: 640);
    await _openEvent(tester);
    Future<void> type() async {
      await tester.ensureVisible(_field('제목'));
      await tester.showKeyboard(_field('제목'));
      tester.testTextInput.enterText('모임');
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);
    }

    void closed() {
      expect(tester.testTextInput.isVisible, isFalse);
      expect(FocusManager.instance.primaryFocus, isA<FocusScopeNode>());
    }

    await type();
    await _pickHour(tester, '시작', 20);
    closed();
    for (final label in ['시작', '끝', '날짜']) {
      await type();
      await tap(tester, _picker(label));
      await _back(tester);
      closed();
    }

    // 날짜 칸의 오류도 키보드를 닫는다.
    await _pickDay(tester, '날짜', 1);
    await type();
    await tap(tester, _button('일정 만들기'));
    expect(words('이미 끝난 시각이야. 날짜나 시각을 바꿔 줘.').hitTestable(), findsOneWidget);
    closed();
  });

  testWidgets('날짜 칸과 글자 칸의 글이 같은 자리에서 시작한다', (tester) async {
    await start(tester);
    await _openEvent(tester);
    final day = find.descendant(
      of: _picker('날짜'),
      matching: find.text('1/2(토)'),
    );
    final title = find.descendant(
      of: _field('제목'),
      matching: find.byType(EditableText),
    );
    expect(tester.getTopLeft(day).dx, tester.getTopLeft(title).dx);
  });

  testWidgets('접힌 영상 주소가 잘못되면 펼쳐서 보인다', (tester) async {
    await start(tester);
    await _openMatch(tester);
    final video = _field('영상 주소 (선택)');
    expect(video, findsNothing);
    await tester.enterText(_field('스코어'), '6-4');
    await tester.enterText(_field('코트 장소'), '가좌');
    await tap(tester, find.text('더 적기 (선택)'));
    await tester.enterText(video, 'youtube');
    await tap(tester, find.text('더 적기 (선택)'));
    expect(video, findsNothing);
    await tap(tester, _button('경기 기록 저장하기'));
    expect(words('영상 주소는 https:// 로 시작해야 해').hitTestable(), findsOneWidget);
    await shot(tester, 'match-video-error');
    // 커서도 그 칸에 있다.
    tester.testTextInput.enterText('https://a.b/c');
    await tester.pumpAndSettle();
    await tap(tester, _button('경기 기록 저장하기'));
    expect(find.byType(SheetLayout), findsNothing);
    expect(state.matches.any((m) => m.video == 'https://a.b/c'), isTrue);
  });

  testWidgets('고칠 때 선택 칸에 내용이 있으면 펼쳐져 있다', (tester) async {
    await start(tester);
    await tap(tester, _tab('전적'));
    for (final (i, (opponent, note, video)) in [
      ('민수', '', ''),
      ('', '서브', ''),
      ('', '', 'https://a.b/c'),
      ('', '', ''),
    ].indexed) {
      state.saveMatch(
        MatchLog(
          id: 'm$i',
          date: '2027-01-01',
          court: '가좌',
          score: '$i-9',
          result: '승',
          opponent: opponent,
          note: note,
          video: video,
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.text('$i-9'));
      expect(words('기록 고치기'), findsOneWidget);
      expect(_field('복기 (선택)'), i < 3 ? findsOneWidget : findsNothing);
      await tester.ensureVisible(find.text('기록 삭제'));
      await tester.pumpAndSettle();
      final gap =
          tester.getRect(_button('바꾼 기록 저장하기')).top -
          tester.getRect(find.widgetWithText(TextButton, '기록 삭제')).bottom;
      expect(gap, greaterThanOrEqualTo(16));
      if (i == 0) await shot(tester, 'match-edit-end');
      await _back(tester);
      expect(find.byType(SheetLayout), findsNothing);
    }
  });

  for (final (time, day) in [
    ('18:59', '1/1(금)'),
    ('19:00', '1/2(토)'),
    ('22:36', '1/2(토)'),
  ]) {
    testWidgets('$time에 일정을 만들면 기본 날짜가 $day', (tester) async {
      await start(tester, time: time);
      await _openEvent(tester);
      expect(
        find.descendant(of: _picker('날짜'), matching: find.text(day)),
        findsOneWidget,
      );
    });
  }

  for (final (time, from, to, ok) in [
    ('19:05', 19, 21, true),
    ('20:59', 19, 21, true),
    ('21:00', 19, 21, false),
    ('22:36', 19, 21, false),
    ('23:30', 22, 24, true),
  ]) {
    testWidgets('$time에 오늘 $from~$to시는 ${ok ? '등록된다' : '막힌다'}', (tester) async {
      await start(tester, time: time);
      await _openEvent(tester);
      await tester.enterText(_field('제목'), '새 모임');
      await tester.enterText(_field('코트 장소'), '가좌');
      await _pickDay(tester, '날짜', 1);
      await _pickHour(tester, '시작', from);
      await tap(tester, _button('일정 만들기'));
      final error = words('이미 끝난 시각이야. 날짜나 시각을 바꿔 줘.');
      if (ok) {
        expect(find.byType(SheetLayout), findsNothing);
        expect(state.events.first.date, '2027-01-01');
        expect(state.events.first.time, '$from:00 ~ $to:00');
        return;
      }
      expect(
        find.descendant(of: _picker('날짜'), matching: error),
        findsOneWidget,
      );
      expect(state.events.any((e) => e.title == '새 모임'), isFalse);
      if (time == '22:36') await shot(tester, 'event-past');
      // 시각이나 날짜를 다시 고르면 오류가 사라진다.
      await _pickHour(tester, '끝', 21);
      expect(error, findsNothing);
      await tap(tester, _button('일정 만들기'));
      expect(error, findsOneWidget);
      await _pickDay(tester, '날짜', 2);
      expect(error, findsNothing);
      await tap(tester, _button('일정 만들기'));
      expect(state.events.first.date, '2027-01-02');
    });
  }

  testWidgets('시작을 바꾸면 길이를 지켜 끝을 맞춘다', (tester) async {
    await start(tester);
    await _openEvent(tester);
    void end(int h) => expect(
      find.descendant(of: _picker('끝'), matching: find.text('$h:00')),
      findsOneWidget,
    );
    for (final (start, e) in [(22, 24), (23, 24), (19, 21)]) {
      await _pickHour(tester, '시작', start);
      end(e);
    }
    await _pickHour(tester, '끝', 22);
    for (final (start, e) in [(20, 23), (22, 24)]) {
      await _pickHour(tester, '시작', start);
      end(e);
    }
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('시작과 끝 창은 360x640에서 다 보인다 ($scale배)', (tester) async {
      await start(tester, height: 640, textScale: scale);
      tester.view
        ..padding = const FakeViewPadding(bottom: 48)
        ..viewPadding = const FakeViewPadding(bottom: 48);
      await _openEvent(tester);
      List<int> hours() => [
        for (var h = 0; h <= 24; h++)
          if (find.text('$h시').hitTestable().evaluate().isNotEmpty) h,
      ];
      await tap(tester, _picker('시작'));
      expect(words('몇 시에 시작해?'), findsOneWidget);
      expect(hours(), [for (var h = 6; h <= 23; h++) h]);
      final cell = tester.getSize(find.widgetWithText(ChoiceButton, '6시'));
      expect(cell.height, 48);
      await shot(tester, 'start-$scale');
      await _back(tester); // 그냥 닫으면 그대로다.
      expect(find.text('19:00'), findsOneWidget);
      await tap(tester, _picker('끝'));
      expect(words('몇 시에 끝나?'), findsOneWidget);
      expect(hours(), [20, 21, 22, 23, 24]);
      await shot(tester, 'end-$scale');
      await _back(tester);

      await _pickHour(tester, '시작', 23);
      await tap(tester, _picker('끝'));
      expect(hours(), [24]);
      expect(tester.getSize(find.widgetWithText(ChoiceButton, '24시')), cell);
      await shot(tester, 'end-24-$scale');
    });
  }

  testWidgets('저장돼 있던 분 단위 시각은 그대로 보인다', (tester) async {
    await start(tester);
    state.addEvent(
      title: '옛 일정',
      date: '2027-01-02',
      time: '19:15 ~ 21:00',
      place: '가좌',
      cap: '',
    );
    await tap(tester, _tab('일정'));
    expect(find.text('19:15 ~ 21:00 · 가좌'), findsOneWidget);
  });

  testWidgets('글쓰기에서 고른 날짜를 지울 수 있다', (tester) async {
    await start(tester);
    await _openNotice(tester);
    final clear = find.byTooltip('날짜 지우기');
    expect(find.text('날짜 고르기'), findsOneWidget);
    expect(clear, findsNothing);
    await _pickDay(tester, '날짜 (선택)', 15);
    expect(find.text('1/15(금)'), findsOneWidget);
    expect(
      tester.getSize(
        find.descendant(
          of: _picker('날짜 (선택)'),
          matching: find.byType(IconButton),
        ),
      ),
      const Size(48, 48),
    );
    await shot(tester, 'notice-date');
    await tap(tester, clear);
    expect(find.text('날짜 고르기'), findsOneWidget);
    await _back(tester);
    expect(find.byType(SheetLayout), findsNothing);
  });

  testWidgets('이름 창은 키보드를 열고, 바꿀 때는 문구가 다르다', (tester) async {
    await start(tester);
    await _openName(tester);
    expect(tester.testTextInput.isVisible, isTrue);
    await tap(tester, _button('이 이름으로 투표하기'));
    expect(words('이름을 적어 줘'), findsOneWidget);
    await shot(tester, 'name-error');
    await tester.enterText(_field('이름'), '가나다');
    await tester.pumpAndSettle();
    expect(words('이름을 적어 줘'), findsNothing);
    await tap(tester, _button('이 이름으로 투표하기'));
    final event = state.upcomingEvents.first;
    expect(event.statusOf('가나다'), '참석');

    await tap(tester, find.text(event.title));
    await tap(tester, find.text('이름 바꾸기'));
    await tester.enterText(_field('이름'), '라마바');
    await shot(tester, 'name-change');
    await tap(tester, _button('이 이름으로 바꾸기'));
    expect(state.myName, '라마바');
  });

  testWidgets('확인 창과 달력의 배경이 흰색이다', (tester) async {
    await start(tester, textScale: 1.3);
    void white() {
      final m = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(Dialog),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(m.color, Colors.white);
      expect(m.surfaceTintColor, Colors.transparent);
    }

    await _openEvent(tester);
    await tap(tester, _picker('날짜'));
    white();
    await shot(tester, 'calendar');
    await _back(tester);
    await _back(tester);

    await tap(tester, find.text('(예시) 단식 연습'));
    await tap(tester, find.text('일정 삭제'));
    expect(words('이 일정을 지울까? 참석 투표도 같이 지워져.'), findsOneWidget);
    white();
    await shot(tester, 'delete-event');
    await tap(tester, find.text('그대로 두기'));
    expect(state.eventById('sample-e2'), isNotNull);
    await _back(tester);

    await tap(tester, _tab('코트'));
    await tap(tester, find.byTooltip('내 알림 조건 0개'));
    await tap(tester, find.text('알림 조건 만들기'));
    await tap(tester, find.text('야간'));
    await _back(tester);
    await shot(tester, 'leave-alert');
    await tap(tester, find.text('계속 고치기'));
    expect(find.text('알림 조건 만들기'), findsOneWidget);
  });
}
