import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../data/models.dart';
import '../data/weather.dart';
import '../logic/courts.dart';
import '../logic/kst.dart';
import '../logic/openings.dart';
import '../router.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'schedule_forms.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _waitNextMinute();
  }

  /// 시계가 바뀌는 순간(매 분 0초)에 맞춰 다시 그린다.
  void _waitNextMinute() {
    final now = DateTime.now();
    final wait = 60020 - (now.second * 1000 + now.millisecond);
    _timer = Timer(Duration(milliseconds: wait), () {
      AppScope.read(context).weather.refreshIfOld();
      setState(() {});
      _waitNextMinute();
    });
  }

  Future<void> _pull() async {
    final weather = AppScope.read(context).weather;
    await weather.load();
    // 날씨가 지워졌으면 그 자리의 글이 알린다.
    if (mounted && weather.failed && weather.weather != null) {
      snack(context, '새 날씨를 못 받았어. 잠시 뒤에 다시 당겨 줘.');
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final AppScope(:router, :weather) = AppScope.read(context);
    final now = state.now;
    final openings = upcomingOpenings(state.courts, now);
    final daily = dailyCourts(state.courts);
    final events = state.upcomingEvents.take(3).toList();
    final next3 = openings.take(3);
    final hasGuess = [
      for (final o in next3) ...o.courts,
      ...daily,
    ].any((c) => !c.schedule!.confirmed);
    return RefreshIndicator(
      onRefresh: _pull,
      child: ListView(
        key: const PageStorageKey('home'),
        controller: router.scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          _Hero(now: now, weather: weather),
          if (openings.isNotEmpty) _NextBand(openings.first, now),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionTitle('클럽 일정'),
                if (events.isEmpty)
                  EmptyBox(
                    '다가오는 일정이 없어',
                    action: '일정 만들기',
                    onAction: () {
                      router.go(AppRoute.schedule);
                      showEventForm(router.navigatorKey.currentContext!);
                    },
                  )
                else
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (final e in events)
                          _EventRow(
                            e,
                            onTap: () =>
                                router.go(AppRoute.schedule, eventId: e.id),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                const SectionTitle('다가오는 코트 접수'),
                if (hasGuess)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 10),
                    child: WordText('추정은 공고로 확인하지 못한 시각이야.', style: T.small),
                  ),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final o in next3)
                        _Line(
                          left: dayLabel(ymdOf(o.at)),
                          leftSmall: timeLabel(o.at),
                          body: WordText(o.names, style: T.body),
                          guess: o.allGuess,
                          outside: o.courts.length == 1,
                          onTap: () => _openOpening(context, o),
                        ),
                      _Line(
                        left: '매일',
                        leftSmall: '접수',
                        body: WordText(
                          daily.map((c) => c.shortName).join(', '),
                          style: T.body,
                        ),
                        outside: daily.length == 1,
                        onTap: () => _openCourts(context, '매일 접수', daily),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

void _openOpening(BuildContext context, Opening o) =>
    _openCourts(context, '${o.when} 접수 시작', o.courts);

/// 코트가 하나면 예약 사이트를 바로 열고, 여러 개면 고르게 한다.
void _openCourts(BuildContext context, String title, List<Court> courts) {
  if (courts.length == 1) {
    openLink(context, courts.first.bookingUrl);
    return;
  }
  showSheet<void>(
    context,
    title: title,
    builder: (context) => Column(
      children: [
        for (final c in courts)
          LinkRow(
            title: c.shortName,
            subtitle: [
              if (c.schedule!.isDaily)
                '매일 ${c.schedule!.time}에 ${c.schedule!.days}일 뒤 자리 접수'
              else
                c.meta,
              if (!c.schedule!.confirmed) '추정',
            ].join(' · '),
            url: c.bookingUrl,
          ),
      ],
    ),
  );
}

class _Hero extends StatelessWidget {
  const _Hero({required this.now, required this.weather});
  final DateTime now;
  final WeatherController weather;

  static TextStyle _soft(double size) =>
      TextStyle(fontSize: size, height: 1.4, color: const Color(0xFFDCEBE2));

  static const _white = TextStyle(
    color: Colors.white,
    fontWeight: FontWeight.w700,
  );

  @override
  Widget build(BuildContext context) {
    final w = wallOf(now);
    return Container(
      color: C.deep,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 2),
      child: ListenableBuilder(
        listenable: weather,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      timeLabel(now),
                      textScaler: TextScaler.noScaling,
                      style: _white.copyWith(fontSize: 56, height: 1.1),
                    ),
                    Text(
                      '${w.month}월 ${w.day}일 ${dowNames[w.weekday % 7]}요일',
                      style: _soft(15),
                    ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(child: _current()),
              ],
            ),
            _hours(),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFC9DDD1),
                  padding: EdgeInsets.zero,
                  textStyle: const TextStyle(fontFamily: appFont, fontSize: 12),
                ),
                onPressed: () => openLink(context, 'https://open-meteo.com/'),
                child: const Text('날씨 Open-Meteo'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool get _failed => weather.failed && !weather.loading;

  /// 날씨가 있을 때, 불러올 때, 실패했을 때의 높이가 같게 [sample]만큼 비워 둔다.
  Widget _sameHeight({required Widget sample, required Widget child}) => Stack(
    children: [
      Visibility(
        visible: false,
        maintainSize: true,
        maintainAnimation: true,
        maintainState: true,
        child: sample,
      ),
      if (weather.weather == null) Positioned.fill(child: child) else child,
    ],
  );

  /// 날씨가 오기 전에 보이는 상자
  static const _box = DecoratedBox(
    decoration: BoxDecoration(
      color: C.green,
      borderRadius: BorderRadius.all(Radius.circular(6)),
    ),
  );

  Widget _current() {
    Widget column(String temp, String text, String rain) => Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        // 남은 폭을 다 써서 오른쪽에 맞춘다.
        const SizedBox(width: double.infinity),
        Text(temp, style: _white.copyWith(fontSize: 36)),
        Text(text, style: _soft(14), textAlign: TextAlign.end),
        Text(rain, style: _soft(14), textAlign: TextAlign.end),
      ],
    );
    final data = weather.weather;
    final rain = data?.rainAt(now);
    return _sameHeight(
      sample: column('0°', '맑음', '비 올 확률 0%'),
      child: data != null
          ? column(
              '${data.temp}°',
              data.text,
              rain == null ? '' : '비 올 확률 $rain%',
            )
          : _failed
          ? const SizedBox.shrink()
          : const Align(
              alignment: Alignment.centerRight,
              child: SizedBox(width: 96, height: 56, child: _box),
            ),
    );
  }

  Widget _hours() {
    Widget column(String hour, String temp, String rain) => Column(
      children: [
        Text(hour, style: _soft(12)),
        Text(temp, style: _white.copyWith(fontSize: 15, height: 1.5)),
        // 큰 글자에서 100%가 두 줄이 되지 않게 줄인다.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(rain, style: _soft(12)),
          ),
        ),
      ],
    );
    final data = weather.weather;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: _sameHeight(
        sample: column('0시', '0°', '-'),
        child: data != null
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final h in data.next6(now))
                    Expanded(
                      child: column(
                        '${int.parse(h.time.substring(11, 13))}시',
                        '${h.temp}°',
                        h.rain == null ? '-' : '비 ${h.rain}%',
                      ),
                    ),
                ],
              )
            : _failed
            ? Row(
                children: [
                  Expanded(
                    child: WordText('날씨를 못 불러왔어. 다시 눌러 줘.', style: _soft(14)),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Color(0xFF7FA38D)),
                    ),
                    onPressed: weather.load,
                    child: const Text('다시 시도'),
                  ),
                ],
              )
            : Semantics(
                container: true,
                label: '날씨 불러오는 중',
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < 6; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      const Expanded(child: _box),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}

