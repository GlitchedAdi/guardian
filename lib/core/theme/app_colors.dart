import 'package:flutter/material.dart';

class AppColors {
  const AppColors._();

  static const Color background = Color(0xFF0D0F12);
  static const Color surface = Color(0xFF14181E);
  static const Color surfaceContainer = Color(0xFF1A2028);
  static const Color surfaceContainerHigh = Color(0xFF222935);

  static const Color primary = Color(0xFF88D0FF);
  static const Color onPrimary = Color(0xFF00344F);
  static const Color secondary = Color(0xFF9EC9B5);
  static const Color onSecondary = Color(0xFF062117);

  static const Color error = Color(0xFFFFB4AB);
  static const Color onError = Color(0xFF690005);

  static const Color outline = Color(0xFF8892A0);

  static const ColorScheme colorScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: primary,
    onPrimary: onPrimary,
    secondary: secondary,
    onSecondary: onSecondary,
    error: error,
    onError: onError,
    surface: surface,
    onSurface: Color(0xFFE4E8EE),
  );
}
