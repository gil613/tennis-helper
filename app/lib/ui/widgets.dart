import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'theme.dart';

// ---- 링크 ----

/// http·https 주소만 통과시킨다.
Uri? safeUri(String url) {
  final u = Uri.tryParse(url.trim());
  if (u == null || u.host.isEmpty) return null;
  return u.isScheme('https') || u.isScheme('http') ? u : null;
}

Future<void> openLink(BuildContext context, String url) async {
  // 여는 동안 아래 창이 닫혀도 알릴 수 있게 미리 찾아 둔다.
  final nav = Navigator.of(context, rootNavigator: true);
  final uri = safeUri(url);
  if (uri != null) {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // 아래에서 알린다.
    }
  }
  if (!nav.mounted) return;
  await _dialog<void>(
    nav.context,
    uri == null
        ? '주소가 잘못됐어. 저장한 주소를 다시 확인해 줘.'
        : '링크를 열 앱이 없어. 크롬 같은 인터넷 앱을 설치하거나 켜 줘.',
    (context) => [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('닫기'),
      ),
    ],
  );
}

// ---- 글 ----

/// 글자 사이에 U+2060(줄을 바꾸지 말라는 안 보이는 글자)을 넣는다.
/// 마지막 낱말이 짧으면 혼자 남지 않게 앞의 빈칸을 U+00A0으로 바꾼다.
String _keepWords(String text) {
  final words = text.split(' ');
  final short =
      words.length > 1 &&
      words.last.characters.length <= 4 &&
      words[words.length - 2] != '·'; // 묶으면 점이 줄의 맨 앞에 온다.
  final kept = [for (final w in words) w.characters.join('\u2060')];
  final last = kept.removeLast();
  return kept.isEmpty
      ? last
      : '${kept.join(' ')}${short ? '\u00A0' : ' '}$last';
}

/// 앱이 정한 문장. 낱말 중간에서 줄을 바꾸지 않는다.
class WordText extends StatelessWidget {
  const WordText(
    this.text, {
    super.key,
    this.before = '',
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });
  final String text;

  /// 앞에 그대로 붙일 글. 사용자가 적은 글에 쓴다.
  final String before;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) => Text(
    before + _keepWords(text),
    semanticsLabel: before + text,
    style: style,
    textAlign: textAlign,
    maxLines: maxLines,
    overflow: overflow,
  );
}

/// 4초 동안 보이는 짧은 안내
void snack(BuildContext context, String text, {SnackBarAction? action}) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      // persist를 주지 않으면 단추가 있는 안내는 사라지지 않는다.
      ..showSnackBar(
        SnackBar(content: WordText(text), action: action, persist: false),
      );

// ---- 창 ----

/// 아래에서 올라오는 창
Future<R?> openSheet<R>(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<R>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      // 위쪽을 조금 남겨서 바깥을 눌러 닫을 수 있게 한다.
      constraints: BoxConstraints(
        maxWidth: maxWidth,
        maxHeight: MediaQuery.sizeOf(context).height * .9,
      ),
      builder: builder,
    );

Future<R?> showSheet<R>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
  WidgetBuilder? footer,
  bool plainTitle = false,
}) => openSheet<R>(
  context,
  (_) => SheetLayout(
    title: title,
    plainTitle: plainTitle,
    footer: footer == null ? null : Builder(builder: footer),
    child: Builder(builder: builder),
  ),
);

/// 창의 모양. 내용이 길면 스크롤되고 [footer]는 아래에 고정된다.
class SheetLayout extends StatelessWidget {
  const SheetLayout({
    super.key,
    required this.title,
    required this.child,
    this.footer,
    this.plainTitle = false,
  });
  final String title;

  /// 제목이 사용자가 적은 글이나 코트 이름일 때
  final bool plainTitle;
  final Widget child;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => Padding(
    // 키보드와 휴대폰 시스템 단추 중 더 높은 쪽만큼 비운다.
    padding: EdgeInsets.only(
      bottom: max(
        MediaQuery.viewInsetsOf(context).bottom,
        MediaQuery.viewPaddingOf(context).bottom,
      ),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: plainTitle
              ? Text(title, style: T.section)
              : WordText(title, style: T.section),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, 0, 20, footer == null ? 24 : 4),
            child: child,
          ),
        ),
        if (footer != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: footer,
          ),
      ],
    ),
  );
}

Future<R?> _dialog<R>(
  BuildContext context,
  String text,
  List<Widget> Function(BuildContext) actions,
) => showDialog<R>(
  context: context,
  builder: (context) => AlertDialog(
    title: WordText(text, style: T.section.copyWith(height: 1.4)),
    actions: actions(context),
  ),
);

