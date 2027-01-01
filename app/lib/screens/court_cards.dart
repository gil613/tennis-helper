import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../logic/courts.dart';
import '../logic/kst.dart';
import '../logic/openings.dart';
import '../logic/slots.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'slot_chips.dart';

/// 이름과 주소. site/app.js의 SITES
const bookingSites = [
  ('매헌시민의숲 (네이버예약)', 'https://booking.naver.com/booking/10/bizes/210031'),
  (
    '용산어린이정원',
    'https://yongsanparkstory.kr/sports_field_reserve?pg_gubun=main&no=6',
  ),
  (
    '서울시 공공서비스예약',
    'https://yeyak.seoul.go.kr/web/search/selectPageListDetailSearchImg.do?code=T100&dCode=T108',
  ),
  ('손기정체육공원 테니스장', 'https://www.e-junggu.or.kr/fmcs/314'),
  (
    '올림픽공원 실내 테니스장',
    'https://www.ksponco.or.kr/online/tennis/resrvtn_aplictn.do',
  ),
  ('서울시립대 실내', 'https://wise.uos.ac.kr/wellness'),
  ('신반포스포츠센터', 'https://sinbanposc.co.kr/ko'),
];

const checkCourtText = '공고는 마감인데 빈자리가 남아 있어. 예약 사이트에서 확인해 줘.';

/// 날짜별 보기의 카드. 하루·코트 하나
class CourtDayCard extends StatelessWidget {
  const CourtDayCard(this.group, {super.key});
  final CourtDay group;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: AppCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(group.court.cleanName, style: T.strong),
          Text(group.court.meta, style: T.small),
          const SizedBox(height: 8),
          SlotChips(group),
        ],
      ),
    ),
  );
}

/// 코트별 보기의 카드
class CourtCard extends StatelessWidget {
  const CourtCard(
    this.court,
    this.state, {
    super.key,
    required this.open,
    required this.paused,
  });
  final Court court;
  final AppState state;

  /// 지금 조건에 맞는 자리
  final List<Slot> open;

  /// 지금 조건에 맞지만 예약이 멈춘 자리 수
  final int paused;

  String get _slotText {
    final slots = state.slots;
    if (slots == null) {
      return state.slotStatus == LoadState.failed
          ? '빈자리를 못 불러왔어'
          : '빈자리 불러오는 중';
    }
    if (slots.checkCourts.contains(court.id)) return checkCourtText;
    if (!slots.covered.contains(court.id)) return '빈자리 정보 없음';
    if (paused > 0) return '예약이 잠시 멈췄어 · ${comma.format(paused)}자리';
    return '빈자리 없음';
  }

  String get _openingText {
    final sc = court.schedule;
    if (sc == null) return '접수 일정은 아직 몰라';
    if (sc.isDaily) return '매일 ${sc.time} 접수 · ${sc.days}일 뒤 자리';
    final next = nextOpening(court, state.courts, state.now);
    if (next == null) return '접수 일정은 아직 몰라';
    return '다음 접수 ${dayLabel(ymdOf(next))} ${timeLabel(next)}';
  }

  @override
  Widget build(BuildContext context) {
    final guess = court.schedule != null && !court.schedule!.confirmed;
    final foldKey = 'court|${court.id}';
    final unfolded = state.folds[foldKey] ?? false;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(court.name, style: T.strong),
            Text(court.meta, style: T.small),
            if (open.isEmpty) ...[
              const SizedBox(height: 8),
              WordText(
                _slotText,
                style: (_slotText == checkCourtText ? T.bodyBold : T.section)
                    .copyWith(color: C.sub),
              ),
              const SizedBox(height: 4),
            ] else ...[
              FoldRow(
                title: '빈자리 ${comma.format(open.length)}자리',
                titleStyle: T.section.copyWith(color: C.green),
                count: unfolded ? '접기' : '시간 보기',
                open: unfolded,
                onTap: () => state.setFold(foldKey, !unfolded),
              ),
              if (unfolded)
                for (final g in groupByCourtDay(open)) ...[
                  Text(dayLabel(g.day), style: T.bodyBold),
                  const SizedBox(height: 6),
                  SlotChips(g),
                  const SizedBox(height: 14),
                ],
            ],
            Row(
              children: [
                Flexible(child: Text(_openingText, style: T.body)),
                if (guess) ...[const SizedBox(width: 6), const Tag.guess()],
              ],
            ),
            if (court.note.isNotEmpty) ...[
              const SizedBox(height: 4),
              WordText(court.note, style: T.small),
            ],
            const SizedBox(height: 12),
            if (court.bookingIsMap)
              OutlinedButton(
                onPressed: () => openLink(context, court.mapUrl),
                child: const Text('네이버 지도에서 확인'),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: () => openLink(context, court.bookingUrl),
                      child: const Text('예약 사이트 열기'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => openLink(context, court.mapUrl),
                    child: const Text('지도 보기'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class SiteRow extends StatelessWidget {
  const SiteRow(this.site, {super.key});
  final (String, String) site;

  @override
  Widget build(BuildContext context) {
    final (name, url) = site;
    final host = Uri.encodeComponent(Uri.parse(url).host);
    // 큰 글자에서도 왼쪽 여백이 12로 남아야 이름과 줄이 맞는다.
    final style = TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 12),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(name, style: T.strong),
            // 단추의 글자를 이름의 왼쪽 끝에 맞춘다.
            Transform.translate(
              offset: const Offset(-12, 0),
              child: Wrap(
                children: [
                  TextButton(
                    style: style,
                    onPressed: () => openLink(context, url),
                    child: const Text('사이트 열기'),
                  ),
                  TextButton(
                    style: style,
                    onPressed: () => openLink(
                      context,
                      'https://time.navyism.com/?host=$host',
                    ),
                    child: const Text('서버 시간 보기'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