class _NextBand extends StatelessWidget {
  const _NextBand(this.opening, this.now);
  final Opening opening;
  final DateTime now;

  @override
  Widget build(BuildContext context) => Material(
    color: C.ball,
    child: InkWell(
      onTap: () => _openOpening(context, opening),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      text: '다음 접수까지 ',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: C.deep,
                      ),
                      children: [
                        TextSpan(
                          text: remainLabel(opening.at.difference(now)),
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  WordText(
                    '${opening.names} · ${opening.when}'
                    '${opening.allGuess ? ' 추정' : ''}',
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.4,
                      color: C.deep,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _GoIcon(outside: opening.courts.length == 1, color: C.deep),
          ],
        ),
      ),
    ),
  );
}

class _EventRow extends StatelessWidget {
  const _EventRow(this.event, {required this.onTap});
  final ClubEvent event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Line(
    left: dayLabel(event.date),
    leftSmall: event.time.split(' ~ ').first,
    onTap: onTap,
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          event.title,
          style: T.bodyBold,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        WordText(
          event.goText,
          before: '${event.place} · ',
          style: T.small,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    ),
  );
}

/// 누르면 앱 밖으로 나가는지, 앱 안에서 열리는지 알리는 아이콘
class _GoIcon extends StatelessWidget {
  const _GoIcon({required this.outside, this.color = C.sub});
  final bool outside;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 24,
    child: outside
        ? Center(child: Icon(Icons.open_in_new, size: 20, color: color))
        : Icon(Icons.chevron_right, color: color),
  );
}

/// 왼쪽에 날짜와 시각, 오른쪽에 내용을 두는 줄
class _Line extends StatelessWidget {
  const _Line({
    required this.left,
    required this.leftSmall,
    required this.body,
    required this.onTap,
    this.guess = false,
    this.outside = false,
  });
  final String left, leftSmall;
  final Widget body;
  final bool guess, outside;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      child: Row(
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 78),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(left, style: T.strong),
                Text(leftSmall, style: T.small),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: body),
          if (guess) ...[
            const SizedBox(width: 8),
            const Tag.guess(),
            const SizedBox(width: 4),
          ],
          _GoIcon(outside: outside),
        ],
      ),
    ),
  );
}
