import 'package:flutter/material.dart';

/// A person's colour: [fill] behind, [ink] for the initial or icon on it.
@immutable
class PersonTone {
  const PersonTone({required this.fill, required this.ink});

  final Color fill;
  final Color ink;
}

class AppColors {
  const AppColors._();

  // ── Surfaces ──────────────────────────────────────────────────────────────
  static const Color background = Color(0xFF0D0F12);
  static const Color surface = Color(0xFF14181E);
  static const Color surfaceContainer = Color(0xFF1A2028);
  static const Color surfaceContainerHigh = Color(0xFF222935);

  /// Quiet (tonal) controls, so they stand out on every card without a border.
  /// Too light for [textSecondary]; use [primary] or [textPrimary] on it.
  static const Color surfaceContainerHighest = Color(0xFF2C3543);

  // ── Brand ─────────────────────────────────────────────────────────────────
  static const Color primary = Color(0xFF88D0FF);
  static const Color onPrimary = Color(0xFF00344F);
  static const Color secondary = Color(0xFF9EC9B5);
  static const Color onSecondary = Color(0xFF062117);

  // ── Text ──────────────────────────────────────────────────────────────────
  // Both pass WCAG AA (4.5:1) on every surface above. Never derive text colours
  // by lowering opacity; use one of these instead.
  static const Color textPrimary = Color(0xFFE4E8EE);
  static const Color textSecondary = Color(0xFF8892A0);

  /// Disabled controls only (exempt from text contrast rules). Never use it
  /// for information a person needs to read; use [textSecondary] instead.
  static const Color muted = Color(0xFF5C6573);

  /// Alias kept for existing call sites; same value as [textSecondary].
  static const Color outline = textSecondary;

  /// Keyboard focus ring: 2px Guardian blue ("Guardian light").
  static const Color focus = primary;
  static const double focusRingWidth = 2;

  // ── Status ────────────────────────────────────────────────────────────────
  // Status colours always travel with an icon and a text label, never alone.
  /// Confirmed-good state only. Calmer than a stock neon green.
  static const Color safe = Color(0xFF5CC98F);
  static const Color caution = Color(0xFFFBBF24);

  /// Form validation and destructive-but-routine actions (e.g. Logout).
  static const Color error = Color(0xFFFFB4AB);
  static const Color onError = Color(0xFF690005);

  /// Reserved for emergency actions only, as a solid fill; never a glow.
  /// onEmergency text is about 5:1.
  static const Color emergency = Color(0xFFC62828);
  static const Color onEmergency = Color(0xFFFDF2F2);

  /// Emergency text or icons placed directly on a dark surface, where the
  /// solid [emergency] red would not reach 4.5:1.
  static const Color emergencyOnDark = Color(0xFFFF8A80);

  // ── People ────────────────────────────────────────────────────────────────
  // One per person, see PersonAvatar.toneFor. Soft clay, sand, teal,
  // periwinkle, lilac and rose: none can be mistaken for a status colour.
  // Appending or reordering changes the colour of people already shown.
  static const List<PersonTone> people = <PersonTone>[
    PersonTone(fill: Color(0xFFD8A890), ink: Color(0xFF38190B)),
    PersonTone(fill: Color(0xFFCDC09F), ink: Color(0xFF2E2510)),
    PersonTone(fill: Color(0xFF93BDC1), ink: Color(0xFF0B2B2F)),
    PersonTone(fill: Color(0xFFA6B3DC), ink: Color(0xFF172146)),
    PersonTone(fill: Color(0xFFBFACD8), ink: Color(0xFF2B1A45)),
    PersonTone(fill: Color(0xFFD5A3B6), ink: Color(0xFF3D1425)),
  ];
  static const PersonTone personUnknown = PersonTone(
    fill: surfaceContainerHighest,
    ink: textPrimary,
  );

  // ── Lines & overlays ──────────────────────────────────────────────────────
  static final Color borderSubtle = outline.withValues(alpha: 0.16);
  static final Color borderDefault = outline.withValues(alpha: 0.30);

  /// Base colour for overlays and scrims (tinted near-black, never pure black).
  static const Color scrim = background;

  static const ColorScheme colorScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: primary,
    onPrimary: onPrimary,
    secondary: secondary,
    onSecondary: onSecondary,
    secondaryContainer: surfaceContainerHighest,
    onSecondaryContainer: primary,
    error: error,
    onError: onError,
    surface: surface,
    onSurface: textPrimary,
    onSurfaceVariant: textSecondary,
    surfaceContainerLowest: background,
    surfaceContainerLow: surface,
    surfaceContainer: surfaceContainer,
    surfaceContainerHigh: surfaceContainerHigh,
    surfaceContainerHighest: surfaceContainerHighest,
    outline: outline,
    outlineVariant: Color(0x298892A0),
    scrim: scrim,
  );
}
