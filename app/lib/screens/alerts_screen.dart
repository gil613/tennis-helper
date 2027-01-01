import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../logic/slots.dart';
import '../router.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'alert_edit_screen.dart';
import 'slot_chips.dart';

/// 알림 조건 화면을 연다. 조건으로 조회하면 결과를 맨 위부터 보여 준다.
Future<void> openAlerts(AppRouter router) async {
  final nav = router.navigatorKey.currentState!;
  ScaffoldMessenger.of(nav.context).hideCurrentSnackBar();
  final show = await nav.push(
    MaterialPageRoute<bool>(builder: (_) => const AlertsScreen()),
  );
  if (show != true) return;
  // 다른 탭에서 왔으면 코트 탭이 그려진 뒤에 올린다.
  await WidgetsBinding.instance.endOfFrame;
  if (router.scroll.hasClients) router.scroll.jumpTo(0);
}

/// 저장한 알림 조건. 조건으로 조회하면 true를 주고 닫힌다.
class AlertsScreen extends StatelessWidget {
  const AlertsScreen({super.key});

  void _edit(BuildContext context, [AlertRule? rule]) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => AlertEditScreen(rule: rule)));

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: C.bg,
        surfaceTintColor: Colors.transparent,
        title: const Text('내 알림 조건', style: T.section),
      ),
      bottomNavigationBar: BottomButton(
        '알림 조건 만들기',
        onPressed: () => _edit(context),
      ),
      body: Centered(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: C.warnFill,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const WordText('지금은 조건만 저장돼. 알림은 준비 중이야.', style: T.body),
            ),
            const SizedBox(height: 12),
            if (state.alerts.isEmpty) const EmptyBox('저장한 조건이 없어'),
            for (final a in state.alerts) _card(context, state, a),
          ],
        ),
      ),
    );
  }

  Widget _card(BuildContext context, AppState state, AlertRule a) {
    final q = a.query;
    final past =
        q.dateMode == DateMode.date && q.date!.compareTo(state.today) < 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      WordText(q.summary(state.courts), style: T.strong),
                      WordText(
                        past
                            ? '지난 날짜야. 수정을 눌러 날짜를 바꿔 줘.'
                            : state.slots == null
                            ? '맞는 자리 수를 아직 몰라'
                            : '지금 ${comma.format(state.find(q).length)}자리',
                        style: T.small,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Semantics(
                  label: '알림 켜기',
                  child: Switch(
                    // 저장한 값은 그대로다. 날짜를 바꾸면 다시 켜진다.
                    value: a.enabled && !past,
                    onChanged: past ? null : (_) => state.toggleAlert(a),
                  ),
                ),
              ],
            ),
            Transform.translate(
              offset: const Offset(-12, 0),
              child: Wrap(
                children: [
                  if (!past)
                    TextButton(
                      onPressed: () {
                        state.setQuery(q);
                        AppScope.read(context).router.go(AppRoute.courts);
                        Navigator.pop(context, true);
                      },
                      child: const Text('빈자리 보기'),
                    ),
                  TextButton(
                    onPressed: () => _edit(context, a),
                    child: const Text('수정'),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: C.danger),
                    onPressed: () async {
                      if (await confirm(context, '이 조건을 지울까?')) {
                        state.deleteAlert(a.id);
                      }
                    },
                    child: const Text('삭제'),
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
