import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data/app_state.dart';
import 'data/weather.dart';
import 'router.dart';
import 'screens/courts_screen.dart';
import 'screens/home_screen.dart';
import 'screens/matches_screen.dart';
import 'screens/schedule_forms.dart';
import 'screens/schedule_screen.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';

/// 모든 화면이 함께 쓰는 값. 상태가 바뀌면 [of]를 부른 화면을 다시 그린다.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({
    super.key,
    required this.state,
    required this.weather,
    required this.router,
    required super.child,
  }) : super(notifier: state);

  final AppState state;
  final WeatherController weather;
  final AppRouter router;

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.state;

  static AppScope read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!;
}

class TennisApp extends StatefulWidget {
  const TennisApp({super.key, required this.state, required this.weather});
  final AppState state;
  final WeatherController weather;

  @override
  State<TennisApp> createState() => _TennisAppState();
}

class _TennisAppState extends State<TennisApp> {
  final _router = AppRouter((route) => _Shell(route));
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => widget.state.refreshSlotsIfOld(),
      onHide: () => widget.state.pauseRefresh(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppScope(
    state: widget.state,
    weather: widget.weather,
    router: _router,
    child: MaterialApp.router(
      title: "연남's 테니스봇",
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('ko'),
      supportedLocales: const [Locale('ko')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerDelegate: _router,
      routeInformationParser: const AppRouteParser(),
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: systemBars(),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: child!,
        ),
      ),
    ),
  );
}

class _Shell extends StatelessWidget {
  const _Shell(this.route);
  final AppRoute route;

  /// 아래 탭 바로 위에 고정된 단추
  Widget? _mainButton(BuildContext context, AppRouter router) {
    final (label, open) = switch (route) {
      AppRoute.schedule when router.scheduleTab == 0 => (
        '일정 만들기',
        showEventForm,
      ),
      AppRoute.schedule => ('양도·취소표 올리기', showNoticeForm),
      AppRoute.matches => ('경기 기록하기', showMatchForm),
      _ => (null, null),
    };
    return label == null
        ? null
        : BottomButton(label, aboveTabs: true, onPressed: () => open!(context));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final router = AppScope.read(context).router;
    // 홈이 아닌 탭에서 뒤로 가면 홈으로 간다.
    return PopScope(
      canPop: route == AppRoute.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) router.go(AppRoute.home);
      },
      child: Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 시계와 배터리는 화면 양 끝에 있어서 띠는 화면 전체 폭을 쓴다.
            if (route == AppRoute.home && state.status == LoadState.ready)
              _ClockBand(hidden: state.openFailed || state.saveFailed),
            Expanded(
              child: Centered(
                child: switch (state.status) {
                  LoadState.loading => const Center(
                    child: LoadingBox('불러오는 중'),
                  ),
                  LoadState.failed => SafeArea(
                    bottom: false,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: EmptyBox(
                          '코트 정보를 못 읽었어. 인터넷에 연결하고 다시 시도를 눌러 줘.',
                          action: '다시 시도',
                          onAction: state.load,
                        ),
                      ),
                    ),
                  ),
                  LoadState.ready => _Page(route),
                },
              ),
            ),
          ],
        ),
        // 단추를 여기에 두어야 짧은 안내가 단추 위에 뜬다.
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (state.status == LoadState.ready) ?_mainButton(context, router),
            Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: C.line)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: maxWidth),
                      child: NavigationBar(
                        selectedIndex: route.tab,
                        onDestinationSelected: router.openTab,
                        destinations: const [
                          NavigationDestination(
                            icon: Icon(Icons.home_outlined),
                            selectedIcon: Icon(Icons.home),
                            label: '홈',
                          ),
                          NavigationDestination(
                            icon: Icon(Icons.sports_tennis),
                            label: '코트',
                          ),
                          NavigationDestination(
                            icon: Icon(Icons.calendar_month_outlined),
                            selectedIcon: Icon(Icons.calendar_month),
                            label: '일정',
                          ),
                          NavigationDestination(
                            icon: Icon(Icons.emoji_events_outlined),
                            selectedIcon: Icon(Icons.emoji_events),
                            label: '전적',
                          ),
                        ],
                      ),
                    ),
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

/// 홈의 휴대폰 시계 자리. 본문이 시계와 겹치지 않게 막고 시계 글자를 밝게 한다.
class _ClockBand extends StatelessWidget {
  const _ClockBand({required this.hidden});

  /// 저장 실패 안내가 시계 자리를 맡을 때
  final bool hidden;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: systemBars(lightTop: true),
    child: Container(
      key: const ValueKey('clock-band'),
      height: hidden ? 0 : MediaQuery.paddingOf(context).top,
      color: C.deep,
    ),
  );
}

/// 저장 문제 안내와 탭의 화면
class _Page extends StatelessWidget {
  const _Page(this.route);
  final AppRoute route;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final problem = state.openFailed || state.saveFailed;
    return Column(
      children: [
        if (problem) _StoreProblem(canRetry: !state.openFailed),
        Expanded(
          // 안내가 시계 자리를 비웠으면 아래 화면은 또 비우지 않는다.
          child: MediaQuery.removePadding(
            context: context,
            removeTop: problem,
            child: switch (route) {
              AppRoute.home => const HomeScreen(),
              AppRoute.courts => const CourtsScreen(byCourt: false),
              AppRoute.courtList => const CourtsScreen(byCourt: true),
              AppRoute.schedule => ScheduleScreen(
                tab: AppScope.read(context).router.scheduleTab,
              ),
              AppRoute.matches => const MatchesScreen(),
            },
          ),
        ),
      ],
    );
  }
}

class _StoreProblem extends StatelessWidget {
  const _StoreProblem({required this.canRetry});

  /// 저장소를 못 열었으면 다시 저장해도 계속 실패한다.
  final bool canRetry;

  Future<void> _saveAgain(BuildContext context) async {
    final AppScope(:state, :router) = AppScope.read(context);
    if (await state.saveAgain()) return;
    // 저장하는 동안 탭을 옮겨도 알린다.
    final app = router.navigatorKey.currentContext;
    if (app != null && app.mounted) {
      snack(app, '이번에도 저장하지 못했어. 잠시 뒤에 다시 저장을 눌러 줘.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final gap = canRetry ? 8.0 : 10.0;
    return Container(
      color: C.dangerFill,
      padding: EdgeInsets.fromLTRB(
        16,
        MediaQuery.paddingOf(context).top + gap,
        16,
        gap,
      ),
      child: Row(
        children: [
          Expanded(
            child: WordText(
              canRetry
                  ? '저장하지 못했어. 앱을 닫지 말고 다시 저장을 눌러 줘.'
                  : '저장한 내용을 못 불러왔어. 지금 바꾸는 것은 저장되지 않아. 앱을 껐다가 다시 켜 줘.',
              style: T.small.copyWith(color: C.danger),
            ),
          ),
          if (canRetry) ...[
            const SizedBox(width: 12),
            OutlinedButton(
              style: OutlinedButton.styleFrom(backgroundColor: Colors.white),
              onPressed: () => _saveAgain(context),
              child: const Text('다시 저장'),
            ),
          ],
        ],
      ),
    );
  }
}
