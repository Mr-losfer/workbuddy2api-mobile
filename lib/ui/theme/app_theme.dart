import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

/// 语义色（成功 / 警告 / 危险 / 图表配色），随亮暗主题切换。
@immutable
class AppColors extends ThemeExtension<AppColors> {
  final Color success;
  final Color warning;
  final Color danger;
  final Color info;
  final Color chartLine;
  final Color chartFill;
  final Color chartAlt;
  final Color grid;

  const AppColors({
    required this.success,
    required this.warning,
    required this.danger,
    required this.info,
    required this.chartLine,
    required this.chartFill,
    required this.chartAlt,
    required this.grid,
  });

  static const dark = AppColors(
    success: Color(0xFF34D399),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFF87171),
    info: Color(0xFF60A5FA),
    chartLine: Color(0xFF5B9DFF),
    chartFill: Color(0x335B9DFF),
    chartAlt: Color(0xFF2DD4BF),
    grid: Color(0x14FFFFFF),
  );

  static const light = AppColors(
    success: Color(0xFF059669),
    warning: Color(0xFFD97706),
    danger: Color(0xFFDC2626),
    info: Color(0xFF2563EB),
    chartLine: Color(0xFF2563EB),
    chartFill: Color(0x1F2563EB),
    chartAlt: Color(0xFF0D9488),
    grid: Color(0x14000000),
  );

  @override
  AppColors copyWith({
    Color? success,
    Color? warning,
    Color? danger,
    Color? info,
    Color? chartLine,
    Color? chartFill,
    Color? chartAlt,
    Color? grid,
  }) {
    return AppColors(
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      info: info ?? this.info,
      chartLine: chartLine ?? this.chartLine,
      chartFill: chartFill ?? this.chartFill,
      chartAlt: chartAlt ?? this.chartAlt,
      grid: grid ?? this.grid,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      info: Color.lerp(info, other.info, t)!,
      chartLine: Color.lerp(chartLine, other.chartLine, t)!,
      chartFill: Color.lerp(chartFill, other.chartFill, t)!,
      chartAlt: Color.lerp(chartAlt, other.chartAlt, t)!,
      grid: Color.lerp(grid, other.grid, t)!,
    );
  }
}

extension AppColorsX on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>() ?? AppColors.dark;
}

class AppTheme {
  AppTheme._();

  static const seed = Color(0xFF4F8CFF);
  static const accent = Color(0xFF2DD4BF);

  static const _fontFeatures = [FontFeature.tabularFigures()];

  static ThemeData dark() => _build(Brightness.dark);
  static ThemeData light() => _build(Brightness.light);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
      primary: isDark ? const Color(0xFF6FA8FF) : const Color(0xFF2563EB),
      secondary: isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0D9488),
      surface: isDark ? const Color(0xFF0D1119) : const Color(0xFFF6F7FB),
      error: isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626),
    );

    final textTheme = Typography.material2021(platform: TargetPlatform.android)
        .white
        .apply(
          bodyColor: isDark ? const Color(0xFFE8EDF7) : const Color(0xFF111827),
          displayColor: isDark ? const Color(0xFFF4F8FF) : const Color(0xFF0B1220),
        )
        .copyWith(
      displaySmall: TextStyle(
        fontSize: 34,
        height: 1.1,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.8,
        fontFeatures: _fontFeatures,
        color: isDark ? const Color(0xFFF4F8FF) : const Color(0xFF0B1220),
      ),
      headlineMedium: TextStyle(
        fontSize: 26,
        height: 1.2,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
        color: isDark ? const Color(0xFFF4F8FF) : const Color(0xFF0B1220),
      ),
      headlineSmall: TextStyle(
        fontSize: 20,
        height: 1.25,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        color: isDark ? const Color(0xFFF0F4FC) : const Color(0xFF111827),
      ),
      titleLarge: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: isDark ? const Color(0xFFE8EDF7) : const Color(0xFF111827),
      ),
      titleMedium: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: isDark ? const Color(0xFFDDE5F2) : const Color(0xFF1F2937),
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        height: 1.45,
        color: isDark ? const Color(0xFFB7C2D6) : const Color(0xFF4B5563),
      ),
      bodySmall: TextStyle(
        fontSize: 12,
        height: 1.4,
        color: isDark ? const Color(0xFF8593AA) : const Color(0xFF6B7280),
      ),
      labelSmall: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
        color: isDark ? const Color(0xFF7C8AA1) : const Color(0xFF8A94A6),
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: isDark ? const Color(0xFF070A10) : const Color(0xFFF4F6FB),
      textTheme: textTheme,
      splashFactory: InkSparkle.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
      }),
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? const Color(0xFF070A10) : const Color(0xFFF4F6FB),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 20,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: isDark ? const Color(0xFFF4F8FF) : const Color(0xFF0B1220),
        ),
      ),
      cardTheme: CardTheme(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: isDark ? const Color(0xFF0F141D) : Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(
            color: isDark ? const Color(0xFF1B2432) : const Color(0xFFE6EAF2),
          ),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: isDark ? const Color(0xFF1B2432) : const Color(0xFFECF0F6),
        thickness: 1,
        space: 1,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        elevation: 0,
        backgroundColor: isDark ? const Color(0xFF0B1017) : Colors.white,
        surfaceTintColor: Colors.transparent,
        indicatorColor: isDark ? const Color(0xFF1B2F4D) : const Color(0xFFE3EDFF),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? (isDark ? const Color(0xFF8FBBFF) : const Color(0xFF1D4ED8))
                : (isDark ? const Color(0xFF7C8AA1) : const Color(0xFF8A94A6)),
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 23,
            color: selected
                ? (isDark ? const Color(0xFF8FBBFF) : const Color(0xFF1D4ED8))
                : (isDark ? const Color(0xFF7C8AA1) : const Color(0xFF8A94A6)),
          );
        }),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 46),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          side: BorderSide(color: isDark ? const Color(0xFF26313F) : const Color(0xFFDCE3EF)),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? const Color(0xFF101722) : const Color(0xFFF8FAFD),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        hintStyle: TextStyle(
          fontSize: 14,
          color: isDark ? const Color(0xFF66748A) : const Color(0xFF9AA4B5),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: isDark ? const Color(0xFF222D3D) : const Color(0xFFE1E7F0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: isDark ? const Color(0xFF222D3D) : const Color(0xFFE1E7F0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: isDark ? const Color(0xFF0F141D) : Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        showDragHandle: true,
        dragHandleColor: isDark ? const Color(0xFF2C3746) : const Color(0xFFD5DDEA),
      ),
      dialogTheme: DialogTheme(
        backgroundColor: isDark ? const Color(0xFF101620) : Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? const Color(0xFF1B2430) : const Color(0xFF111827),
        contentTextStyle: const TextStyle(fontSize: 13.5, color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: isDark ? const Color(0xFF141B26) : const Color(0xFFF1F4FA),
        side: BorderSide.none,
        labelStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      ),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      ),
      extensions: [isDark ? AppColors.dark : AppColors.light],
    );
  }

  /// 数字专用样式（等宽数字，避免跳动）。
  static TextStyle numeric(BuildContext context, {double size = 30, FontWeight weight = FontWeight.w700, Color? color}) {
    return TextStyle(
      fontSize: size,
      height: 1.05,
      fontWeight: weight,
      letterSpacing: -0.8,
      fontFeatures: _fontFeatures,
      color: color ?? Theme.of(context).colorScheme.onSurface,
    );
  }
}
