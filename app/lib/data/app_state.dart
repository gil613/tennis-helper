import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../logic/courts.dart';
import '../logic/kst.dart';
import '../logic/openings.dart';
import '../logic/slots.dart';
import 'models.dart';
import 'samples.dart';
import 'server.dart';
import 'store.dart';

enum LoadState { loading, ready, failed }

class AppState extends ChangeNotifier {
  AppState({
    Store? store,
    Server? server,
    this.clock = DateTime.now,
    AssetBundle? bundle,
  }) : _store = store ?? Store(),
       _server = server ?? Server(),
       _bundle = bundle ?? rootBundle;

  final Store _store;
  final Server _server;
  final AssetBundle _bundle;
  final DateTime Function() clock;
  DateTime get now => clock();
  String get today => ymdOf(now);

  LoadState status = LoadState.loading;
  LoadState slotStatus = LoadState.loading;
  CourtData? _courts;
  CourtData get courts => _courts!;
  SlotData? slots;

  /// 지금 보이는 빈자리의 원본. 코트 정보가 바뀌면 다시 읽는다.
  Json? _rawSlots;

  /// 빈자리가 서버에서 온 것인지. 앱에 든 파일이면 false
  bool slotsFromServer = false;
  Future<bool>? _refreshing;

  /// 서버가 오래된 빈자리를 줬을 때 다시 받으려고 기다리는 시계
  Timer? _retryTimer;
  int _retries = 0;
  bool _foreground = true;
  bool get refreshing => _refreshing != null || _retryTimer != null;
  StoredData _data = StoredData();

  /// 저장소를 못 열었는지. 이때는 저장하지 않아서 기존 내용이 남는다.
  bool openFailed = false;

  /// 마지막 저장이 실패했는지
  bool saveFailed = false;
  bool _savingAgain = false;

  List<ClubEvent> get events => _data.events;
  List<Notice> get notices => _data.notices;
  List<MatchLog> get matches => _data.matches;
  List<AlertRule> get alerts => _data.alerts;
  String get driveUrl => _data.driveUrl;
  String get myName => _data.myName;
  bool get hasSamples =>
      events.any((e) => e.sample) ||
      notices.any((e) => e.sample) ||
      matches.any((e) => e.sample);

  Future<void> load() async {
    status = LoadState.loading;
    notifyListeners();
    try {
      _data = await _store.load();
      openFailed = false;
    } catch (_) {
      openFailed = true;
    }
    if (!openFailed && !_data.seeded) {
      addSamples(_data, now);
      _data.seeded = true;
      await _commit();
    }
    if (!await _loadLocal('courts', _applyCourts) && !await refreshCourts()) {
      status = LoadState.failed;
      notifyListeners();
      return;
    }
    status = LoadState.ready;
    notifyListeners();
    await Future.wait([refreshCourts(), loadSlots()]);
  }

  /// 기기에 저장한 서버 응답, 앱에 든 파일 순서로 읽는다.
  Future<bool> _loadLocal(
    String name,
    bool Function(Json json, {required bool fromServer}) apply,
  ) async {
    for (final fromServer in [true, false]) {
      try {
        final text = fromServer
            ? _store.readResponse(name)
            : await _bundle.loadString('assets/data/$name.json', cache: false);
        if (text == null) continue;
        apply(jsonDecode(text) as Json, fromServer: fromServer);
        return true;
      } catch (_) {
        // 읽을 수 없으면 다음 것을 쓴다.
      }
    }
    return false;
  }

  /// 형식이 맞지 않으면 오류를 내고, 보이던 값은 바꾸지 않는다.
  /// 받은 값을 썼으면 true
  bool _applyCourts(Json json, {required bool fromServer}) {
    final next = CourtData.fromJson(json);
    if (next.courts.isEmpty) throw const FormatException('코트가 없음');
    for (final c in next.courts) {
      nextOpening(c, next, now); // 접수 일정도 계산되는지 확인한다.
    }
    final raw = _rawSlots;
    final nextSlots = raw == null ? null : SlotData.fromJson(raw, next);
    _courts = next;
    slots = nextSlots;
    return true;
  }

  bool _applySlots(Json json, {required bool fromServer}) {
    final next = SlotData.fromJson(json, courts);
    // 서버가 보관하던 더 오래된 응답이면 보이던 것을 둔다.
    if (fromServer &&
        slotsFromServer &&
        slots != null &&
        next.fetchedAt.isBefore(slots!.fetchedAt)) {
      return false;
    }
    slots = next;
    _rawSlots = json;
    slotsFromServer = fromServer;
    return true;
  }

