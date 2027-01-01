import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'models.dart';

/// 서버 읽기는 이 파일에만 둔다. 부르는 주소는 두 개뿐이다.
class Server {
  Server({http.Client? client, Uri? base})
    : _client = client ?? http.Client(),
      _base = base ?? _defaultBase();

  final http.Client _client;
  final Uri _base;

  /// 미리보기에서 다른 서버를 볼 때: --dart-define=API_BASE=주소
  static Uri _defaultBase() {
    const base = String.fromEnvironment('API_BASE');
    if (base.isNotEmpty) return Uri.parse(base);
    return kIsWeb
        ? Uri.base
        : Uri.parse('https://yeonnam-tennisbot.vercel.app');
  }

  Future<Json> courts() => _get('/api/courts', const Duration(seconds: 10));

  /// 서버의 전체 제한(150초)보다 조금 길게 기다린다.
  Future<Json> slots() async {
    final json = await _get('/api/slots', const Duration(seconds: 160));
    if (json['mode'] != 'live') throw const FormatException('빈자리가 아직 없음');
    return json;
  }

  Future<Json> _get(String path, Duration limit) async {
    final res = await _client.get(_base.resolve(path)).timeout(limit);
    if (res.statusCode != 200) throw StateError('응답 ${res.statusCode}');
    final json = jsonDecode(utf8.decode(res.bodyBytes)) as Json;
    if (json['ok'] != true) throw const FormatException('ok가 아님');
    return json;
  }
}
