import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../data/models.dart';
import '../logic/kst.dart';
import '../ui/pickers.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'form_sheet.dart';
import 'schedule_screen.dart' show SampleBar;

/// [old]를 주면 그 기록을 고친다.
void showMatchForm(BuildContext context, [MatchLog? old]) =>
    openSheet<void>(context, (_) => _MatchForm(old));

class MatchesScreen extends StatelessWidget {
  const MatchesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final list = state.sortedMatches;
    return SafeArea(
      bottom: false,
      child: ListView(
        key: const PageStorageKey('matches'),
        controller: AppScope.read(context).router.scroll,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          const PageTitle('전적'),
          if (list.isNotEmpty) _Record(list),
          const SampleBar(),
          const SizedBox(height: 8),
          if (list.isEmpty) const EmptyBox('아직 기록한 경기가 없어'),
          for (final m in list)
            _MatchCard(m, onTap: () => showMatchForm(context, m)),
          const SizedBox(height: 8),
          const SectionTitle('영상 드라이브'),
          _drive(context, state.driveUrl),
        ],
      ),
    );
  }

  Widget _drive(BuildContext context, String url) {
    void edit() => openSheet<void>(context, (_) => const _DriveForm());
    if (url.isEmpty) {
      return EmptyBox(
        '영상 폴더 주소를 저장해 둬',
        action: '주소 넣기',
        onAction: edit,
        outlined: true,
      );
    }
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () => openLink(context, url),
            child: const Text('드라이브 열기'),
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton(onPressed: edit, child: const Text('주소 바꾸기')),
      ],
    );
  }
}

class _Record extends StatelessWidget {
  const _Record(this.list);

  /// 최근 경기부터
  final List<MatchLog> list;

  @override
  Widget build(BuildContext context) {
    final wins = list.where((m) => m.result == '승').length;
    final losses = list.where((m) => m.result == '패').length;
    final played = wins + losses;
    return AppCard(
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '$wins승 $losses패',
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                    color: C.green,
                  ),
                ),
              ),
              Text(
                played == 0 ? '승률 -' : '승률 ${(wins * 100 / played).round()}%',
                style: T.section,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(child: Text('최근 5경기', style: T.small)),
              for (final m in list.take(5))
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: _ResultMark(m.result, size: 28),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ResultMark extends StatelessWidget {
  const _ResultMark(this.result, {this.size = 40});
  final String result;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (fill, text) = switch (result) {
      '승' => (C.green, Colors.white),
      '패' => (C.dangerFill, C.danger),
      _ => (C.line, C.ink),
    };
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(size / 4),
      ),
      child: Text(
        result.substring(0, 1),
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontSize: size * .45,
          height: 1.2,
          fontWeight: FontWeight.w700,
          color: text,
        ),
      ),
    );
  }
}

class _MatchCard extends StatelessWidget {
  const _MatchCard(this.match, {required this.onTap});
  final MatchLog match;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ResultMark(match.result),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(match.score, style: T.section),
                    const SizedBox(height: 2),
                    Text(
                      [
                        dayLabel(match.date),
                        if (match.opponent.isNotEmpty) match.opponent,
                      ].join(' · '),
                      style: T.small,
                    ),
                    Text(match.court, style: T.small),
                  ],
                ),
              ),
              const Icon(Icons.edit_outlined, size: 20, color: C.sub),
            ],
          ),
          if (match.note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(match.note, style: T.body),
          ],
          if (safeUri(match.video) != null) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => openLink(context, match.video),
              child: const Text('영상 열기'),
            ),
          ],
        ],
      ),
    ),
  );
}

class _MatchForm extends StatefulWidget {
  const _MatchForm(this.old);

  /// 고칠 기록. 새로 만들 때는 null
  final MatchLog? old;

  @override
  State<_MatchForm> createState() => _MatchFormState();
}

class _MatchFormState extends FormSheetState<_MatchForm> {
  late final MatchLog? _old = widget.old;
  late final TextEditingController _court, _opponent, _score, _video, _note;
  late String _date, _result;

  /// 선택 칸을 펼쳤는지
  late bool _more;

