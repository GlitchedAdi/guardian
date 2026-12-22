import 'package:flutter/widgets.dart';

/// Shared motion tokens.
///
/// Motion confirms a change, shows where something came from, or shows that
/// work is in progress. It never decorates and never loops unless a real
/// process is running. No bounce or elastic curves, no parallax, no ambient
/// pulsing, no typing or fake-live effects, no error shake, and nothing that
/// restarts when a widget rebuilds. One pulse may confirm a success.
///
/// The more often something is used, the less it moves: opening a card grows
/// it, sending the tenth message of the day does nothing extra.
///
/// Exit durations are about 70% of the matching enter duration.
class AppMotion {
  const AppMotion._();

  // ── Durations ─────────────────────────────────────────────────────────────
  /// Press feedback, toggles. Pairs with [enter].
  static const Duration micro = Duration(milliseconds: 120);

  /// State changes, cross-fades, list reveals.
  static const Duration standard = Duration(milliseconds: 220);

  /// Sheets, overlays, first-load reveal.
  static const Duration emphasized = Duration(milliseconds: 320);

  static const Duration microExit = Duration(milliseconds: 84);
  static const Duration standardExit = Duration(milliseconds: 154);
  static const Duration emphasizedExit = Duration(milliseconds: 224);

  /// The single pulse that confirms a success (SuccessPulse).
  static const Duration pulse = Duration(milliseconds: 400);

  /// Per-item delay for staggered reveals (lists of six or fewer), only where
  /// order carries meaning.
  static const Duration stagger = Duration(milliseconds: 40);

  /// "The Rise": a shield glyph rising into its ring. Brand moments only
  /// (splash, landing hero); never for routine UI. Pairs with [riseCurve].
  static const Duration rise = Duration(milliseconds: 600);
  static const Curve riseCurve = Curves.easeOutCubic;

  // ── Curves ────────────────────────────────────────────────────────────────
  /// Things arriving.
  static const Curve enter = Curves.easeOutCubic;

  /// Things leaving.
  static const Curve exit = Curves.easeInCubic;

  /// Something changing in place.
  static const Curve change = Curves.easeInOutCubic;

  // ── Reduced motion ────────────────────────────────────────────────────────
  /// True when the platform asks for reduced motion.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// [duration], or zero when reduced motion is requested.
  static Duration of(BuildContext context, Duration duration) =>
      reduced(context) ? Duration.zero : duration;
}
