import '../logic/kst.dart';
import 'models.dart';
import 'store.dart';

/// 처음 실행할 때 넣는 예시. 날짜는 실행일 기준이다.
void addSamples(StoredData d, DateTime now) {
  final today = ymdOf(now);
  final at = now.toUtc().toIso8601String();
  Rsvp who(int n, String status) => Rsvp('예시 회원 $n', status);
  d.events.addAll([
    ClubEvent(
      id: 'sample-e1',
      title: '(예시) 저녁 복식 모임',
      date: addDays(today, 2),
      time: '19:00 ~ 21:00',
      place: '가좌테니스장',
      cap: '4',
      rsvps: [who(1, '참석'), who(2, '참석'), who(3, '불참')],
      createdAt: at,
      sample: true,
    ),
    ClubEvent(
      id: 'sample-e2',
      title: '(예시) 단식 연습',
      date: addDays(today, 5),
      time: '10:00 ~ 12:00',
      place: '서울숲 테니스장',
      cap: '6',
      rsvps: [who(1, '참석'), who(4, '미정')],
      createdAt: at,
      sample: true,
    ),
    ClubEvent(
      id: 'sample-e3',
      title: '(예시) 월례 모임',
      date: addDays(today, 9),
      time: '14:00 ~ 18:00',
      place: '장충테니스장',
      cap: '12',
      rsvps: [who(1, '참석'), who(2, '참석'), who(3, '참석'), who(5, '참석')],
      createdAt: at,
      sample: true,
    ),
  ]);
  d.notices.addAll([
    Notice(
      id: 'sample-n1',
      type: '양도표',
      date: addDays(today, 3),
      author: '예시 회원 2',
      content: '(예시) 한남 20시 1자리 양도해',
      createdAt: at,
      sample: true,
    ),
    Notice(
      id: 'sample-n2',
      type: '취소표 제보',
      date: addDays(today, 4),
      author: '예시 회원 3',
      content: '(예시) 월드컵공원 19시 취소표 나왔어',
      createdAt: at,
      sample: true,
    ),
  ]);
  d.matches.addAll([
    MatchLog(
      id: 'sample-m1',
      date: addDays(today, -3),
      court: '(예시) 가좌테니스장',
      opponent: '예시 회원 1',
      score: '6-4',
      result: '승',
      note: '첫 서브가 잘 들어갔어',
      sample: true,
    ),
    MatchLog(
      id: 'sample-m2',
      date: addDays(today, -10),
      court: '(예시) 서울숲 테니스장',
      opponent: '예시 회원 2',
      score: '3-6',
      result: '패',
      note: '세컨드 서브가 짧았어',
      sample: true,
    ),
    MatchLog(
      id: 'sample-m3',
      date: addDays(today, -17),
      court: '(예시) 장충테니스장',
      opponent: '예시 회원 3',
      score: '7-5',
      result: '승',
      sample: true,
    ),
  ]);
}
