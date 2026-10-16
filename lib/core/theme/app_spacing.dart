import 'package:flutter/material.dart';

/// Spacing scale: 4 · 8 · 12 · 16 · 24 · 32 · 48.
/// [lg] (20) is kept for card padding only; don't use it for new layout gaps.
class AppSpacing {
  const AppSpacing._();

  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;
}

extension SpacingNumX on num {
  SizedBox get hSpace => SizedBox(width: toDouble());

  SizedBox get vSpace => SizedBox(height: toDouble());

  EdgeInsets get allInsets => EdgeInsets.all(toDouble());

  EdgeInsets get horizontalInsets => EdgeInsets.symmetric(horizontal: toDouble());

  EdgeInsets get verticalInsets => EdgeInsets.symmetric(vertical: toDouble());
}