  @override
  List<Object?> get picked => [_date, _result];

  @override
  void init() {
    _score = newText(_old?.score);
    _court = newText(_old?.court);
    _opponent = newText(_old?.opponent);
    _note = newText(_old?.note);
    _video = newText(_old?.video);
    _date = _old?.date ?? state.today;
    _result = _old?.result ?? '승';
    _more = [_opponent, _note, _video].any((c) => c.text.isNotEmpty);
  }

  void _save() {
    final court = _court.text.trim(), score = _score.text.trim();
    final video = _video.text.trim();
    if (score.isEmpty) return fail(_score, '스코어를 적어 줘');
    if (court.isEmpty) return fail(_court, '코트 장소를 적어 줘');
    if (video.isNotEmpty && safeUri(video) == null) {
      _more = true;
      return fail(_video, '영상 주소는 https:// 로 시작해야 해');
    }
    state.saveMatch(
      MatchLog(
        id: _old?.id ?? state.newId(),
        date: _date,
        court: court,
        opponent: _opponent.text.trim(),
        score: score,
        result: _result,
        video: video,
        note: _note.text.trim(),
        sample: _old?.sample ?? false,
      ),
    );
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final nav = Navigator.of(context);
    if (await confirm(context, '이 기록을 지울까?')) {
      nav.pop();
      state.deleteMatch(_old!.id);
    }
  }

  @override
  Widget build(BuildContext context) => sheet(
    title: _old == null ? '경기 기록하기' : '기록 고치기',
    button: _old == null ? '경기 기록 저장하기' : '바꾼 기록 저장하기',
    onSave: _save,
    children: [
      ChoiceRow<String>(
        choices: [for (final r in matchResults) Choice(r, r)],
        isSelected: (v) => v == _result,
        onTap: (v) => setState(() => _result = v),
      ),
      const SizedBox(height: 12),
      input(_score, label: '스코어', hint: '예: 6-4, 4-6'),
      PickerField(
        label: '경기 날짜',
        value: dayLabel(_date),
        onTap: () async {
          final d = await pickDay(
            context,
            initial: _date,
            first: '2015-01-01',
            last: state.today,
          );
          if (d != null && mounted) setState(() => _date = d);
        },
      ),
      input(_court, label: '코트 장소', hint: '예: 손기정체육공원'),
      FoldRow(
        title: '더 적기 (선택)',
        count: '',
        open: _more,
        onTap: () => setState(() => _more = !_more),
      ),
      if (_more) ...[
        input(_opponent, label: '상대 / 파트너 (선택)', hint: '예: 민수 (복식)'),
        input(_note, label: '복기 (선택)', hint: '예: 세컨드 서브가 짧았어', maxLines: 3),
        input(
          _video,
          label: '영상 주소 (선택)',
          hint: 'https://',
          keyboardType: TextInputType.url,
        ),
      ],
      if (_old != null)
        Padding(
          // 아래에 고정된 저장 단추와 떨어뜨려 잘못 누르지 않게 한다.
          padding: const EdgeInsets.only(bottom: 8),
          child: TextButton(
            style: TextButton.styleFrom(foregroundColor: C.danger),
            onPressed: _delete,
            child: const Text('기록 삭제'),
          ),
        ),
    ],
  );
}

class _DriveForm extends StatefulWidget {
  const _DriveForm();

  @override
  State<_DriveForm> createState() => _DriveFormState();
}

class _DriveFormState extends FormSheetState<_DriveForm> {
  late final TextEditingController _url;

  @override
  void init() => _url = newText(state.driveUrl);

  void _save() {
    final url = _url.text.trim();
    if (url.isNotEmpty && safeUri(url) == null) {
      return fail(_url, 'https:// 로 시작하는 주소를 넣어 줘');
    }
    state.setDriveUrl(url);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => sheet(
    title: '영상 드라이브 주소',
    button: '주소 저장하기',
    onSave: _save,
    children: [
      input(
        _url,
        label: '주소 (비우면 지워져)',
        hint: 'https://drive.google.com/...',
        maxLength: maxUrl,
        keyboardType: TextInputType.url,
      ),
    ],
  );
}
