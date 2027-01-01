import 'package:material_ui/material_ui.dart';

/// 웹 주소와 1:1로 맞는 화면
enum AppRoute {
  home('/home'),
  courts('/courts'),
  courtList('/courts/list'),
  schedule('/schedule'),
  matches('/matches');

  const AppRoute(this.path);
  final String path;

  /// 아래쪽 탭 순서
  int get tab => switch (this) {
    home => 0,
    courts || courtList => 1,
    schedule => 2,
    matches => 3,
  };

  static AppRoute fromPath(String path) {
    for (final r in values) {
      if (r.path == path) return r;
    }
    return home;
  }
}

class AppRouteParser extends RouteInformationParser<AppRoute> {
  const AppRouteParser();

  @override
  Future<AppRoute> parseRouteInformation(
    RouteInformation routeInformation,
  ) async => AppRoute.fromPath(routeInformation.uri.path);

  @override
  RouteInformation restoreRouteInformation(AppRoute configuration) =>
      RouteInformation(uri: Uri.parse(configuration.path));
}

class AppRouter extends RouterDelegate<AppRoute>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<AppRoute> {
  AppRouter(this._buildShell);

  final Widget Function(AppRoute route) _buildShell;

  @override
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey();

  AppRoute _route = AppRoute.home;

  /// 코트 탭에서 마지막으로 본 보기
  AppRoute _courtsView = AppRoute.courts;

  /// 일정 탭에서 마지막으로 본 보기. 0은 일정, 1은 양도·취소표
  int get scheduleTab => _scheduleTab;
  int _scheduleTab = 0;
  set scheduleTab(int tab) {
    _scheduleTab = tab;
    notifyListeners();
  }

  /// 지금 보는 탭의 목록
  final scroll = ScrollController();

  /// 일정 화면이 열리면 바로 보여 줄 일정
  String? _eventToOpen;

  @override
  AppRoute get currentConfiguration => _route;

  void go(AppRoute route, {String? eventId}) {
    _eventToOpen = eventId;
    if (route == AppRoute.schedule) _scheduleTab = 0;
    _show(route);
  }

  void _show(AppRoute route) {
    _route = route;
    if (route.tab == AppRoute.courts.tab) _courtsView = route;
    notifyListeners();
  }

  /// 아래 탭을 누른다. 보던 보기를 유지하고, 보고 있는 탭이면 맨 위로 올린다.
  void openTab(int tab) {
    if (tab != _route.tab) {
      _show(
        [AppRoute.home, _courtsView, AppRoute.schedule, AppRoute.matches][tab],
      );
    } else if (scroll.hasClients) {
      scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
  }

  String? takeEventToOpen() {
    final id = _eventToOpen;
    _eventToOpen = null;
    return id;
  }

  @override
  Future<void> setNewRoutePath(AppRoute configuration) async {
    // 브라우저 뒤로 가기를 누르면 열린 창도 닫는다.
    navigatorKey.currentState?.popUntil((r) => r.isFirst);
    _show(configuration);
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Navigator(
    key: navigatorKey,
    pages: [
      MaterialPage<void>(
        key: const ValueKey('shell'),
        child: _buildShell(_route),
      ),
    ],
    onDidRemovePage: (_) {},
  );
}
