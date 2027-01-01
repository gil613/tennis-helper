import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../logic/kst.dart';

String weatherText(int code) {
  if (code == 0) return '맑음';
  if (code <= 3) return '구름 조금/흐림';
  if (code == 45 || code == 48) return '안개';
  if (code >= 51 && code <= 67) return '비/이슬비';
  if (code >= 71 && code <= 77) return '눈';
  if (code >= 80 && code <= 82) return '소나기';
  if (code == 85 || code == 86) return '눈 소나기';
  if (code >= 95) return '뇌우';
  return '날씨 정보';
}

typedef HourWeather = ({String time, int temp, int? rain});

class Weather {
  Weather.fromJson(Map<String, dynamic> j)
    : temp = (j['current']['temperature_2m'] as num).round(),
      text = weatherText((j['current']['weather_code'] as num).toInt()),
      hours = [
        for (final (i, t) in (j['hourly']['time'] as List).indexed)
          if (j['hourly']['temperature_2m'][i] != null)
            (
              time: t as String,
              temp: (j['hourly']['temperature_2m'][i] as num).round(),
              rain: (j['hourly']['precipitation_probability'][i] as num?)
                  ?.round(),
            ),
      ];

  final int temp;
  final String text;
  final List<HourWeather> hours;

  static String _hourKey(DateTime t) =>
      '${ymdOf(t)}T${timeLabel(t).substring(0, 2)}:00';

  /// 지금 시간대의 비 올 확률
  int? rainAt(DateTime now) {
    final key = _hourKey(now);
    for (final h in hours) {
      if (h.time == key) return h.rain;
    }
    return null;
  }

  List<HourWeather> next6(DateTime now) {
    final key = _hourKey(now);
    return hours.where((h) => h.time.compareTo(key) > 0).take(6).toList();
  }
}

class WeatherController extends ChangeNotifier {
  WeatherController({http.Client? client, this.clock = DateTime.now})
    : _client = client ?? http.Client();

  final http.Client _client;
  final DateTime Function() clock;
  DateTime? _triedAt, _receivedAt;
  Weather? weather;
  bool loading = false, failed = false;
  late Future<void> _request;

  static final _url = Uri.parse(
    'https://api.open-meteo.com/v1/forecast?latitude=37.5665&longitude=126.9780'
    '&current=temperature_2m,precipitation,weather_code,wind_speed_10m'
    '&hourly=temperature_2m,precipitation_probability'
    '&timezone=Asia%2FSeoul&forecast_days=2',
  );

  bool _old(DateTime? t) => t == null || clock().difference(t).inMinutes >= 30;

  /// 날씨를 받은 지, 날씨가 없으면 마지막 요청에서 30분이 지났을 때만 다시 받는다.
  void refreshIfOld() {
    if (_old(weather == null ? _triedAt : _receivedAt)) load();
  }

  /// 이미 받는 중이면 그 요청이 끝날 때까지 같이 기다린다.
  Future<void> load() => loading ? _request : _request = _load();

  Future<void> _load() async {
    loading = true;
    _triedAt = clock();
    notifyListeners();
    try {
      final res = await _client.get(_url).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) throw StateError('${res.statusCode}');
      weather = Weather.fromJson(
        jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>,
      );
      _receivedAt = clock();
      failed = false;
    } catch (_) {
      // 오래된 기온을 지금 기온처럼 보여 주지 않는다.
      if (_old(_receivedAt)) weather = null;
      failed = true;
    }
    loading = false;
    notifyListeners();
  }
}