/// [action]을 누르면 true. [keep]을 누르거나 그냥 닫으면 false
Future<bool> confirm(
  BuildContext context,
  String text, {
  String keep = '그대로 두기',
  String action = '지우기',
}) async =>
    await _dialog<bool>(
      context,
      text,
      (context) => [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(keep),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: C.danger),
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ) ??
    false;

// ---- 모양 ----

/// 넓은 화면에서 가운데 560만 쓴다.
class Centered extends StatelessWidget {
  const Centered({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

/// 화면 아래에 고정된 단추 하나
class BottomButton extends StatelessWidget {
  const BottomButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.aboveTabs = false,
  });
  final String label;
  final VoidCallback onPressed;

  /// 아래 탭 바로 위에 있으면 시스템 단추 자리는 탭이 비운다.
  final bool aboveTabs;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    bottom: !aboveTabs,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: Container(
            width: maxWidth,
            padding: EdgeInsets.fromLTRB(16, 8, 16, aboveTabs ? 8 : 16),
            child: FilledButton(onPressed: onPressed, child: Text(label)),
          ),
        ),
      ],
    ),
  );
}

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
  });
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: C.line),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: padding, child: child),
    ),
  );
}

class PageTitle extends StatelessWidget {
  const PageTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 60,
    child: Row(
      children: [
        Expanded(child: Text(text, style: T.title)),
        ?trailing,
      ],
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 10),
    child: Text(text, style: T.section),
  );
}

class Tag extends StatelessWidget {
  const Tag(this.text, {super.key}) : color = C.green, fill = C.soft;
  const Tag.guess({super.key}) : text = '추정', color = C.warn, fill = C.warnFill;
  final String text;
  final Color color, fill;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 12,
        height: 1.4,
        fontWeight: FontWeight.w600,
        color: color,
      ),
    ),
  );
}

/// 비어 있음·실패를 알리는 자리
class EmptyBox extends StatelessWidget {
  const EmptyBox(
    this.text, {
    super.key,
    this.action,
    this.onAction,
    this.outlined = false,
  });
  final String text;
  final String? action;
  final VoidCallback? onAction;

  /// 화면에 진한 단추가 따로 있을 때
  final bool outlined;

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
    child: SizedBox(
      width: double.infinity,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          WordText(
            text,
            style: T.body.copyWith(color: C.sub),
            textAlign: TextAlign.center,
          ),
          if (action != null) ...[
            const SizedBox(height: 12),
            if (outlined)
              OutlinedButton(onPressed: onAction, child: Text(action!))
            else
              FilledButton(onPressed: onAction, child: Text(action!)),
          ],
        ],
      ),
    ),
  );
}

class LoadingBox extends StatelessWidget {
  const LoadingBox(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox.square(
          dimension: 28,
          child: CircularProgressIndicator(strokeWidth: 3),
        ),
        const SizedBox(height: 12),
        Text(text, style: T.small),
      ],
    ),
  );
}

/// 접고 펴는 줄
class FoldRow extends StatelessWidget {
  const FoldRow({
    super.key,
    required this.title,
    required this.count,
    required this.open,
    required this.onTap,
    this.titleStyle = T.bodyBold,
  });
  final TextStyle titleStyle;
  final String title, count;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    expanded: open,
    child: InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          children: [
            Expanded(child: Text(title, style: titleStyle)),
            Text(count, style: T.small),
            Icon(open ? Icons.expand_less : Icons.expand_more, color: C.sub),
          ],
        ),
      ),
    ),
  );
}

class Choice<V> {
  const Choice(this.value, this.label, {this.flex = 1});
  final V value;
  final String label;
  final int flex;
}

/// 한 줄 선택 칩
class ChoiceRow<V> extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.choices,
    required this.isSelected,
    required this.onTap,
  });
  final List<Choice<V>> choices;
  final bool Function(V) isSelected;
  final ValueChanged<V> onTap;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (i, c) in choices.indexed) ...[
        if (i > 0) const SizedBox(width: 6),
        Expanded(
          flex: c.flex,
          child: ChoiceButton(
            label: c.label,
            selected: isSelected(c.value),
            onTap: () => onTap(c.value),
          ),
        ),
      ],
    ],
  );
}

