import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// iOS-inspired, minimal design tokens that work on both platforms.
///
/// * System grouped backgrounds, inset grouped lists, no shadows.
/// * One accent colour. Semantic colours are always paired with an icon and
///   a word, never used alone.
/// * Text colours meet WCAG AA (4.5:1) against their backgrounds; the stock
///   iOS blue (#007AFF) is 4.0:1 on white, so light mode uses #0070E0.
/// * System font (SF on iOS, Roboto on Android): nothing bundled, no size cost.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.groupedBackground,
    required this.cell,
    required this.separator,
    required this.label,
    required this.secondaryLabel,
    required this.tertiaryLabel,
    required this.accent,
    required this.success,
    required this.warning,
    required this.danger,
    required this.fill,
  });

  final Color groupedBackground;
  final Color cell;
  final Color separator;
  final Color label;
  final Color secondaryLabel;
  final Color tertiaryLabel;
  final Color accent;
  final Color success;
  final Color warning;
  final Color danger;

  /// Subtle fill for chips, icon wells and inactive controls.
  final Color fill;

  static const light = AppColors(
    groupedBackground: Color(0xFFF2F2F7),
    cell: Color(0xFFFFFFFF),
    separator: Color(0xFFD1D1D6),
    label: Color(0xFF000000),
    secondaryLabel: Color(0xFF5E5E63),
    tertiaryLabel: Color(0xFF8A8A8E),
    accent: Color(0xFF0070E0),
    success: Color(0xFF1F8037),
    warning: Color(0xFFB25000),
    danger: Color(0xFFD70015),
    fill: Color(0xFFE9E9EE),
  );

  static const dark = AppColors(
    groupedBackground: Color(0xFF000000),
    cell: Color(0xFF1C1C1E),
    separator: Color(0xFF38383A),
    label: Color(0xFFFFFFFF),
    secondaryLabel: Color(0xFFAEAEB2),
    tertiaryLabel: Color(0xFF8E8E93),
    accent: Color(0xFF0A84FF),
    success: Color(0xFF30D158),
    warning: Color(0xFFFF9F0A),
    danger: Color(0xFFFF453A),
    fill: Color(0xFF2C2C2E),
  );

  @override
  AppColors copyWith({
    Color? groupedBackground,
    Color? cell,
    Color? separator,
    Color? label,
    Color? secondaryLabel,
    Color? tertiaryLabel,
    Color? accent,
    Color? success,
    Color? warning,
    Color? danger,
    Color? fill,
  }) {
    return AppColors(
      groupedBackground: groupedBackground ?? this.groupedBackground,
      cell: cell ?? this.cell,
      separator: separator ?? this.separator,
      label: label ?? this.label,
      secondaryLabel: secondaryLabel ?? this.secondaryLabel,
      tertiaryLabel: tertiaryLabel ?? this.tertiaryLabel,
      accent: accent ?? this.accent,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      fill: fill ?? this.fill,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) {
      return this;
    }
    return AppColors(
      groupedBackground: Color.lerp(groupedBackground, other.groupedBackground, t)!,
      cell: Color.lerp(cell, other.cell, t)!,
      separator: Color.lerp(separator, other.separator, t)!,
      label: Color.lerp(label, other.label, t)!,
      secondaryLabel: Color.lerp(secondaryLabel, other.secondaryLabel, t)!,
      tertiaryLabel: Color.lerp(tertiaryLabel, other.tertiaryLabel, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      fill: Color.lerp(fill, other.fill, t)!,
    );
  }
}

extension AppThemeContext on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>() ?? AppColors.light;
  TextTheme get text => Theme.of(this).textTheme;
}

class AppTheme {
  const AppTheme._();

  static const double radius = 12;
  static const double gutter = 16;

  static ThemeData get light => _build(AppColors.light, Brightness.light);
  static ThemeData get dark => _build(AppColors.dark, Brightness.dark);

