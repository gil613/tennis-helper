import '../logic/slots.dart';

// 필드와 길이 제한은 site/api/club.js와 같다.
const maxTitle = 80, maxPlace = 80, maxCap = 10, maxName = 24;
const maxContent = 200, maxUrl = 400, maxItems = 100;
const noticeTypes = ['티켓팅 오픈', '양도표', '취소표 제보'];
const rsvpStatuses = ['참석', '미정', '불참'];
const matchResults = ['승', '패', '무/연습'];

typedef Json = Map<String, dynamic>;

class Rsvp {
  const Rsvp(this.name, this.status);
  Rsvp.fromJson(Json j)
    : name = j['name'] as String,
      status = j['status'] as String;
  final String name, status;
  Json toJson() => {'name': name, 'status': status};
}

class ClubEvent {
  const ClubEvent({
    required this.id,
    required this.title,
    required this.date,
    required this.time,
    required this.place,
    this.cap = '',
    this.rsvps = const [],
    required this.createdAt,
    this.sample = false,
  });
  ClubEvent.fromJson(Json j)
    : id = j['id'] as String,
      title = j['title'] as String,
      date = j['date'] as String,
      time = j['time'] as String,
      place = j['place'] as String,
      cap = j['cap'] as String? ?? '',
      rsvps = [
        for (final r in j['rsvps'] as List? ?? []) Rsvp.fromJson(r as Json),
      ],
      createdAt = j['createdAt'] as String? ?? '',
      sample = j['sample'] == true;

  final String id, title, date, time, place, cap, createdAt;
  final List<Rsvp> rsvps;
  final bool sample;

  int count(String status) => rsvps.where((r) => r.status == status).length;
  String? statusOf(String name) {
    for (final r in rsvps) {
      if (r.name == name) return r.status;
    }
    return null;
  }

  String get goText {
    final go = count('참석');
    return cap.isEmpty ? '$go명 참석' : '$go/$cap명 참석';
  }

  ClubEvent withRsvps(List<Rsvp> list) => ClubEvent(
    id: id,
    title: title,
    date: date,
    time: time,
    place: place,
    cap: cap,
    rsvps: list,
    createdAt: createdAt,
    sample: sample,
  );

  Json toJson() => {
    'id': id,
    'title': title,
    'date': date,
    'time': time,
    'place': place,
    'cap': cap,
    'rsvps': [for (final r in rsvps) r.toJson()],
    'createdAt': createdAt,
    'sample': sample,
  };
}

class Notice {
  const Notice({
    required this.id,
    required this.type,
    this.date = '',
    required this.author,
    required this.content,
    required this.createdAt,
    this.sample = false,
  });
  Notice.fromJson(Json j)
    : id = j['id'] as String,
      type = j['type'] as String,
      date = j['date'] as String? ?? '',
      author = j['author'] as String? ?? '익명',
      content = j['content'] as String,
      createdAt = j['createdAt'] as String? ?? '',
      sample = j['sample'] == true;

  final String id, type, date, author, content, createdAt;
  final bool sample;

  Json toJson() => {
    'id': id,
    'type': type,
    'date': date,
    'author': author,
    'content': content,
    'createdAt': createdAt,
    'sample': sample,
  };
}

class MatchLog {
  const MatchLog({
    required this.id,
    required this.date,
    required this.court,
    this.opponent = '',
    required this.score,
    required this.result,
    this.video = '',
    this.note = '',
    this.sample = false,
  });
  MatchLog.fromJson(Json j)
    : id = j['id'] as String,
      date = j['date'] as String,
      court = j['court'] as String,
      opponent = j['opponent'] as String? ?? '',
      score = j['score'] as String,
      result = j['result'] as String,
      video = j['video'] as String? ?? '',
      note = j['note'] as String? ?? '',
      sample = j['sample'] == true;

  final String id, date, court, opponent, score, result, video, note;
  final bool sample;

  Json toJson() => {
    'id': id,
    'date': date,
    'court': court,
    'opponent': opponent,
    'score': score,
    'result': result,
    'video': video,
    'note': note,
    'sample': sample,
  };
}

/// 저장해 둔 알림 조건
class AlertRule {
  const AlertRule({required this.id, required this.query, this.enabled = true});
  AlertRule.fromJson(Json j)
    : id = j['id'] as String,
      query = SlotQuery.fromJson(j['query'] as Json),
      enabled = j['enabled'] != false;

  final String id;
  final SlotQuery query;
  final bool enabled;

  Json toJson() => {'id': id, 'query': query.toJson(), 'enabled': enabled};
}
