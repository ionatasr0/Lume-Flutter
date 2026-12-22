import 'package:flutter/material.dart';

/// As cores do Lume (tema AMOLED).
abstract final class Lume {
  static const bg = Color(0xFF000000);
  static const solid = Color(0xFF141413);
  static const line = Color(0xFF242422);
  static const text = Color(0xFFF4F3EE);
  static const soft = Color(0xFFC4C4BD);
  static const muted = Color(0xFFA3A39C);
  static const accent = Color(0xFFB79CF0);
  static const accentInk = Color(0xFF1B1240);
}

TextStyle inter(double size, {int weight = 400, Color color = Lume.text, double? height}) => TextStyle(
      fontFamily: 'Inter',
      fontSize: size,
      height: height,
      color: color,
      fontWeight: FontWeight.values[(weight ~/ 100) - 1],
      fontVariations: [FontVariation('wght', weight.toDouble())],
    );

ThemeData lumeTheme() => ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: Lume.bg,
      fontFamily: 'Inter',
      colorScheme: const ColorScheme.dark(primary: Lume.accent, onPrimary: Lume.accentInk, surface: Lume.solid),
      splashFactory: InkRipple.splashFactory,
    );
