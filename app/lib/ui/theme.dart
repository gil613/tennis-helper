import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

abstract final class C {
  static const deep = Color(0xFF144129);
  static const green = Color(0xFF1D5B3A);
  static const ball = Color(0xFFCCF24F);
  static const bg = Color(0xFFF3F7F4);
  static const ink = Color(0xFF17211B);
  static const sub = Color(0xFF5B6B61);
  static const danger = Color(0xFFB42318);
  static const dangerFill = Color(0xFFFDECEA);
  static const warn = Color(0xFF9A6700);
  static const warnFill = Color(0xFFFFF4D6);
  static const line = Color(0xFFDCE6DF);
  static const soft = Color(0xFFE6F2EA);
}

const maxWidth = 560.0;
const appFont = 'Pretendard';

abstract final class T {
  static const title = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w700,
    color: C.ink,
  );
  static const section = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w700,
    color: C.ink,
  );
  static const strong = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w700,
    color: C.ink,
    height: 1.4,
  );
  static const body = TextStyle(fontSize: 15, color: C.ink, height: 1.4);
  static const bodyBold = TextStyle(
    fontSize: 15,
    color: C.ink,
    height: 1.4,
    fontWeight: FontWeight.w600,
  );
  static const small = TextStyle(fontSize: 13, color: C.sub, height: 1.4);
}

/// 휴대폰 시스템 막대의 모양. 아래쪽 단추는 항상 어둡다.
/// [lightTop]은 시계 자리가 짙은 색일 때 쓴다.
SystemUiOverlayStyle systemBars({bool lightTop = false}) =>
    SystemUiOverlayStyle(
      // 웹에서는 이 값이 브라우저의 theme-color를 바꾸므로 보내지 않는다.
      statusBarColor: kIsWeb ? null : Colors.transparent,
      statusBarIconBrightness: lightTop ? Brightness.light : Brightness.dark,
      // iOS는 글자가 아니라 배경의 밝기를 받는다.
      statusBarBrightness: lightTop ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: Colors.white,
      systemNavigationBarIconBrightness: Brightness.dark,
      systemNavigationBarContrastEnforced: false,
    );

OutlineInputBorder fieldBorder(Color c, [double w = 1]) => OutlineInputBorder(
  borderRadius: BorderRadius.circular(12),
  borderSide: BorderSide(color: c, width: w),
);

ThemeData buildTheme() {
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  const buttonText = TextStyle(
    fontFamily: appFont,
    fontSize: 15,
    fontWeight: FontWeight.w600,
  );
  return ThemeData(
    fontFamily: appFont,
    // 컴퓨터 브라우저에서도 누르는 영역을 48로 유지한다.
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    colorScheme: ColorScheme.fromSeed(seedColor: C.green).copyWith(
      primary: C.green,
      onPrimary: Colors.white,
      surface: Colors.white,
      onSurface: C.ink,
      onSurfaceVariant: C.sub,
      error: C.danger,
      outlineVariant: C.line,
    ),
    scaffoldBackgroundColor: C.bg,
    dividerTheme: const DividerThemeData(color: C.line, space: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: shape,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        side: const BorderSide(color: C.line),
        foregroundColor: C.green,
        shape: shape,
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: C.green,
        textStyle: buttonText,
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: fieldBorder(C.line),
      enabledBorder: fieldBorder(C.line),
      focusedBorder: fieldBorder(C.green, 2),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
    ),
    datePickerTheme: const DatePickerThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: C.bg,
      showDragHandle: true,
      constraints: BoxConstraints(maxWidth: maxWidth),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: C.ink,
      actionTextColor: C.ball,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: C.ball,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: appFont,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: s.contains(WidgetState.selected) ? C.deep : C.sub,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? C.deep : C.sub,
        ),
      ),
    ),
  );
}