  static ThemeData _build(AppColors c, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    // White on #0A84FF is only 3.6:1, so dark-mode buttons use a deeper fill.
    final buttonFill = isDark ? const Color(0xFF0062CC) : c.accent;

    final scheme = ColorScheme(
      brightness: brightness,
      primary: c.accent,
      onPrimary: Colors.white,
      secondary: c.accent,
      onSecondary: Colors.white,
      error: c.danger,
      onError: Colors.white,
      surface: c.cell,
      onSurface: c.label,
      onSurfaceVariant: c.secondaryLabel,
      surfaceContainerLowest: c.groupedBackground,
      surfaceContainerLow: c.groupedBackground,
      surfaceContainer: c.cell,
      surfaceContainerHigh: c.cell,
      surfaceContainerHighest: c.fill,
      outline: c.separator,
      outlineVariant: c.separator,
    );

    const tight = -0.4;
    final textTheme = TextTheme(
      headlineLarge: TextStyle(fontSize: 34, fontWeight: FontWeight.w700, letterSpacing: tight, color: c.label),
      headlineMedium: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: tight, color: c.label),
      headlineSmall: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: tight, color: c.label),
      titleLarge: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: c.label),
      titleMedium: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: c.label),
      titleSmall: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: c.label),
      bodyLarge: TextStyle(fontSize: 17, color: c.label),
      bodyMedium: TextStyle(fontSize: 15, color: c.label),
      bodySmall: TextStyle(fontSize: 13, color: c.secondaryLabel),
      labelLarge: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      labelMedium: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: c.secondaryLabel),
      labelSmall: TextStyle(fontSize: 12, color: c.secondaryLabel),
    );

    const shape = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(radius)));
    const minTap = Size(44, 50);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      textTheme: textTheme,
      scaffoldBackgroundColor: c.groupedBackground,
      canvasColor: c.groupedBackground,
      extensions: <ThemeExtension<dynamic>>[c],
      splashFactory: NoSplash.splashFactory,
      highlightColor: c.fill,
      dividerColor: c.separator,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      cupertinoOverrideTheme: CupertinoThemeData(
        brightness: brightness,
        primaryColor: c.accent,
        scaffoldBackgroundColor: c.groupedBackground,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: c.groupedBackground,
        surfaceTintColor: Colors.transparent,
        foregroundColor: c.accent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: textTheme.titleMedium,
        iconTheme: IconThemeData(color: c.accent),
        actionsIconTheme: IconThemeData(color: c.accent),
      ),
      cardTheme: CardThemeData(
        color: c.cell,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: shape,
        surfaceTintColor: Colors.transparent,
      ),
      dividerTheme: DividerThemeData(color: c.separator, thickness: 0.5, space: 0.5),
      listTileTheme: ListTileThemeData(
        tileColor: c.cell,
        iconColor: c.accent,
        textColor: c.label,
        minVerticalPadding: 10,
        contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 12),
        titleTextStyle: textTheme.bodyLarge,
        subtitleTextStyle: textTheme.bodySmall,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: buttonFill,
          foregroundColor: Colors.white,
          disabledBackgroundColor: c.fill,
          disabledForegroundColor: c.tertiaryLabel,
          minimumSize: minTap,
          shape: shape,
          textStyle: textTheme.labelLarge,
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.accent,
          backgroundColor: c.cell,
          minimumSize: minTap,
          shape: shape,
          side: BorderSide.none,
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.accent,
          minimumSize: const Size(44, 44),
          textStyle: textTheme.bodyLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: c.accent, minimumSize: const Size(44, 44)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.cell,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: TextStyle(color: c.tertiaryLabel),
        labelStyle: TextStyle(color: c.secondaryLabel),
        border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(radius)), borderSide: BorderSide.none),
        enabledBorder: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(radius)), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(radius)),
          borderSide: BorderSide(color: c.accent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(radius)),
          borderSide: BorderSide(color: c.danger, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(radius)),
          borderSide: BorderSide(color: c.danger, width: 1.5),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.cell,
        surfaceTintColor: Colors.transparent,
        indicatorColor: Colors.transparent,
        elevation: 0,
        height: 64,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? c.accent : c.tertiaryLabel,
            size: 26,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: states.contains(WidgetState.selected) ? c.accent : c.tertiaryLabel,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? const Color(0xFF3A3A3C) : const Color(0xFF1C1C1E),
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 15),
        actionTextColor: isDark ? c.accent : const Color(0xFF64B5FF),
        shape: shape,
        elevation: 0,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.groupedBackground,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: c.tertiaryLabel,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.cell,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(14))),
        titleTextStyle: textTheme.titleMedium,
        contentTextStyle: textTheme.bodyMedium,
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? c.success : c.fill,
        ),
        thumbColor: const WidgetStatePropertyAll<Color>(Colors.white),
        trackOutlineColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: c.accent, linearTrackColor: c.fill),
    );
  }
}
