import 'package:flutter/material.dart';

/// Corner radius roles. Pick by role, not by size:
///
/// * [control] 14: buttons, inputs, list rows, notices
/// * [card]    18: cards and panels
/// * [sheet]   24: bottom sheets and dialogs
/// * [pill]      : status pills and the chat input (not decoration)
/// * avatars     : always circular (BoxShape.circle)
///
/// The only documented exception is the chat bubble tail ([radiusTail]).
class AppBorderRadius {
  const AppBorderRadius._();

  // Numeric values for use in BorderRadius.only()
  static const double radiusControl = 14;
  static const double radiusCard = 18;
  static const double radiusSheet = 24;

  /// Chat bubble tail corner only.
  static const double radiusTail = 6;

  static const BorderRadius control = BorderRadius.all(Radius.circular(radiusControl));
  static const BorderRadius card = BorderRadius.all(Radius.circular(radiusCard));
  static const BorderRadius sheet = BorderRadius.all(Radius.circular(radiusSheet));
  static const BorderRadius pill = BorderRadius.all(Radius.circular(999));

  // Size-named aliases kept for existing call sites (auth, dev tool).
  static const double radiusSm = radiusTail;
  static const double radiusMd = radiusControl;
  static const double radiusLg = radiusCard;
  static const double radiusXl = radiusSheet;

  /// Legacy 10px radius; new UI should use a role above.
  static const BorderRadius small = BorderRadius.all(Radius.circular(10));
  static const BorderRadius medium = control;
  static const BorderRadius large = card;
  static const BorderRadius extraLarge = sheet;
}

extension RadiusNumX on num {
  BorderRadius get r => BorderRadius.circular(toDouble());
}
