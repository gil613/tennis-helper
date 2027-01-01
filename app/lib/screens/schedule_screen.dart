import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../logic/kst.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'schedule_forms.dart';

class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key, required this.tab});

  /// 0은 일정, 1은 양도·취소표
  final int tab;

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  bool _pastOpen = false;

  @override
  void initState() {
    super.initState();
    // 홈에서 누른 일정이 있으면 바로 연다.
    final id = AppScope.read(context).router.takeEventToOpen();
    if (id != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showEventDetail(context, id);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final router = AppScope.read(context).router;
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Column(
              children: [
                const PageTitle('일정'),
                SwitchBar(
                  labels: const ['일정', '양도·취소표'],
                  index: widget.tab,
                  onTap: (i) => router.scheduleTab = i,
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              key: PageStorageKey('schedule${widget.tab}'),
              controller: router.scroll,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                const WordText(localOnlyText, style: T.small),
                const SampleBar(),
                const SizedBox(height: 8),
                ...(widget.tab == 0 ? _events(state) : _notices(state)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _events(AppState state) {
    final next = state.upcomingEvents, past = state.pastEvents;
    return [
      if (next.isEmpty) const EmptyBox('다가오는 일정이 없어'),
      for (final e in next) _EventCard(e),
      if (past.isNotEmpty)
        FoldRow(
          title: '지난 일정',
          count: '${past.length}개',
          open: _pastOpen,
          onTap: () => setState(() => _pastOpen = !_pastOpen),
        ),
      if (_pastOpen)
        for (final e in past) _EventCard(e, past: true),
    ];
  }

  List<Widget> _notices(AppState state) => [
    if (state.notices.isEmpty) const EmptyBox('올라온 양도·취소표가 없어'),
    for (final n in state.notices)
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: AppCard(
          padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Tag(n.type),
                    const SizedBox(height: 6),
                    Text(n.content, style: T.strong),
                    Text(
                      [
                        if (n.date.isNotEmpty) dayLabel(n.date),
                        n.author,
                      ].join(' · '),
                      style: T.small,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: '삭제',
                icon: const Icon(Icons.delete_outline, color: C.sub),
                onPressed: () async {
                  if (await confirm(context, '이 글을 지울까?')) {
                    state.deleteNotice(n.id);
                  }
                },
              ),
            ],
          ),
        ),
      ),
  ];
}

/// 예시가 남아 있을 때만 보인다.
class SampleBar extends StatelessWidget {
  const SampleBar({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (!state.hasSamples) return const SizedBox.shrink();
    return Row(
      children: [
        const Expanded(child: WordText('(예시)는 연습용이야', style: T.small)),
        TextButton(
          onPressed: () async {
            if (await confirm(context, '일정, 양도·취소표, 전적의 예시를 모두 지울까?')) {
              state.clearSamples();
            }
          },
          child: const Text('예시 지우기'),
        ),
      ],
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard(this.event, {this.past = false});
  final ClubEvent event;
  final bool past;

  @override
  Widget build(BuildContext context) {
    final mine = event.statusOf(AppScope.of(context).myName);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        onTap: () => showEventDetail(context, event.id),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    dayLabel(event.date),
                    style: T.section.copyWith(color: past ? C.sub : C.green),
                  ),
                ),
                WordText(event.goText, style: T.bodyBold),
              ],
            ),
            const SizedBox(height: 4),
            Text(event.title, style: T.strong),
            Text('${event.time} · ${event.place}', style: T.small),
            if (!past) ...[
              const SizedBox(height: 12),
              ChoiceRow<String>(
                choices: [for (final s in rsvpStatuses) Choice(s, s)],
                isSelected: (v) => v == mine,
                onTap: (v) => _vote(context, event.id, v),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 이름은 처음 투표할 때 한 번만 묻는다.
Future<void> _vote(BuildContext context, String eventId, String status) async {
  final state = AppScope.read(context).state;
  if (state.myName.isEmpty) await showNameForm(context, voting: true);
  if (state.myName.isNotEmpty) state.vote(eventId, status);
}

void showEventDetail(BuildContext context, String id) {
  final event = AppScope.read(context).state.eventById(id);
  if (event == null) return;
  showSheet<void>(
    context,
    title: event.title,
    plainTitle: true,
    builder: (_) => _EventDetail(id),
  );
}

class _EventDetail extends StatelessWidget {
  const _EventDetail(this.id);
  final String id;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final e = state.eventById(id);
    if (e == null) return const SizedBox.shrink();
    final name = state.myName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${dayLabel(e.date)} ${e.time}', style: T.strong),
        WordText(e.goText, before: '${e.place} · ', style: T.body),
        const SizedBox(height: 16),
        ChoiceRow<String>(
          choices: [for (final s in rsvpStatuses) Choice(s, s)],
          isSelected: (v) => v == e.statusOf(name),
          onTap: (v) => _vote(context, id, v),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  name.isEmpty ? '투표할 때 이름을 물어볼게' : '내 이름: $name',
                  style: T.small,
                ),
              ),
              if (name.isNotEmpty)
                TextButton(
                  onPressed: () => showNameForm(context),
                  child: const Text('이름 바꾸기'),
                ),
            ],
          ),
        ),
        if (e.rsvps.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text('아직 투표한 사람이 없어', style: T.small),
          ),
        for (final s in rsvpStatuses)
          if (e.count(s) > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$s ${e.count(s)}명', style: T.bodyBold),
                  Text(
                    [
                      for (final r in e.rsvps)
                        if (r.status == s) r.name,
                    ].join(', '),
                    style: T.body,
                  ),
                ],
              ),
            ),
        OutlinedButton(
          style: OutlinedButton.styleFrom(foregroundColor: C.danger),
          onPressed: () async {
            final nav = Navigator.of(context);
            if (await confirm(context, '이 일정을 지울까? 참석 투표도 같이 지워져.')) {
              nav.pop();
              state.deleteEvent(id);
            }
          },
          child: const Text('일정 삭제'),
        ),
      ],
    );
  }
}
