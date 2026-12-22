import 'package:flutter/material.dart';

/// Elevation rules:
/// * In-page depth comes from the surface steps in AppColors, not shadows.
/// * Shadows only for layers that float above the page (sheets, dialogs, the
///   docked Guardian button, the Halo), in a tinted near-black, never #000.
/// * Glow is "Guardian light" only: the Halo, the docked button and the focus
///   ring. Emergency red never glows. No other glow, blur or gradient.
class AppShadows {
  const AppShadows._();

  static const List<BoxShadow> base = <BoxShadow>[
    BoxShadow(
      color: Color(0x8C030406),
      blurRadius: 16,
      offset: Offset(0, 6),
    ),
  ];

  static const List<BoxShadow> elevated = <BoxShadow>[
    BoxShadow(
      color: Color(0x99030406),
      blurRadius: 24,
      offset: Offset(0, 10),
    ),
  ];
}
