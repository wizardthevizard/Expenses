import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

/// Design tokens for direction D · Mono. Keep in sync with docs/DESIGN.md.
class C {
  static const ground = Color(0xFF000000);
  static const panel = Color(0xFF0B0B0B);
  static const tile = Color(0xFF0F0F0F);
  static const raised = Color(0xFF141414);
  static const field = Color(0xFF121212);
  static const border = Color(0xFF222222);
  static const borderStrong = Color(0xFF2A2A2A);
  static const divider = Color(0xFF1C1C1C);
  static const text = Color(0xFFF4F4F2);
  static const textSecondary = Color(0xFFC8C8C4);
  static const muted = Color(0xFF8C8C89);
  static const warm = Color(0xFF6E6A64);
  static const warmDark = Color(0xFF2E2C2A);
  static const white = Color(0xFFFFFFFF);
  static const whiteDim = Color(0xFFD9D9D6);
  static const danger = Color(0xFFE5A09A); // used sparingly for destructive confirmations
}

class R {
  static const panel = 30.0;
  static const card = 24.0;
  static const tile = 18.0;
  static const pill = 999.0;
}

const _tab = [FontFeature.tabularFigures()];

class T {
  static const family = 'Barlow';

  static TextStyle display(double size, {FontWeight w = FontWeight.w500, Color c = C.text}) =>
      TextStyle(fontFamily: family, fontSize: size, fontWeight: w, color: c, height: 1.0, letterSpacing: -0.4, fontFeatures: _tab);

  static const title = TextStyle(fontFamily: family, fontSize: 22, fontWeight: FontWeight.w600, color: C.text);
  static const section = TextStyle(fontFamily: family, fontSize: 18, fontWeight: FontWeight.w600, color: C.text);
  static const body = TextStyle(fontFamily: family, fontSize: 15, color: C.text);
  static const bodyStrong = TextStyle(fontFamily: family, fontSize: 15, fontWeight: FontWeight.w600, color: C.text);
  static const label = TextStyle(fontFamily: family, fontSize: 13, color: C.muted);
  static const small = TextStyle(fontFamily: family, fontSize: 12, color: C.muted);
  static const amount = TextStyle(fontFamily: family, fontSize: 15, color: C.text, fontFeatures: _tab);
  static const amountStrong =
      TextStyle(fontFamily: family, fontSize: 15, fontWeight: FontWeight.w600, color: C.text, fontFeatures: _tab);
  static const overline =
      TextStyle(fontFamily: family, fontSize: 13, color: C.muted, letterSpacing: 1.0, fontWeight: FontWeight.w500);
}

const whiteGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [C.white, C.whiteDim],
);

const warmGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [C.warm, C.warmDark],
);

ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: C.white,
    onPrimary: Colors.black,
    secondary: C.warm,
    onSecondary: C.white,
    surface: C.panel,
    onSurface: C.text,
    error: C.danger,
    onError: Colors.black,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: C.ground,
    canvasColor: C.panel,
    fontFamily: T.family,
    dividerColor: C.divider,
    splashFactory: InkRipple.splashFactory,
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: C.white,
      selectionColor: C.warm,
      selectionHandleColor: C.white,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: C.panel,
      modalBackgroundColor: C.panel,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: C.borderStrong,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(R.panel))),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: C.raised,
      contentTextStyle: TextStyle(fontFamily: T.family, color: C.text, fontSize: 14),
      behavior: SnackBarBehavior.floating,
    ),
  );
}
