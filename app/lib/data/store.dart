import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// 이 기기에 저장하는 값 전부
class StoredData {
  List<ClubEvent> events = [];
  List<Notice> notices = [];
  List<MatchLog> matches = [];
  List<AlertRule> alerts = [];
  String driveUrl = '';
  String myName = '';

  /// 예시 데이터를 이미 넣었는지
  bool seeded = false;
}

/// 저장 코드는 이 파일에만 둔다. 나중에 로컬 DB로 바꿀 때 여기만 고친다.
class Store {
  static const _prefix = 'tennisbot_v1_';
  SharedPreferences? _prefs;

  Future<StoredData> load() async {
    final p = _prefs = await SharedPreferences.getInstance();
    final out = StoredData();
    out.events = await _list(p, 'events', ClubEvent.fromJson);
    out.notices = await _list(p, 'notices', Notice.fromJson);
    out.matches = await _list(p, 'matches', MatchLog.fromJson);
    out.alerts = await _list(p, 'alerts', AlertRule.fromJson);
    out.driveUrl = p.getString('${_prefix}drive') ?? '';
    out.myName = p.getString('${_prefix}name') ?? '';
    out.seeded = p.getBool('${_prefix}seeded') ?? false;
    return out;
  }

  Future<List<T>> _list<T>(
    SharedPreferences p,
    String key,
    T Function(Json) parse,
  ) async {
    final raw = p.getString('$_prefix$key');
    if (raw == null) return [];
    try {
      return [for (final j in jsonDecode(raw) as List) parse(j as Json)];
    } catch (_) {
      // 읽지 못한 원본은 덮어쓰지 않게 따로 남긴다.
      await p.setString('$_prefix${key}_broken', raw);
      return [];
    }
  }

  /// 마지막으로 받은 서버 응답. 없으면 null
  String? readResponse(String name) =>
      _prefs?.getString('${_prefix}response_$name');

  Future<void> saveResponse(String name, Json json) async {
    await _prefs?.setString('${_prefix}response_$name', jsonEncode(json));
  }

  Future<void> saveAll(StoredData d) async {
    final p = _prefs;
    if (p == null) throw StateError('저장소를 열지 못했어');
    Future<void> put(String key, Object value) async {
      final ok = value is bool
          ? await p.setBool('$_prefix$key', value)
          : await p.setString(
              '$_prefix$key',
              value is String ? value : jsonEncode(value),
            );
      if (!ok) throw StateError('저장하지 못했어');
    }

    await put('events', [for (final e in d.events) e.toJson()]);
    await put('notices', [for (final e in d.notices) e.toJson()]);
    await put('matches', [for (final e in d.matches) e.toJson()]);
    await put('alerts', [for (final e in d.alerts) e.toJson()]);
    await put('drive', d.driveUrl);
    await put('name', d.myName);
    await put('seeded', d.seeded);
  }
}
