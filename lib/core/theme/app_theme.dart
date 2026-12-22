import 'package:flutter/material.dart';

import 'app_border_radius.dart';
import 'app_colors.dart';
import 'app_shadows.dart';
import 'app_typography.dart';

class AppTheme {
  const AppTheme._();

  /// Dark-only Material 3 theme used across the app.
  static ThemeData dark() {
    final colorScheme = AppColors.colorScheme;
    final textTheme = AppTypography.textTheme.apply(
      bodyColor: colorScheme.onSurface,
      displayColor: colorScheme.onSurface,
    );

    final OutlineInputBorder inputBorder = OutlineInputBorder(
      borderRadius: AppBorderRadius.control,
      borderSide: BorderSide(color: AppColors.borderDefault),
    );

    // Keyboard focus on transparent buttons (text, outlined, icon): a 2px
    // Guardian-blue border. Filled buttons use the offset FocusRing widget
    // instead (see GuardianButton), because a blue edge on a blue fill would
    // be invisible. Buttons don't take focus on tap, so touch never shows it.
    const BorderSide focusSide = BorderSide(
      color: AppColors.focus,
      width: AppColors.focusRingWidth,
    );
    BorderSide? focusedOr(Set<WidgetState> states, BorderSide? otherwise) =>
        states.contains(WidgetState.focused) ? focusSide : otherwise;

    // Same size as body text; a 14 label looked like a caption.
    final TextStyle? buttonText = textTheme.labelLarge?.copyWith(fontSize: 16);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      fontFamily: AppTypography.fontFamily,
      fontFamilyFallback: AppTypography.fontFamilyFallback,
      scaffoldBackgroundColor: AppColors.background,
      disabledColor: AppColors.muted,
      focusColor: AppColors.focus.withValues(alpha: 0.12),
      textTheme: textTheme,
      // A press tints the whole control at once. A spreading ripple (or the
      // default glitter) is decoration on something people use all day.
      splashFactory: NoSplash.splashFactory,
      dialogTheme: const DialogThemeData(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: AppBorderRadius.sheet),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          side: WidgetStateProperty.resolveWith(
            (states) => focusedOr(states, null),
          ),
        ),
      ),
      cardTheme: CardThemeData(
        // One clear surface step, no outline: borders are for inputs and focus.
        color: AppColors.surfaceContainer,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: const RoundedRectangleBorder(borderRadius: AppBorderRadius.card),
        shadowColor: Colors.transparent,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      dividerTheme: DividerThemeData(
        color: AppColors.borderSubtle,
        thickness: 1,
        space: 1,
      ),
      iconTheme: const IconThemeData(color: AppColors.textSecondary, size: 20),
      listTileTheme: const ListTileThemeData(
        iconColor: AppColors.textSecondary,
        minVerticalPadding: 12,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll<Size>(Size(0, 48)),
          textStyle: WidgetStatePropertyAll<TextStyle?>(buttonText),
          padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
            EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          ),
          shape: const WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(borderRadius: AppBorderRadius.control),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll<Size>(Size(0, 48)),
          textStyle: WidgetStatePropertyAll<TextStyle?>(buttonText),
          padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
            EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          ),
          side: WidgetStateProperty.resolveWith(
            (states) => focusedOr(
              states,
              BorderSide(color: AppColors.borderDefault),
            ),
          ),
          shape: const WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(borderRadius: AppBorderRadius.control),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll<Size>(Size(0, 48)),
          textStyle: WidgetStatePropertyAll<TextStyle?>(buttonText),
          padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
            EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          ),
          shape: const WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(borderRadius: AppBorderRadius.control),
          ),
          side: WidgetStateProperty.resolveWith(
            (states) => focusedOr(states, null),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceContainer,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: inputBorder,
        enabledBorder: inputBorder,
        disabledBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: AppColors.borderSubtle),
        ),
        focusedBorder: inputBorder.copyWith(borderSide: focusSide),
        errorBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: AppColors.error, width: 1.5),
        ),
        focusedErrorBorder: inputBorder.copyWith(
          borderSide: const BorderSide(
            color: AppColors.error,
            width: AppColors.focusRingWidth,
          ),
        ),
        hintStyle: textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.surfaceContainerHigh,
        contentTextStyle: textTheme.bodyMedium,
        shape: const RoundedRectangleBorder(borderRadius: AppBorderRadius.control),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(strokeWidth: 2.6),
      tooltipTheme: TooltipThemeData(
        decoration: const BoxDecoration(
          color: AppColors.surfaceContainerHigh,
          borderRadius: AppBorderRadius.control,
        ),
        textStyle: textTheme.bodySmall,
      ),
      shadowColor: AppShadows.base.first.color,
    );
  }
}

extension AppThemeContextX on BuildContext {
  ThemeData get theme => Theme.of(this);

  ColorScheme get colors => theme.colorScheme;

  TextTheme get textTheme => theme.textTheme;
}
