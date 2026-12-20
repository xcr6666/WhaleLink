// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

class WLColors {
  static const Color blue = Color(0xFF6E9AEB);
  static const Color blueLight = Color(0xFF86B8F2);
  static const Color blueTint = Color(0xFFEEF3FD);
  static const Color fill = Color(0xFFF5F7FA);
  static const Color field = Color(0xFFF6F7F9);
  static const Color stroke = Color(0x12000000);
  static const Color border = Color(0xFFE9EDF4);
  static const Color bgSoft = Color(0xFFF8FAFD);
  static const Color textPrimary = Color(0xFF171A21);
  static const Color textSecondary = Color(0xFF5A6478);
  static const Color textTertiary = Color(0xFF8D96A8);
  static const Color green = Color(0xFF22C55E);
  static const Color cardShadow = Color(0x0E000000);
}

ThemeData whaleLinkTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    scaffoldBackgroundColor: Colors.white,
    colorScheme: const ColorScheme.light(
      primary: WLColors.blue,
      onPrimary: Colors.white,
      surface: Colors.white,
      onSurface: WLColors.textPrimary,
    ),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: Colors.transparent,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: WLColors.textPrimary,
      displayColor: WLColors.textPrimary,
    ),
    dividerColor: WLColors.stroke,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: WLColors.field,
      isDense: true,
      hintStyle: const TextStyle(color: WLColors.textTertiary, fontSize: 13, fontWeight: FontWeight.w500),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: WLColors.stroke),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: WLColors.blue, width: 1.2),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: MaterialStateProperty.resolveWith(
        (states) => Colors.white,
      ),
      trackColor: MaterialStateProperty.resolveWith(
        (states) => states.contains(MaterialState.selected) ? WLColors.blue : const Color(0xFFDCE2EC),
      ),
      trackOutlineColor: MaterialStateProperty.all(Colors.transparent),
    ),
  );
}

BoxDecoration cardDecoration({double radius = 20, double shadowBlur = 18}) {
  return BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: WLColors.stroke),
    boxShadow: [BoxShadow(color: WLColors.cardShadow, blurRadius: shadowBlur, offset: const Offset(0, 6))],
  );
}
