import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../logic/kst.dart';
import '../ui/pickers.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'form_sheet.dart';

const localOnlyText = '지금은 이 휴대폰에만 저장돼. 다른 클럽원은 못 봐.';

/// [voting]은 투표하려는데 이름이 없을 때
Future<void> showNameForm(BuildContext context, {bool voting = false}) =>
    openSheet<void>(context, (_) => _NameForm(voting: voting));

void showEventForm(BuildContext context) {
  if (AppScope.read(context).state.events.length >= maxItems) {
    snack(context, '일정은 $maxItems개까지야. 지난 일정을 지워 줘.');
    return;
  }
  openSheet<void>(context, (_) => const _EventForm());
}

void showNoticeForm(BuildContext context) {
  if (AppScope.read(context).state.notices.length >= maxItems) {
    snack(context, '글은 $maxItems개까지야. 지난 글을 지워 줘.');
    return;
  }
  openSheet<void>(context, (_) => const _NoticeForm());
}

/// 오늘부터 1년 뒤까지 고른다.
Future<String?> _pickDay(
  BuildContext context,
  AppState state,
  String initial,
) => pickDay(
  context,
  initial: initial,
  first: state.today,
  last: addDays(state.today, 365),
);

const _localOnly = Padding(
  padding: EdgeInsets.only(bottom: 12),
  child: WordText(localOnlyText, style: T.small),
);

class _NameForm extends StatefulWidget {
  const _NameForm({required this.voting});
  final bool voting;

  @override
  State<_NameForm> createState() => _NameFormState();
}

class _NameFormState extends FormSheetState<_NameForm> {
  late final TextEditingController _name;

  @override
  void init() => _name = newText(state.myName);

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) return fail(_name, '이름을 적어 줘');
    state.setMyName(name);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => sheet(
    title: widget.voting ? '참석 명단에 적을 이름을 알려 줘' : '이름 바꾸기',
    button: widget.voting ? '이 이름으로 투표하기' : '이 이름으로 바꾸기',
    onSave: _save,
    children: [
      input(
        _name,
        label: '이름',
        hint: '클럽에서 쓰는 이름',
        maxLength: maxName,
        autofocus: true,
      ),
    ],
  );
}

class _EventForm extends StatefulWidget {
  const _EventForm();

  @override
  State<_EventForm> createState() => _EventFormState();
}

class _EventFormState extends FormSheetState<_EventForm> {
  late final TextEditingController _title, _place, _cap;
  late String _date;
  int _start = 19, _end = 21;

  /// 끝을 직접 고를 때만 바뀐다. 24시에 걸려 짧아진 것은 기억하지 않는다.
  int _length = 2;

  /// 날짜 칸의 오류를 찾는 이름
  static const _dateField = 'date';

  static String _time(int hour) => '${pad2(hour)}:00';

  String get _nowTime => timeLabel(state.now);

  @override
  List<Object?> get picked => [_date, _start, _end];

  @override
  void init() {
    _title = newText();
    _place = newText();
    _cap = newText();
    _date = _nowTime.compareTo(_time(_start)) < 0
        ? state.today
        : addDays(state.today, 1);
  }

  Future<void> _pickDate() async {
    final d = await _pickDay(context, state, _date);
    if (d == null || !mounted) return;
    setState(() => _date = d);
    clearError(_dateField);
  }

  Future<void> _pickStart() async {
    final h = await pickHour(
      context,
      title: '몇 시에 시작해?',
      first: 6,
      last: 23,
      selected: _start,
    );
    if (h == null || !mounted) return;
    setState(() {
      _start = h;
      _end = min(h + _length, 24);
    });
    clearError(_dateField);
  }

  Future<void> _pickEnd() async {
    final h = await pickHour(
      context,
      title: '몇 시에 끝나?',
      first: _start + 1,
      last: 24,
      selected: _end,
    );
    if (h == null || !mounted) return;
    setState(() {
      _end = h;
      _length = h - _start;
    });
    clearError(_dateField);
  }

  void _save() {
    final title = _title.text.trim(), place = _place.text.trim();
    final cap = _cap.text.trim();
    if (title.isEmpty) return fail(_title, '제목을 적어 줘');
    if ('$_date ${_time(_end)}'.compareTo('${state.today} $_nowTime') <= 0) {
      return fail(_dateField, '이미 끝난 시각이야. 날짜나 시각을 바꿔 줘.');
    }
    if (place.isEmpty) return fail(_place, '코트 장소를 적어 줘');
    if (cap.isNotEmpty && (int.tryParse(cap) ?? 0) < 1) {
      return fail(_cap, '정원은 숫자로 적어 줘');
    }
    state.addEvent(
      title: title,
      date: _date,
      time: '${_time(_start)} ~ ${_time(_end)}',
      place: place,
      cap: cap,
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => sheet(
    title: '일정 만들기',
    button: '일정 만들기',
    onSave: _save,
    children: [
      _localOnly,
      input(_title, label: '제목', hint: '예: 토요일 서울숲 모임', maxLength: maxTitle),
      PickerField(
        key: keyOf(_dateField),
        label: '날짜',
        value: dayLabel(_date),
        error: errorOf(_dateField),
        onTap: _pickDate,
      ),
      Row(
        children: [
          Expanded(
            child: PickerField(
              label: '시작',
              value: _time(_start),
              onTap: _pickStart,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: PickerField(label: '끝', value: _time(_end), onTap: _pickEnd),
          ),
        ],
      ),
      input(_place, label: '코트 장소', hint: '예: 서울숲 1코트', maxLength: maxPlace),
      input(
        _cap,
        label: '정원 (선택)',
        hint: '예: 4',
        maxLength: maxCap,
        keyboardType: TextInputType.number,
      ),
    ],
  );
}

class _NoticeForm extends StatefulWidget {
  const _NoticeForm();

  @override
  State<_NoticeForm> createState() => _NoticeFormState();
}

class _NoticeFormState extends FormSheetState<_NoticeForm> {
  late final TextEditingController _author, _content;
  String _type = '양도표', _date = '';

  @override
  List<Object?> get picked => [_type, _date];

  @override
  void init() {
    _author = newText(state.myName);
    _content = newText();
  }

  void _save() {
    final content = _content.text.trim();
    if (content.isEmpty) return fail(_content, '내용을 적어 줘');
    state.addNotice(
      type: _type,
      date: _date,
      author: _author.text.trim(),
      content: content,
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => sheet(
    title: '양도·취소표 올리기',
    button: '양도·취소표 올리기',
    onSave: _save,
    children: [
      _localOnly,
      ChoiceRow<String>(
        choices: [for (final t in noticeTypes) Choice(t, t)],
        isSelected: (v) => v == _type,
        onTap: (v) => setState(() => _type = v),
      ),
      const SizedBox(height: 12),
      input(
        _content,
        label: '내용',
        hint: '예: 토요일 14~16시 1자리 양도',
        maxLength: maxContent,
        maxLines: 3,
      ),
      PickerField(
        label: '날짜 (선택)',
        value: _date.isEmpty ? '날짜 고르기' : dayLabel(_date),
        clearLabel: '날짜 지우기',
        onClear: _date.isEmpty ? null : () => setState(() => _date = ''),
        onTap: () async {
          final d = await _pickDay(
            context,
            state,
            _date.isEmpty ? state.today : _date,
          );
          if (d != null && mounted) setState(() => _date = d);
        },
      ),
      input(_author, label: '올린 사람', hint: '비우면 익명', maxLength: maxName),
    ],
  );
}