  Future<bool> _fetch(
    String name,
    Future<Json> Function() get,
    bool Function(Json json, {required bool fromServer}) apply,
  ) async {
    final Json json;
    try {
      json = await get();
      if (!apply(json, fromServer: true)) return true;
    } catch (_) {
      return false;
    }
    try {
      await _store.saveResponse(name, json);
    } catch (_) {
      // 저장하지 못해도 다음에 다시 받으면 된다.
    }
    return true;
  }

  Future<bool> refreshCourts() async {
    final ok = await _fetch('courts', _server.courts, _applyCourts);
    if (ok) notifyListeners();
    return ok;
  }

  /// 가진 것을 먼저 보여 주고 뒤에서 새로 받는다.
  Future<void> loadSlots() async {
    if (slots == null) {
      slotStatus = LoadState.loading;
      notifyListeners();
      if (await _loadLocal('slots', _applySlots)) slotStatus = LoadState.ready;
      notifyListeners();
    }
    await refreshSlots();
  }

  /// 새 빈자리를 받는다. 이미 받는 중이면 그 결과를 같이 기다린다.
  Future<bool> refreshSlots() {
    _stopRetry();
    return _refreshing ??= _refreshSlots();
  }

  void _stopRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _retries = 0;
  }

  /// 15분보다 오래된 빈자리를 받았으면 20초 뒤에 다시 받는다. 최대 6번.
  void _retryIfOld() {
    if (!_foreground || _retries >= 6) return;
    if (now.difference(slots!.fetchedAt) <= const Duration(minutes: 15)) return;
    _retryTimer = Timer(const Duration(seconds: 20), () {
      _retryTimer = null;
      _retries++;
      _refreshing ??= _refreshSlots();
    });
  }

  Future<bool> _refreshSlots() async {
    notifyListeners();
    final ok = await _fetch('slots', _server.slots, _applySlots);
    slotStatus = slots == null ? LoadState.failed : LoadState.ready;
    _refreshing = null;
    if (ok) _retryIfOld(); // 연결에 실패했으면 반복하지 않는다.
    notifyListeners();
    return ok;
  }

  /// 앱이 다시 앞으로 나왔을 때 부른다.
  void refreshSlotsIfOld() {
    _foreground = true;
    if (status != LoadState.ready || refreshing) return;
    notifyListeners();
    final at = slots?.fetchedAt;
    if (at == null || now.difference(at) > const Duration(minutes: 10)) {
      refreshSlots();
    }
  }

  /// 앱이 뒤로 갔을 때 부른다.
  void pauseRefresh() {
    _foreground = false;
    _stopRetry();
  }

  /// 빈자리가 언제 것인지 알리는 문구
  String get slotTimeText {
    final at = slots!.fetchedAt;
    final w = wallOf(at);
    final time = '${w.month}/${w.day} ${timeLabel(at)}';
    if (!slotsFromServer) return '$time에 저장한 정보야. 지금과 다를 수 있어.';
    final old = now.difference(at) > const Duration(minutes: 30);
    return '$time 기준${old ? ' · 지금과 다를 수 있어' : ''}';
  }

  // ---- 코트 조회 ----
  SlotQuery query = const SlotQuery();

  /// 사용자가 펼치거나 접은 날짜와 코트. 조건을 바꾸면 처음 상태로 돌아간다.
  final Map<String, bool> folds = {};
  void setFold(String key, bool open) {
    folds[key] = open;
    notifyListeners();
  }

  /// 조건에 맞지만 빈자리 데이터가 없는 코트
  List<Court> uncovered(SlotQuery q) => [
    for (final c in q.courtsIn(courts))
      if (!(slots?.covered.contains(c.id) ?? true)) c,
  ];

  void setQuery(SlotQuery q) {
    if (!q.sameAs(query)) folds.clear();
    query = q;
    notifyListeners();
  }

  List<Slot> find(SlotQuery q, {String state = 'open'}) {
    final s = slots;
    return s == null ? const [] : findSlots(s, courts, q, now, state: state);
  }

  // ---- 저장 ----
  final _random = Random();
  String newId() =>
      '${now.microsecondsSinceEpoch.toRadixString(36)}-'
      '${_random.nextInt(1 << 30).toRadixString(36)}';
  String get _stamp => now.toUtc().toIso8601String();

  Future<void> _commit() async {
    notifyListeners();
    if (openFailed) return;
    var failed = false;
    try {
      await _store.saveAll(_data);
    } catch (_) {
      failed = true;
    }
    if (failed != saveFailed) {
      saveFailed = failed;
      notifyListeners();
    }
  }

  /// 또 실패하면 false. 이미 다시 저장하는 중이면 아무것도 하지 않는다.
  Future<bool> saveAgain() async {
    if (_savingAgain) return true;
    _savingAgain = true;
    await _commit();
    _savingAgain = false;
    return !saveFailed;
  }

  /// 알림 조건으로 저장할 수 없는 이유. 저장할 수 있으면 null
  String? alertProblem(SlotQuery q, {String? id}) {
    final matched = q.courtsIn(courts);
    if (matched.isEmpty) return '조건에 맞는 코트가 없어서 저장하지 않았어.';
    if (slots != null && uncovered(q).length == matched.length) {
      return '빈자리 정보가 없는 코트라 알림을 보낼 수 없어. 다른 코트를 골라 줘.';
    }
    if (alerts.any((a) => a.id != id && a.query.sameAs(q))) {
      return '이미 저장한 조건이야. 날짜나 시간을 바꿔 줘.';
    }
    return null;
  }

  /// 저장하고 null을 준다. 저장할 수 없으면 이유를 준다.
  /// [id]를 주면 그 조건을 고친다.
  String? saveAlert(SlotQuery q, {String? id}) {
    final problem = alertProblem(q, id: id);
    if (problem != null) return problem;
    final i = alerts.indexWhere((a) => a.id == id);
    if (i < 0) {
      alerts.insert(0, AlertRule(id: newId(), query: q));
    } else {
      alerts[i] = AlertRule(
        id: alerts[i].id,
        query: q,
        enabled: alerts[i].enabled,
      );
    }
    _commit();
    return null;
  }

  void toggleAlert(AlertRule a) {
    final i = alerts.indexWhere((x) => x.id == a.id);
    if (i < 0) return;
    alerts[i] = AlertRule(id: a.id, query: a.query, enabled: !a.enabled);
    _commit();
  }

  void deleteAlert(String id) {
    alerts.removeWhere((a) => a.id == id);
    _commit();
  }

  ClubEvent? eventById(String id) {
    for (final e in events) {
      if (e.id == id) return e;
    }
    return null;
  }

  List<ClubEvent> get upcomingEvents =>
      events.where((e) => e.date.compareTo(today) >= 0).toList()..sort(
        (a, b) => '${a.date} ${a.time}'.compareTo('${b.date} ${b.time}'),
      );

  List<ClubEvent> get pastEvents =>
      events.where((e) => e.date.compareTo(today) < 0).toList()..sort(
        (a, b) => '${b.date} ${b.time}'.compareTo('${a.date} ${a.time}'),
      );

  void addEvent({
    required String title,
    required String date,
    required String time,
    required String place,
    required String cap,
  }) {
    events.insert(
      0,
      ClubEvent(
        id: newId(),
        title: title,
        date: date,
        time: time,
        place: place,
        cap: cap,
        createdAt: _stamp,
      ),
    );
    _commit();
  }

  void deleteEvent(String id) {
    events.removeWhere((e) => e.id == id);
    _commit();
  }

  void vote(String eventId, String status) {
    final i = events.indexWhere((e) => e.id == eventId);
    if (i < 0 || myName.isEmpty) return;
    events[i] = events[i].withRsvps([
      ...events[i].rsvps.where((r) => r.name != myName),
      Rsvp(myName, status),
    ]);
    _commit();
  }

  /// 이름을 바꾸면 내가 한 투표의 이름도 같이 바꾼다.
  void setMyName(String name) {
    final old = myName;
    _data.myName = name;
    if (old.isNotEmpty && old != name) {
      for (final (i, e) in events.indexed) {
        final mine = e.statusOf(old);
        if (mine == null) continue;
        events[i] = e.withRsvps([
          ...e.rsvps.where((r) => r.name != old && r.name != name),
          Rsvp(name, mine),
        ]);
      }
    }
    _commit();
  }

  void addNotice({
    required String type,
    required String date,
    required String author,
    required String content,
  }) {
    notices.insert(
      0,
      Notice(
        id: newId(),
        type: type,
        date: date,
        author: author.isEmpty ? '익명' : author,
        content: content,
        createdAt: _stamp,
      ),
    );
    _commit();
  }

  void deleteNotice(String id) {
    notices.removeWhere((n) => n.id == id);
    _commit();
  }

  List<MatchLog> get sortedMatches =>
      matches.toList()..sort((a, b) => b.date.compareTo(a.date));

  void saveMatch(MatchLog m) {
    final i = matches.indexWhere((x) => x.id == m.id);
    if (i < 0) {
      matches.insert(0, m);
    } else {
      matches[i] = m;
    }
    _commit();
  }

  void deleteMatch(String id) {
    matches.removeWhere((m) => m.id == id);
    _commit();
  }

  void setDriveUrl(String url) {
    _data.driveUrl = url;
    _commit();
  }

  void clearSamples() {
    events.removeWhere((e) => e.sample);
    notices.removeWhere((e) => e.sample);
    matches.removeWhere((e) => e.sample);
    _commit();
  }
}
