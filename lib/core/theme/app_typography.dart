import 'package:flutter/material.dart';

/// Guardian type system: Atkinson Hyperlegible Next (bundled static TTFs,
/// see pubspec.yaml), with bundled Roboto as the glyph fallback.
///
/// Approved roles and the Material slot that carries each one:
///
/// | Role       | Spec        | TextTheme slot  |
/// |------------|-------------|-----------------|
/// | Display    | 40 / 700    | displaySmall    |
/// | Hero name  | 34 / 700    | headlineLarge   |
/// | Page title | 28 / 700    | headlineMedium  |
/// | Title      | 24 / 700    | headlineSmall   |
/// | Card name  | 22 / 700    | titleLarge      |
/// | Heading    | 18 / 600    | titleMedium     |
/// | Row title  | 16 / 600    | titleSmall      |
/// | Body       | 16 / 400    | bodyLarge       |
/// | Small body | 14 / 400    | bodyMedium      |
/// | Label      | 14 / 600    | labelLarge      |
/// | Caption    | 13 / 400    | bodySmall       |
///
/// A screen has one Hero name or Page title. Jump at least two rows between a
/// name and the detail under it: size carries the hierarchy, not borders.
///
/// Rules: nothing smaller than 12px; section titles are sentence case (no
/// uppercase tracking); numbers that update (battery, times) use
/// [tabularFigures], because Atkinson's default digits are proportional.
class AppTypography {
  const AppTypography._();

  static const String fontFamily = 'Atkinson Hyperlegible Next';

  /// Used for any glyph the primary family lacks.
  static const List<String> fontFamilyFallback = <String>['Roboto'];

  /// Keeps changing numbers from shifting width.
  static const List<FontFeature> tabularFigures = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  static const TextStyle _base = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
  );

  static final TextTheme textTheme = TextTheme(
    displayLarge: _base.copyWith(fontSize: 57, fontWeight: FontWeight.w500, height: 1.12),
    displayMedium: _base.copyWith(fontSize: 45, fontWeight: FontWeight.w500, height: 1.16),
    // Display
    displaySmall: _base.copyWith(fontSize: 40, fontWeight: FontWeight.w700, height: 1.1, letterSpacing: -0.6),
    // Hero name
    headlineLarge: _base.copyWith(fontSize: 34, fontWeight: FontWeight.w700, height: 1.15, letterSpacing: -0.6),
    // Page title
    headlineMedium: _base.copyWith(fontSize: 28, fontWeight: FontWeight.w700, height: 1.2, letterSpacing: -0.5),
    // Title
    headlineSmall: _base.copyWith(fontSize: 24, fontWeight: FontWeight.w700, height: 1.3, letterSpacing: -0.4),
    // Card name
    titleLarge: _base.copyWith(fontSize: 22, fontWeight: FontWeight.w700, height: 1.25, letterSpacing: -0.3),
    // Heading
    titleMedium: _base.copyWith(fontSize: 18, fontWeight: FontWeight.w600, height: 1.35),
    // Row title
    titleSmall: _base.copyWith(fontSize: 16, fontWeight: FontWeight.w600, height: 1.4),
    // Body
    bodyLarge: _base.copyWith(fontSize: 16, fontWeight: FontWeight.w400, height: 1.5, letterSpacing: 0.2),
    // Small body
    bodyMedium: _base.copyWith(fontSize: 14, fontWeight: FontWeight.w400, height: 1.45, letterSpacing: 0.2),
    // Caption
    bodySmall: _base.copyWith(fontSize: 13, fontWeight: FontWeight.w400, height: 1.4, letterSpacing: 0.1),
    // Label
    labelLarge: _base.copyWith(fontSize: 14, fontWeight: FontWeight.w600, height: 1.42, letterSpacing: 0.1),
    labelMedium: _base.copyWith(fontSize: 12, fontWeight: FontWeight.w600, height: 1.35, letterSpacing: 0.5),
    labelSmall: _base.copyWith(fontSize: 12, fontWeight: FontWeight.w500, height: 1.35, letterSpacing: 0.4),
  );
}
