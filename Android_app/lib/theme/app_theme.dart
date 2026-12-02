import 'package:flutter/material.dart';

class AppStatusColors extends ThemeExtension<AppStatusColors> {
  final Color success;
  final Color danger;
  final Color info;
  final Color warning;
  final Color border;
  final Color textMuted;

  const AppStatusColors({
    required this.success,
    required this.danger,
    required this.info,
    required this.warning,
    required this.border,
    required this.textMuted,
  });

  @override
  AppStatusColors copyWith({
    Color? success,
    Color? danger,
    Color? info,
    Color? warning,
    Color? border,
    Color? textMuted,
  }) {
    return AppStatusColors(
      success: success ?? this.success,
      danger: danger ?? this.danger,
      info: info ?? this.info,
      warning: warning ?? this.warning,
      border: border ?? this.border,
      textMuted: textMuted ?? this.textMuted,
    );
  }

  @override
  AppStatusColors lerp(ThemeExtension<AppStatusColors>? other, double t) {
    if (other is! AppStatusColors) return this;
    return AppStatusColors(
      success: Color.lerp(success, other.success, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      info: Color.lerp(info, other.info, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      border: Color.lerp(border, other.border, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
    );
  }
}

extension AppThemeX on BuildContext {
  AppStatusColors get statusColors =>
      Theme.of(this).extension<AppStatusColors>() ?? AppTheme.lightStatus;
}

class AppTheme {
  static const Color primaryAmber = Color(0xFFFDBA21);
  static const Color primaryAmberDark = Color(0xFFD99807);

  static const Color lightBg = Color(0xFFF8FAFC);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightText = Color(0xFF1E293B);
  static const Color lightMuted = Color(0xFF64748B);
  static const Color lightBorder = Color(0xFFE2E8F0);

  static const Color darkBg = Color(0xFF0F172A);
  static const Color darkSurface = Color(0xFF1E293B);
  static const Color darkText = Color(0xFFF8FAFC);
  static const Color darkMuted = Color(0xFF94A3B8);
  static const Color darkBorder = Color(0xFF334155);

  static const AppStatusColors lightStatus = AppStatusColors(
    success: Color(0xFF16A34A),
    danger: Color(0xFFDC2626),
    info: Color(0xFF2563EB),
    warning: Color(0xFFEA580C),
    border: lightBorder,
    textMuted: lightMuted,
  );

  static const AppStatusColors darkStatus = AppStatusColors(
    success: Color(0xFF22C55E),
    danger: Color(0xFFEF4444),
    info: Color(0xFF3B82F6),
    warning: Color(0xFFF97316),
    border: darkBorder,
    textMuted: darkMuted,
  );

  static ThemeData light() => _build(
        brightness: Brightness.light,
        bg: lightBg,
        surface: lightSurface,
        textMain: lightText,
        textMuted: lightMuted,
        border: lightBorder,
        status: lightStatus,
      );

  static ThemeData dark() => _build(
        brightness: Brightness.dark,
        bg: darkBg,
        surface: darkSurface,
        textMain: darkText,
        textMuted: darkMuted,
        border: darkBorder,
        status: darkStatus,
      );

  static ThemeData _build({
    required Brightness brightness,
    required Color bg,
    required Color surface,
    required Color textMain,
    required Color textMuted,
    required Color border,
    required AppStatusColors status,
  }) {
    final scheme = ColorScheme.fromSeed(
      seedColor: primaryAmber,
      brightness: brightness,
      primary: primaryAmber,
      onPrimary: const Color(0xFF0F172A),
      surface: surface,
      onSurface: textMain,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      extensions: [status],
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: textMain,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: textMain,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: brightness == Brightness.light ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: primaryAmber, width: 1.8),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primaryAmber,
          foregroundColor: const Color(0xFF0F172A),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textMain,
          side: BorderSide(color: border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return const Color(0xFF0F172A);
          return textMuted;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return primaryAmber;
          return border;
        }),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: primaryAmber,
        thumbColor: primaryAmber,
        inactiveTrackColor: border,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 66,
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: primaryAmber.withValues(alpha: 0.24),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final terpilih = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: terpilih ? FontWeight.w700 : FontWeight.w600,
            color: terpilih ? textMain : textMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final terpilih = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 22,
            color: terpilih ? primaryAmberDark : textMuted,
          );
        }),
      ),
    );
  }
}
