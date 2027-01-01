import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../data/models.dart';
import '../logic/slots.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'query_filter.dart';
import 'slot_chips.dart';

/// 알림 조건 만들기와 수정. 코트 탭의 검색 조건은 바꾸지 않는다.
class AlertEditScreen extends StatefulWidget {
  const AlertEditScreen({super.key, this.rule});

  /// 고칠 조건. 새로 만들 때는 null
  final AlertRule? rule;

  @override
  State<AlertEditScreen> createState() => _AlertEditScreenState();
}

class _AlertEditScreenState extends State<AlertEditScreen> {
  late final SlotQuery _first = widget.rule?.query ?? const SlotQuery();
  late SlotQuery _query = _first;
  String? _error;

  void _save() {
    final problem = AppScope.read(context).state
        .saveAlert(_query, id: widget.rule?.id);
    if (problem == null) {
      Navigator.pop(context);
    } else {
      setState(() => _error = problem);
    }
  }

  Future<void> _askLeave() async {
    final nav = Navigator.of(context);
    if (await confirm(
      context,
      '저장하지 않고 나갈까?',
      keep: '계속 고치기',
      action: '저장하지 않고 나가기',
    )) {
      nav.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final missing = state.uncovered(_query).length;
    final partly =
        missing > 0 && missing < _query.courtsIn(state.courts).length;
    return PopScope(
      canPop: _query.sameAs(_first),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _askLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: C.bg,
          surfaceTintColor: Colors.transparent,
          title: Text(
            widget.rule == null ? '알림 조건 만들기' : '알림 조건 수정',
            style: T.section,
          ),
        ),
        bottomNavigationBar: BottomButton(
          widget.rule == null ? '이 조건 저장하기' : '바꾼 조건 저장하기',
          onPressed: _save,
        ),
        body: Centered(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              QueryFilter(
                query: _query,
                onChanged: (q) => setState(() {
                  _query = q;
                  _error = null;
                }),
              ),
              const SizedBox(height: 20),
              const Text('지금 맞는 자리', style: T.small),
              Text(
                state.slots == null ? '아직 몰라' : countText(state.find(_query)),
                style: const TextStyle(
                  fontSize: 26,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  color: C.green,
                ),
              ),
              if (partly)
                WordText('빈자리 정보가 없는 $missing곳은 알림에서 빠져.', style: T.small),
              const SizedBox(height: 12),
              ErrorLine(_error),
            ],
          ),
        ),
      ),
    );
  }
}