class ChoiceButton extends StatelessWidget {
  const ChoiceButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.detail,
  });
  final String label;

  /// 이름 아래에 작게 적는 글자
  final String? detail;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      color: selected ? C.soft : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: selected
            ? const BorderSide(color: C.green, width: 2)
            : const BorderSide(color: C.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 48,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    color: selected ? C.deep : C.ink,
                  ),
                ),
                if (detail != null)
                  Text(
                    detail!,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.3,
                      color: C.sub,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// 화면 위쪽 전환 버튼
class SwitchBar extends StatelessWidget {
  const SwitchBar({
    super.key,
    required this.labels,
    required this.index,
    required this.onTap,
  });
  final List<String> labels;
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: const Color(0xFFE2EBE5),
      borderRadius: BorderRadius.circular(12),
    ),
    padding: const EdgeInsets.all(3),
    child: Row(
      children: [
        for (final (i, label) in labels.indexed)
          Expanded(
            child: Semantics(
              button: true,
              selected: i == index,
              child: Material(
                color: i == index ? Colors.white : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onTap(i),
                  child: Container(
                    height: 48,
                    alignment: Alignment.center,
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: i == index ? C.deep : C.sub,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// 누르면 링크가 열리는 줄
class LinkRow extends StatelessWidget {
  const LinkRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.url,
    this.sentence = false,
  });
  final String title, subtitle, url;

  /// [subtitle]이 앱이 정한 문장일 때
  final bool sentence;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: AppCard(
      onTap: () => openLink(context, url),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: T.strong),
                if (sentence)
                  WordText(subtitle, style: T.small)
                else
                  Text(subtitle, style: T.small),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.open_in_new, size: 20, color: C.sub),
        ],
      ),
    ),
  );
}

// ---- 입력 ----

/// 입력 칸 아래의 여백
const fieldGap = 12.0;

/// 칸 위의 이름과 칸 아래의 오류
class _Labeled extends StatelessWidget {
  const _Labeled({
    required this.label,
    required this.error,
    required this.child,
  });
  final String label;
  final String? error;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: error == null ? fieldGap : 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: T.small.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        child,
        if (error != null) ...[const SizedBox(height: 4), ErrorLine(error)],
      ],
    ),
  );
}

class LabeledField extends StatelessWidget {
  const LabeledField({
    super.key,
    required this.label,
    required this.controller,
    this.focusNode,
    this.hint,
    this.maxLength,
    this.maxLines = 1,
    this.keyboardType,
    this.autofocus = false,
    this.error,
    this.onChanged,
  });
  final String label;
  final TextEditingController controller;
  final FocusNode? focusNode;
  final String? hint, error;
  final int? maxLength;
  final int maxLines;
  final TextInputType? keyboardType;
  final bool autofocus;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => _Labeled(
    label: label,
    error: error,
    child: TextField(
      controller: controller,
      focusNode: focusNode,
      // 오류가 있으면 입력 창이 칸 전체를 보이게 스크롤한다.
      scrollPadding: error == null ? const EdgeInsets.all(20) : EdgeInsets.zero,
      maxLength: maxLength,
      maxLines: maxLines,
      keyboardType: keyboardType,
      autofocus: autofocus,
      onChanged: onChanged,
      style: T.body,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: T.body.copyWith(color: const Color(0xFF7C8A81)),
        counterText: '',
        enabledBorder: error == null ? null : fieldBorder(C.danger),
        focusedBorder: error == null ? null : fieldBorder(C.danger, 2),
      ),
    ),
  );
}

/// 누르면 달력이나 시계가 열리는 칸
class PickerField extends StatelessWidget {
  const PickerField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.error,
    this.onClear,
    this.clearLabel,
  });
  final String label, value;
  final VoidCallback onTap;
  final String? error, clearLabel;

  /// 있으면 오른쪽에 지우는 단추가 보인다.
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) => _Labeled(
    label: label,
    error: error,
    child: Stack(
      alignment: Alignment.centerRight,
      children: [
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: C.ink,
              alignment: Alignment.centerLeft,
              // 글자 칸과 같은 자리에서 시작한다.
              padding: const EdgeInsets.symmetric(horizontal: 18),
              side: error == null ? null : const BorderSide(color: C.danger),
            ),
            onPressed: () {
              // 창이 닫힌 뒤 키보드가 다시 열리지 않게 한다.
              FocusManager.instance.primaryFocus?.unfocus();
              onTap();
            },
            child: Text(value),
          ),
        ),
        if (onClear != null)
          IconButton(
            tooltip: clearLabel,
            onPressed: onClear,
            icon: const Icon(Icons.close, size: 20, color: C.sub),
          ),
      ],
    ),
  );
}

class ErrorLine extends StatelessWidget {
  const ErrorLine(this.text, {super.key});
  final String? text;

  @override
  Widget build(BuildContext context) => text == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: fieldGap),
          child: WordText(
            text!,
            style: T.small.copyWith(
              color: C.danger,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
}
