import 'package:material_ui/material_ui.dart';

import '../logic/kst.dart';
import 'widgets.dart';

/// 달력에서 하루를 고른다. 날짜는 한국 날짜 문자열로 주고받는다.
Future<String?> pickDay(
  BuildContext context, {
  required String initial,
  required String first,
  required String last,
}) async {
  DateTime local(String s) {
    final [y, m, d] = splitYmd(s);
    return DateTime(y, m, d);
  }

  var start = initial;
  if (start.compareTo(first) < 0) start = first;
  if (start.compareTo(last) > 0) start = last;
  final d = await showDatePicker(
    context: context,
    initialDate: local(start),
    firstDate: local(first),
    lastDate: local(last),
    confirmText: '이 날짜로 정하기',
  );
  return d == null ? null : ymd(d.year, d.month, d.day);
}

/// [first]시부터 [last]시까지 한 번 눌러 고른다.
Future<int?> pickHour(
  BuildContext context, {
  required String title,
  required int first,
  required int last,
  int? selected,
}) => showSheet<int>(
  context,
  title: title,
  builder: (context) => Column(
    children: [
      for (var row = first; row <= last; row += 4)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              for (var h = row; h < row + 4; h++) ...[
                if (h > row) const SizedBox(width: 6),
                Expanded(
                  child: h <= last
                      ? ChoiceButton(
                          label: '$h시',
                          selected: h == selected,
                          onTap: () => Navigator.pop(context, h),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
    ],
  ),
);
