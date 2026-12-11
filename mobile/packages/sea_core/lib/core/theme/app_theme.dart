import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

/// Night-sky palette: deep indigo space, white cards, a yellow call-to-action and planet colours.
/// Older names are kept so every screen picks up the new look.
abstract final class Brand {
  static const ink = Color(0xFF14174B);
  static const navy = ink;
  static const night1 = Color(0xFF2C55D6);
  static const night2 = Color(0xFF4A32B0);
  static const night3 = Color(0xFF1B1B6B);
  static const sky = Color(0xFF3B6FE0);
  static const coral = Color(0xFFFF5A5F);
  static const teal = Color(0xFF2DBE6C);
  static const sun = Color(0xFFFFC21A);
  static const lavender = Color(0xFF8C7BFF);
  static const orange = Color(0xFFFF8A3D);
  static const blue = sky;
  static const plum = lavender;
  static const cream = Color(0xFFF3F4FF);
  static const peach = Color(0xFFFFF4E5);
  static const sand = Color(0xFFE6E8FA);
  static const tones = [sky, teal, sun, lavender, coral];
  static Color onTone(Color c) => c.computeLuminance() > 0.45 ? ink : Colors.white;
}

ThemeData appTheme(Brightness brightness) {
  final light = brightness == Brightness.light;
  final scheme = ColorScheme.fromSeed(seedColor: Brand.teal, brightness: brightness).copyWith(
    primary: light ? Brand.ink : const Color(0xFFE8E4FF),
    onPrimary: light ? Colors.white : Brand.ink,
    secondary: Brand.orange,
    surface: light ? Brand.cream : const Color(0xFF14161C),
  );
  final base = ThemeData(colorScheme: scheme, brightness: brightness, useMaterial3: true);
  final text = base.textTheme.apply(
    bodyColor: scheme.onSurface,
    displayColor: scheme.onSurface,
  );
  return base.copyWith(
    textTheme: text,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
      TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.linux: CupertinoPageTransitionsBuilder(),
    }),
    scaffoldBackgroundColor: scheme.surface,
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: light ? Colors.white : const Color(0xFF1F222B),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: light ? Colors.white : const Color(0xFF1F222B),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      showCheckmark: false,
      side: BorderSide.none,
      backgroundColor: light ? const Color(0xFFEDE6D8) : const Color(0xFF2A2E3A),
      selectedColor: scheme.primary,
      labelStyle: const TextStyle(fontWeight: FontWeight.w700),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      backgroundColor: light ? Colors.white : const Color(0xFF1F222B),
      indicatorColor: Brand.sun,
      labelTextStyle: WidgetStatePropertyAll(text.labelSmall?.copyWith(fontWeight: FontWeight.w700)),
    ),
  );
}
