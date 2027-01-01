import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../data/app_state.dart';
import '../logic/kst.dart';
import '../logic/slots.dart';
import '../ui/pickers.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'slot_chips.dart';

/// 조건을 고르는 부분. 코트 탭과 알림 조건 만들기가 같이 쓴다.
class QueryFilter extends StatelessWidget {
  const QueryFilter({super.key, required this.query, required this.onChanged});
  final SlotQuery query;
  final ValueChanged<SlotQuery> onChanged;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final q = query;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChoiceRow<DateMode>(
          choices: [
            const Choice(DateMode.weekend, '주말·공휴일', flex: 5),
            const Choice(DateMode.weekday, '주중', flex: 3),
            const Choice(DateMode.dow, '요일', flex: 3),
            Choice(
              DateMode.date,
              q.dateMode == DateMode.date ? q.dateText : '날짜 선택',
              flex: 4,
            ),
          ],
          isSelected: (v) => q.dateMode == v,
          onTap: (v) => v == DateMode.date
              ? _pickDate(context, state)
              : onChanged(q.copyWith(dateMode: v)),
        ),
        if (q.dateMode == DateMode.dow) ...[
          const SizedBox(height: 6),
          ChoiceRow<int>(
            choices: [
              for (final d in const [1, 2, 3, 4, 5, 6, 0])
                Choice(d, dowNames[d]),
            ],
            isSelected: q.dows.contains,
            onTap: (d) {
              final next = {...q.dows};
              if (!next.remove(d)) next.add(d);
              if (next.isEmpty) {
                snack(context, '요일을 하나는 골라 줘');
              } else {
                onChanged(q.copyWith(dows: next));
              }
            },
          ),
        ],
        const SizedBox(height: 6),
        ChoiceRow<TimeMode>(
          choices: [
            const Choice(TimeMode.all, '시간 전체'),
            const Choice(TimeMode.day, '주간'),
            const Choice(TimeMode.night, '야간'),
            Choice(
              TimeMode.hour,
              q.timeMode == TimeMode.hour ? q.timeText : '시간 선택',
            ),
          ],
          isSelected: (v) => q.timeMode == v,
          onTap: (v) => v == TimeMode.hour
              ? _pickHour(context)
              : onChanged(q.copyWith(timeMode: v)),
        ),
        const SizedBox(height: 6),
        ChoiceRow<String>(
          choices: const [
            Choice(SlotQuery.allEnv, '실내외 전체'),
            Choice('실내', '실내'),
            Choice('실외', '실외'),
          ],
          isSelected: (v) => q.env == v,
          onTap: (v) => onChanged(q.withPlace(state.courts, env: v)),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: _PickButton(
                q.districts.isEmpty
                    ? '지역 전체'
                    : q.districts.length == 1
                    ? q.districts.single
                    : '지역 ${q.districts.length}개',
                onTap: () => _pickDistricts(context, state),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _PickButton(
                q.courtIds.length < 2
                    ? q.courtText(state.courts)
                    : '코트 ${q.courtIds.length}곳',
                onTap: () => _pickCourts(context, state),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _pickDate(BuildContext context, AppState state) async {
    final day = await pickDay(
      context,
      initial: query.date ?? state.today,
      first: state.today,
      last: addDays(state.today, 90),
    );
    if (day != null) {
      onChanged(query.copyWith(dateMode: DateMode.date, date: day));
    }
  }

  Future<void> _pickHour(BuildContext context) async {
    final hour = await pickHour(
      context,
      title: '몇 시에 칠까?',
      first: 6,
      last: 21,
      selected: query.timeMode == TimeMode.hour ? query.hour : null,
    );
    if (hour != null) {
      onChanged(query.copyWith(timeMode: TimeMode.hour, hour: hour));
    }
  }

  /// 여러 개를 고르는 창. [button]을 눌렀을 때만 고른 값을 준다.
  Future<Set<String>?> _pickMany(
    BuildContext context,
    String title,
    String button,
    Set<String> initial,
    List<Widget> Function(
      Set<String> picked,
      VoidCallback clear,
      ValueChanged<String> toggle,
    )
    children,
  ) async {
    final picked = {...initial};
    final done = await showSheet<bool>(
      context,
      title: title,
      footer: (context) => FilledButton(
        onPressed: () => Navigator.pop(context, true),
        child: Text(button),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children(
            picked,
            () => setState(picked.clear),
            (v) => setState(() {
              if (!picked.remove(v)) picked.add(v);
            }),
          ),
        ),
      ),
    );
    return done == true ? picked : null;
  }

  Future<void> _pickDistricts(BuildContext context, AppState state) async {
    // 지역과 코트 선택은 빼고 센다.
    final base = query.copyWith(districts: const {}, courtIds: const {});
    final fits = base.courtsIn(state.courts);
    final open = state.find(base);
    final names = {
      for (final c in fits) c.district,
      ...query.districts,
    }.toList()..sort();

    String? count(String name) {
      if (state.slots == null) return null;
      final slots = open.where((s) => s.court.district == name).toList();
      if (slots.isNotEmpty) return countText(slots);
      final courts = fits.where((c) => c.district == name);
      return courts.isNotEmpty &&
              courts.every((c) => !state.slots!.covered.contains(c.id))
          ? '빈자리 정보 없음'
          : '빈자리 없음';
    }

    final picked = await _pickMany(
      context,
      '어느 지역에서 칠까?',
      '이 지역으로 정하기',
      query.districts,
      (picked, clear, toggle) => [
        ChoiceButton(label: '지역 전체', selected: picked.isEmpty, onTap: clear),
        for (var i = 0; i < names.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                for (final j in [i, i + 1]) ...[
                  if (j > i) const SizedBox(width: 6),
                  Expanded(
                    child: j < names.length
                        ? ChoiceButton(
                            label: names[j],
                            detail: count(names[j]),
                            selected: picked.contains(names[j]),
                            onTap: () => toggle(names[j]),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
    if (picked != null) {
      onChanged(query.withPlace(state.courts, districts: picked));
    }
  }

  Future<void> _pickCourts(BuildContext context, AppState state) async {
    final courts = query.copyWith(courtIds: const {}).courtsIn(state.courts);
    final picked = await _pickMany(
      context,
      '어느 코트를 볼까?',
      '이 코트로 정하기',
      query.courtIds,
      (picked, clear, toggle) => [
        ChoiceButton(label: '코트 전체', selected: picked.isEmpty, onTap: clear),
        const SizedBox(height: 8),
        for (final c in courts)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: picked.contains(c.id),
            onChanged: (_) => toggle(c.id),
            title: Text(c.shortName, style: T.body),
            subtitle: Text(
              state.slots?.covered.contains(c.id) ?? true
                  ? c.meta
                  : '빈자리 정보 없음',
              style: T.small,
            ),
          ),
        if (courts.isEmpty) const EmptyBox('조건에 맞는 코트가 없어. 지역이나 실내·실외를 바꿔 봐.'),
      ],
    );
    if (picked != null) onChanged(query.copyWith(courtIds: picked));
  }
}

class _PickButton extends StatelessWidget {
  const _PickButton(this.label, {required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    style: OutlinedButton.styleFrom(
      backgroundColor: Colors.white,
      foregroundColor: C.ink,
      padding: const EdgeInsets.fromLTRB(14, 0, 8, 0),
    ),
    onPressed: onTap,
    child: Row(
      children: [
        Expanded(
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        const Icon(Icons.expand_more, color: C.sub),
      ],
    ),
  );
}
