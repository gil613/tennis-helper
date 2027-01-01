import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/kst.dart';
import '../logic/slots.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

final comma = NumberFormat.decimalPattern('ko');

/// 52자리 · 9곳
String countText(List<Slot> slots) =>
    '${comma.format(slots.length)}자리 · ${courtCount(slots)}곳';

/// 하루·코트 하나의 시간 단추들
class SlotChips extends StatelessWidget {
  const SlotChips(this.group, {super.key});
  final CourtDay group;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final slots in group.byTime.values)
        _TimeChip(slots, onTap: () => _openSlots(context, slots)),
    ],
  );

  /// 공고가 하나면 예약 사이트를 바로 열고, 여러 개면 고르게 한다.
  void _openSlots(BuildContext context, List<Slot> slots) {
    if (slots.length == 1) {
      openLink(context, slots.first.service.url);
      return;
    }
    showSheet<void>(
      context,
      title: '${group.court.shortName} · ${dayLabel(group.day)}',
      plainTitle: true,
      builder: (context) => Column(
        children: [
          for (final s in slots)
            LinkRow(
              title: s.service.unit.isEmpty ? s.service.name : s.service.unit,
              subtitle: [
                slotLabel(s.start, s.end),
                if (s.service.fee != null) '${comma.format(s.service.fee)}원',
                if (s.left > 1) '${s.left}면',
              ].join(' · '),
              url: s.service.url,
            ),
        ],
      ),
    );
  }
}

class _TimeChip extends StatelessWidget {
  const _TimeChip(this.slots, {required this.onTap});

  /// 시작과 끝이 같은 자리
  final List<Slot> slots;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final time = slotLabel(slots.first.start, slots.first.end);
    final left = slots.fold(0, (sum, s) => sum + s.left);
    return Material(
      color: C.soft,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 48,
          constraints: const BoxConstraints(minWidth: 64),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Center(
            widthFactor: 1,
            child: Text(
              left > 1 ? '$time · $left면' : time,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: C.deep,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
