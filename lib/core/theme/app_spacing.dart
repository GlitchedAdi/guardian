import 'package:flutter/material.dart';

class AppSpacing {
  const AppSpacing._();

  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;
}

extension SpacingNumX on num {
  SizedBox get hSpace => SizedBox(width: toDouble());

  SizedBox get vSpace => SizedBox(height: toDouble());

  EdgeInsets get allInsets => EdgeInsets.all(toDouble());

  EdgeInsets get horizontalInsets => EdgeInsets.symmetric(horizontal: toDouble());

  EdgeInsets get verticalInsets => EdgeInsets.symmetric(vertical: toDouble());
}
