import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../data/app_state.dart';
import '../logic/courts.dart';
import '../logic/kst.dart';
import '../logic/slots.dart';
import '../router.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'alerts_screen.dart';
import 'court_cards.dart';
import 'query_filter.dart';
import 'slot_chips.dart';

enum _Extra { paused, check, noData }

/// 코트 탭. 필터는 하나이고 결과를 날짜별 또는 코트별로 본다.
class CourtsScreen extends StatefulWidget {
  const CourtsScreen({super.key, required this.byCourt});
  final bool byCourt;

  @override
  State<CourtsScreen> createState() => _CourtsScreenState();
}

class _CourtsScreenState extends State<CourtsScreen> {
  final _open = <_Extra>{};
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // 열어 둔 동안에도 시작한 자리와 시각 문구를 1분마다 고친다.
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh(AppState state) async {
    final ok = await state.refreshSlots();
    if (!ok && mounted) snack(context, '새 빈자리를 못 받았어. 잠시 뒤에 새로고침을 눌러 줘.');
  }

  /// 당겨서 새로 받는다. 받는 중에는 시각 줄이 알리므로 둥근 표시는 바로 닫는다.
  Future<void> _pull(AppState state) async {
    if (state.refreshing || state.slotStatus == LoadState.loading) return;
    unawaited(
      state.slotStatus == LoadState.failed
          ? state.loadSlots()
          : _refresh(state),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final router = AppScope.read(context).router;
    final ready = state.slotStatus == LoadState.ready;
    final open = state.find(state.query);
    final rows = <WidgetBuilder>[
      (_) => QueryFilter(query: state.query, onChanged: state.setQuery),
      if (ready) (_) => _Summary(state, open, onRefresh: () => _refresh(state)),
      if (state.slotStatus == LoadState.failed)
        (_) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: EmptyBox(
            '빈자리를 못 불러왔어. 코트별 보기에서 예약 사이트를 열 수 있어.',
            action: '다시 시도',
            onAction: state.loadSlots,
          ),
        ),
      (_) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 8),
        child: SwitchBar(
          labels: const ['날짜별', '코트별'],
          index: widget.byCourt ? 1 : 0,
          onTap: (i) =>
              router.go(i == 0 ? AppRoute.courts : AppRoute.courtList),
        ),
      ),
      if (widget.byCourt)
        ..._byCourt(state, open)
      else if (ready)
        ..._byDay(state, open)
      else if (state.slotStatus == LoadState.loading)
        (_) => const LoadingBox('빈자리 불러오는 중'),
    ];
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: PageTitle(
              '코트',
              trailing: IconButton(
                tooltip: '내 알림 조건 ${state.alerts.length}개',
                onPressed: () => openAlerts(router),
                icon: Badge.count(
                  count: state.alerts.length,
                  isLabelVisible: state.alerts.isNotEmpty,
                  backgroundColor: C.ball,
                  textColor: C.deep,
                  child: const Icon(
                    Icons.notifications_outlined,
                    color: C.deep,
                    size: 28,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            // 보이는 줄만 그린다.
            child: RefreshIndicator(
              onRefresh: () => _pull(state),
              child: ListView.builder(
                key: const PageStorageKey('courts'),
                controller: router.scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                itemCount: rows.length,
                itemBuilder: (context, i) => rows[i](context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---- 코트별 ----

  List<WidgetBuilder> _byCourt(AppState state, List<Slot> open) {
    final q = state.query;
    final slots = <Court, List<Slot>>{};
    for (final s in open) {
      slots.putIfAbsent(s.court, () => []).add(s);
    }
    final paused = <Court, int>{};
    for (final s in state.find(q, state: 'paused')) {
      paused.update(s.court, (n) => n + 1, ifAbsent: () => 1);
    }
    final courts = q.courtsIn(state.courts);
    return [
      if (courts.isEmpty) (_) => _emptyBox(state),
      for (final c in [
        ...courts.where(slots.containsKey),
        ...courts.where((c) => !slots.containsKey(c)),
      ])
        (_) => CourtCard(
          c,
          state,
          open: slots[c] ?? const [],
          paused: paused[c] ?? 0,
        ),
      (_) => const SectionTitle('예약 사이트'),
      for (final site in bookingSites) (_) => SiteRow(site),
    ];
  }

  // ---- 날짜별 ----

  String _emptyText(AppState state) {
    final courts = state.query.courtsIn(state.courts);
    if (courts.isEmpty) return '조건에 맞는 코트가 없어. 지역이나 실내·실외를 바꿔 봐.';
    if (state.uncovered(state.query).length == courts.length) {
      return '이 코트는 빈자리 정보가 없어. 아래에서 예약 사이트를 열어 봐.';
    }
    return '조건에 맞는 빈자리가 없어. 날짜나 시간을 바꿔 봐.';
  }

  Widget _emptyBox(AppState state) {
    const first = SlotQuery();
    return EmptyBox(
      _emptyText(state),
      action: state.query.sameAs(first) ? null : '필터 처음으로',
      onAction: () => state.setQuery(first),
      outlined: true,
    );
  }

  List<WidgetBuilder> _byDay(AppState state, List<Slot> open) {
    final q = state.query;
    final paused = state.find(q, state: 'paused');
    final check = state.find(q, state: 'check');
    final unknown = [
      for (final c in q.courtsIn(state.courts))
        if (state.slots!.checkCourts.contains(c.id)) c,
    ];
    final checkCourts = courtCount(check) + unknown.length;
    final noData = state.uncovered(q);
    // 볼 것이 이 묶음뿐이면 펼쳐 둔다. 조건을 바꾸면 처음으로 돌아간다.
    final onlyNoData =
        noData.isNotEmpty && noData.length == q.courtsIn(state.courts).length;
    final noDataOpen = state.folds['noData'] ?? true;
    return [
      if (open.isEmpty)
        (_) => _emptyBox(state)
      else
        ..._days(state, 'open', open, T.section),
      (_) => const SizedBox(height: 16),
      ..._group(
        _Extra.paused,
        '예약이 잠시 멈춘 자리',
        countText(paused),
        _days(state, 'paused', paused, T.bodyBold),
      ),
      ..._group(
        _Extra.check,
        '확인이 필요한 자리',
        check.isEmpty
            ? '$checkCourts곳'
            : '${comma.format(check.length)}자리 · $checkCourts곳',
        [
          for (final c in unknown)
            (_) => LinkRow(
              title: c.shortName,
              subtitle: checkCourtText,
              sentence: true,
              url: c.bookingUrl,
            ),
          ..._days(state, 'check', check, T.bodyBold),
        ],
      ),
      ..._group(
        _Extra.noData,
        '빈자리 정보가 없는 코트',
        '${noData.length}곳',
        [
          for (final c in noData)
            (_) => LinkRow(
              title: c.shortName,
              subtitle: c.bookingIsMap ? '네이버 지도에서 확인해 줘' : c.meta,
              sentence: c.bookingIsMap,
              url: c.bookingUrl,
            ),
        ],
        unfolded: onlyNoData ? noDataOpen : null,
        onTap: () => state.setFold('noData', !noDataOpen),
      ),
    ];
  }

  /// 접힌 묶음. 내용이 없으면 숨긴다.
  /// [unfolded]를 주면 부른 쪽이 [onTap]에서 접고 편다.
  List<WidgetBuilder> _group(
    _Extra id,
    String title,
    String count,
    List<WidgetBuilder> children, {
    bool? unfolded,
    VoidCallback? onTap,
  }) {
    if (children.isEmpty) return const [];
    final open = unfolded ?? _open.contains(id);
    return [
      (_) => FoldRow(
        title: title,
        titleStyle: T.section,
        count: count,
        open: open,
        onTap: unfolded != null
            ? onTap!
            : () => setState(() {
                if (!_open.remove(id)) _open.add(id);
              }),
      ),
      if (open) ...children,
    ];
  }

  /// 날짜마다 접고 펴는 줄과 코트 카드
  List<WidgetBuilder> _days(
    AppState state,
    String kind,
    List<Slot> slots,
    TextStyle titleStyle,
  ) {
    final groups = groupByCourtDay(slots);
    final first = firstOpenDays(groups);
    final byDay = <String, List<Slot>>{};
    for (final s in slots) {
      byDay.putIfAbsent(s.day, () => []).add(s);
    }
    final cards = <String, List<CourtDay>>{};
    for (final g in groups) {
      cards.putIfAbsent(g.day, () => []).add(g);
    }
    return [
      for (final MapEntry(key: day, value: list) in byDay.entries)
        ...() {
          final key = '$kind|$day';
          final unfolded = state.folds[key] ?? first.contains(day);
          final holiday = state.courts.holidays.contains(day);
          return <WidgetBuilder>[
            (_) => FoldRow(
              title: dayLabel(day) + (holiday ? ' 공휴일' : ''),
              titleStyle: titleStyle,
              count: countText(list),
              open: unfolded,
              onTap: () => state.setFold(key, !unfolded),
            ),
            if (unfolded)
              for (final g in cards[day]!) (_) => CourtDayCard(g),
          ];
        }(),
    ];
  }
}

class _Summary extends StatelessWidget {
  const _Summary(this.state, this.open, {required this.onRefresh});
  final AppState state;
  final List<Slot> open;
  final VoidCallback onRefresh;

  /// 저장할 수 있는 코트가 하나라도 있는지. 맞는 코트가 없을 때도 false
  bool get _canSave =>
      state.uncovered(state.query).length <
      state.query.courtsIn(state.courts).length;

  void _save(BuildContext context) {
    final router = AppScope.read(context).router;
    final problem = state.saveAlert(state.query);
    if (problem != null) {
      snack(context, problem);
      return;
    }
    snack(
      context,
      '조건을 저장했어. 알림은 아직 안 와. 준비 중이야.',
      action: SnackBarAction(
        label: '내 조건 보기',
        onPressed: () => openAlerts(router),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  countText(open),
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    color: C.green,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            // 숨겨도 줄 높이는 그대로 둔다.
            Visibility(
              visible: _canSave,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: OutlinedButton(
                onPressed: () => _save(context),
                child: const Text('조건 저장', semanticsLabel: '이 조건 저장, 알림은 준비 중'),
              ),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: WordText(
                state.refreshing
                    ? '새 빈자리를 찾는 중이야. 조금 걸릴 수 있어.'
                    : state.slotTimeText,
                style: T.small,
              ),
            ),
            const SizedBox(width: 8),
            if (state.refreshing)
              Semantics(
                label: '새 데이터 받는 중',
                child: const SizedBox(
                  width: 84,
                  height: 48,
                  child: Center(
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                  ),
                ),
              )
            else
              TextButton(onPressed: onRefresh, child: const Text('새로고침')),
          ],
        ),
      ],
    ),
  );
}
