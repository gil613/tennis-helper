import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../data/app_state.dart';
import '../ui/widgets.dart';

/// 입력 창이 같이 쓰는 동작.
/// 바뀐 내용이 있으면 닫기 전에 묻고, 오류는 그 칸 아래에 하나만 보인다.
abstract class FormSheetState<W extends StatefulWidget> extends State<W>
    with WidgetsBindingObserver {
  late final AppState state = AppScope.read(context).state;
  final _nodes = <TextEditingController, FocusNode>{};
  final _keys = <Object, GlobalKey>{};
  late final List<Object?> _first;
  (Object, String)? _error;

  /// 글자가 아닌 값. 처음과 달라졌는지 볼 때 쓴다.
  List<Object?> get picked => const [];

  List<Object?> get _values => [for (final c in _nodes.keys) c.text, ...picked];

  /// 글자 칸을 만든다. [init]에서만 부른다.
  TextEditingController newText([String? text]) {
    final c = TextEditingController(text: text);
    _nodes[c] = FocusNode();
    return c;
  }

  /// 칸의 처음 값을 정한다.
  void init();

  @override
  void initState() {
    super.initState();
    init();
    _first = _values;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final MapEntry(key: c, value: node) in _nodes.entries) {
      c.dispose();
      node.dispose();
    }
    super.dispose();
  }

  GlobalKey keyOf(Object field) => _keys.putIfAbsent(field, GlobalKey.new);
  String? errorOf(Object field) => _error?.$1 == field ? _error!.$2 : null;

  /// [field] 아래에 오류를 적고 그 칸을 보인다.
  /// 글자 칸이면 커서를 옮기고 키보드를 연다. 아니면 키보드를 닫는다.
  void fail(Object field, String text) {
    setState(() => _error = (field, text));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // 커서를 옮기기 전에 먼저 보인다. 늦으면 커서만 보이게 스크롤된다.
      _showError();
      final node = _nodes[field];
      if (node == null) {
        FocusManager.instance.primaryFocus?.unfocus();
      } else {
        node.context
            ?.findAncestorStateOfType<EditableTextState>()
            ?.requestKeyboard();
      }
    });
  }

  void _showError() {
    final box = _keys[_error?.$1]?.currentContext?.findRenderObject();
    if (box is! RenderBox) return;
    // 아래 여백까지 보일 필요는 없다.
    box.showOnScreen(
      rect: Offset.zero & Size(box.size.width, box.size.height - fieldGap),
    );
  }

  /// 키보드가 열리고 닫히는 동안에도 오류가 난 칸을 보인다.
  @override
  void didChangeMetrics() {
    if (_error == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // 다른 칸에 적는 중이면 그대로 둔다.
      final here = _nodes[_error?.$1]?.hasFocus;
      if (here ?? !_nodes.values.any((n) => n.hasFocus)) _showError();
    });
  }

  void clearError(Object field) {
    if (_error?.$1 == field) setState(() => _error = null);
  }

  Widget input(
    TextEditingController controller, {
    required String label,
    String? hint,
    int? maxLength,
    int maxLines = 1,
    TextInputType? keyboardType,
    bool autofocus = false,
  }) => LabeledField(
    key: keyOf(controller),
    label: label,
    controller: controller,
    focusNode: _nodes[controller],
    hint: hint,
    maxLength: maxLength,
    maxLines: maxLines,
    keyboardType: keyboardType,
    autofocus: autofocus,
    error: errorOf(controller),
    onChanged: (_) => clearError(controller),
  );

  Widget sheet({
    required String title,
    required String button,
    required VoidCallback onSave,
    required List<Widget> children,
  }) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop) return;
      final nav = Navigator.of(context);
      if (listEquals(_values, _first) ||
          await confirm(
            context,
            '적던 내용을 버리고 나갈까?',
            keep: '계속 적기',
            action: '버리고 나가기',
          )) {
        nav.pop();
      }
    },
    child: SheetLayout(
      title: title,
      footer: FilledButton(onPressed: onSave, child: Text(button)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}
