import 'package:flutter/material.dart';

class AppBorderRadius {
  const AppBorderRadius._();

  static const BorderRadius small = BorderRadius.all(Radius.circular(10));
  static const BorderRadius medium = BorderRadius.all(Radius.circular(14));
  static const BorderRadius large = BorderRadius.all(Radius.circular(18));
  static const BorderRadius extraLarge = BorderRadius.all(Radius.circular(24));
  static const BorderRadius pill = BorderRadius.all(Radius.circular(999));
}

extension RadiusNumX on num {
  BorderRadius get r => BorderRadius.circular(toDouble());
}
