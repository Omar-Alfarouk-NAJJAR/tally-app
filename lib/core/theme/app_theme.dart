import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'app_typography.dart';

/// Tally uygulamasının Material 3 tabanlı Açık ve Koyu tema yapılandırmalarını üretir.
///
/// Tasarım ilkeleri:
/// - Ağır gölgeler (`elevation`) ve mor/neon renk geçişleri kullanılmaz.
/// - Yüzeyler birbirinden `1px` inceliğinde zarif kenarlıklarla ayrılır.
/// - Tek vurgu rengi olarak Orman Zümrüdü ([AppColors.accent]) kullanılır.
abstract final class AppTheme {
  /// Kart ve butonlarda kullanılan standart köşe yuvarlaklığı.
  static const double borderRadius = 10.0;

  /// Açık tema için durum çubuğu ve alt sistem gezinme çubuğu stili (beyaz yüzey, koyu simgeler).
  static const SystemUiOverlayStyle lightSystemOverlayStyle =
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: AppColors.lightSurface,
        systemNavigationBarDividerColor: AppColors.lightBorder,
        systemNavigationBarIconBrightness: Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      );

  /// Koyu tema için durum çubuğu ve alt sistem gezinme çubuğu stili (koyu yüzey, açık simgeler).
  static const SystemUiOverlayStyle darkSystemOverlayStyle =
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: AppColors.darkSurface,
        systemNavigationBarDividerColor: AppColors.darkBorder,
        systemNavigationBarIconBrightness: Brightness.light,
        systemNavigationBarContrastEnforced: false,
      );

  /// Canlı kamera ekranı için aktif temadan bağımsız koyu sistem çubuğu stili.
  static const SystemUiOverlayStyle cameraSystemOverlayStyle =
      darkSystemOverlayStyle;

  /// Verilen [brightness] değerine karşılık gelen sistem çubuğu stilini döndürür.
  static SystemUiOverlayStyle overlayStyleFor(Brightness brightness) =>
      brightness == Brightness.dark
      ? darkSystemOverlayStyle
      : lightSystemOverlayStyle;

  /// Açık tema ([Brightness.light]) yapılandırmasını döndürür.
  static ThemeData get lightTheme => _buildTheme(brightness: Brightness.light);

  /// Koyu tema ([Brightness.dark]) yapılandırmasını döndürür.
  static ThemeData get darkTheme => _buildTheme(brightness: Brightness.dark);

  static ThemeData _buildTheme({required Brightness brightness}) {
    final bool isDark = brightness == Brightness.dark;

    final Color background = isDark
        ? AppColors.darkBackground
        : AppColors.lightBackground;
    final Color surface = isDark
        ? AppColors.darkSurface
        : AppColors.lightSurface;
    final Color surfaceMuted = isDark
        ? AppColors.darkSurfaceMuted
        : AppColors.lightSurfaceMuted;
    final Color border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final Color textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.lightTextPrimary;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final Color accentSubtle = isDark
        ? AppColors.accentSubtleDark
        : AppColors.accentSubtleLight;

    final ColorScheme colorScheme = ColorScheme(
      brightness: brightness,
      primary: AppColors.accent,
      onPrimary: Colors.white,
      primaryContainer: accentSubtle,
      onPrimaryContainer: isDark ? AppColors.accent : AppColors.accentPressed,
      secondary: AppColors.accent,
      onSecondary: Colors.white,
      secondaryContainer: surfaceMuted,
      onSecondaryContainer: textPrimary,
      error: AppColors.error,
      onError: Colors.white,
      surface: surface,
      onSurface: textPrimary,
      onSurfaceVariant: textSecondary,
      outline: border,
      outlineVariant: border,
      shadow: Colors.transparent,
      scrim: Colors.black54,
      inverseSurface: textPrimary,
      onInverseSurface: surface,
      inversePrimary: AppColors.accent,
      surfaceContainerHighest: surfaceMuted,
    );

    final TextTheme textTheme = AppTypography.buildTextTheme(
      primaryColor: textPrimary,
      secondaryColor: textSecondary,
    );

    final RoundedRectangleBorder defaultShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(borderRadius),
      side: BorderSide(color: border, width: 1.0),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      dividerColor: border,
      textTheme: textTheme,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: background,
        foregroundColor: textPrimary,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
        systemOverlayStyle: isDark
            ? darkSystemOverlayStyle
            : lightSystemOverlayStyle,
        shape: Border(bottom: BorderSide(color: border, width: 1.0)),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: defaultShape,
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1.0, space: 1.0),
      navigationBarTheme: NavigationBarThemeData(
        elevation: 0,
        height: 64,
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        indicatorColor: accentSubtle,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData>((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: AppColors.accent, size: 22);
          }
          return IconThemeData(color: textSecondary, size: 22);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>((states) {
          if (states.contains(WidgetState.selected)) {
            return textTheme.labelMedium!.copyWith(
              color: isDark ? AppColors.accent : AppColors.accentPressed,
              fontWeight: FontWeight.w600,
            );
          }
          return textTheme.labelMedium!;
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        elevation: 0,
        backgroundColor: surface,
        indicatorColor: accentSubtle,
        selectedIconTheme: const IconThemeData(
          color: AppColors.accent,
          size: 22,
        ),
        unselectedIconTheme: IconThemeData(color: textSecondary, size: 22),
        selectedLabelTextStyle: textTheme.labelMedium!.copyWith(
          color: isDark ? AppColors.accent : AppColors.accentPressed,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelTextStyle: textTheme.labelMedium,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          backgroundColor: AppColors.accent,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          textStyle: textTheme.labelLarge,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(borderRadius),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          elevation: 0,
          foregroundColor: textPrimary,
          backgroundColor: surface,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          textStyle: textTheme.labelLarge,
          side: BorderSide(color: border, width: 1.0),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(borderRadius),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        hintStyle: textTheme.bodyMedium,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(borderRadius),
          borderSide: BorderSide(color: border, width: 1.0),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(borderRadius),
          borderSide: BorderSide(color: border, width: 1.0),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(borderRadius),
          borderSide: const BorderSide(color: AppColors.accent, width: 1.4),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith<Color>((states) {
          if (states.contains(WidgetState.selected)) {
            return Colors.white;
          }
          return textSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith<Color>((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.accent;
          }
          return surfaceMuted;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith<Color>((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.accent;
          }
          return border;
        }),
      ),
    );
  }
}
