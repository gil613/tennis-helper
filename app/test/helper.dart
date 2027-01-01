import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tennisbot/app.dart';
import 'package:tennisbot/data/app_state.dart';
import 'package:tennisbot/data/server.dart';
import 'package:tennisbot/data/store.dart';
import 'package:tennisbot/data/weather.dart';
import 'package:tennisbot/logic/kst.dart';
import 'package:tennisbot/ui/widgets.dart';

/// 화면 사진을 남길 폴더: flutter test --dart-define=SHOTS=폴더
const shots = String.fromEnvironment('SHOTS');

late AppState state;

/// 앱이 보는 지금 시각
late DateTime clock;

Future<void> start(
  WidgetTester tester, {
  String time = '22:36',
  double width = 360,
  double height = 780,
  double textScale = 1,
  Store? store,
  AssetBundle? bundle,
  FutureOr<http.Response> Function()? slots,
  FutureOr<http.Response> Function()? weather,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = Size(width, height);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  clock = kst(2027, 1, 1, time);
  state = AppState(
    clock: () => clock,
    store: store,
    bundle: bundle,
    server: Server(
      client: MockClient(
        (r) async => slots != null && r.url.path == '/api/slots'
            ? await slots()
            : http.Response('', 404),
      ),
    ),
  );
  final controller = WeatherController(
    client: MockClient(
      (_) async => await weather?.call() ?? http.Response('', 500),
    ),
    clock: () => clock,
  );
  await tester.runAsync(() => Future.wait([state.load(), controller.load()]));
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('shot'),
      child: TennisApp(state: state, weather: controller),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> shot(WidgetTester tester, String name) async {
  if (shots.isEmpty) return;
  final box = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('shot')),
  );
  await tester.runAsync(() async {
    final image = await box.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$shots/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
  });
}

Future<void> tap(WidgetTester tester, Finder f) async {
  if (f.hitTestable().evaluate().isEmpty) {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
  }
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// 낱말 단위로 줄을 바꾸는 문장. 일부만 찾을 때는 RegExp를 준다.
Finder words(Pattern text) => find.byWidgetPredicate(
  (w) =>
      w is WordText &&
      (text is String ? w.text == text : w.text.contains(text)),
  description: '문장 "$text"',
);

/// 48시간 내내 같은 날씨
http.Response weatherResponse() {
  final times = [
    for (var i = 0; i < 48; i++)
      '${addDays('2027-01-01', i ~/ 24)}T${pad2(i % 24)}:00',
  ];
  return http.Response(
    jsonEncode({
      'current': {'temperature_2m': -12.4, 'weather_code': 2},
      'hourly': {
        'time': times,
        'temperature_2m': [for (final _ in times) -12.6],
        'precipitation_probability': [for (final _ in times) 100],
      },
    }),
    200,
  );
}

Future<void> loadFonts() async {
  Future<void> font(String family, List<String> files) {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(rootBundle.load(f));
    }
    return loader.load();
  }

  await font('Pretendard', [
    for (final w in ['Regular', 'SemiBold', 'Bold'])
      'assets/fonts/Pretendard-$w.subset.ttf',
  ]);
  await font('MaterialIcons', ['fonts/MaterialIcons-Regular.otf']);
}
