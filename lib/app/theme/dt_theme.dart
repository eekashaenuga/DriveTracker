import 'package:flutter/material.dart';

import 'dt_brand_colors.dart';
import 'dt_category_colors.dart';
import 'dt_fonts.dart';
import 'dt_tokens.dart';

class DTTheme {
  const DTTheme._();

  static ThemeData light() => _themeFromScheme(
    _scheme(Brightness.light),
    DTCategoryColors.light,
  );

  static ThemeData dark() => _themeFromScheme(
    _scheme(Brightness.dark),
    DTCategoryColors.dark,
  );

  static ColorScheme _scheme(Brightness brightness) {
    final base = ColorScheme.fromSeed(
      seedColor: DTBrandColors.primarySeed,
      brightness: brightness,
    );
    final warning = ColorScheme.fromSeed(
      seedColor: DTCategoryColors.light.expense.accent,
      brightness: brightness,
    );
    final light = brightness == Brightness.light;
    // Key roles tuned to docs/design/screens; the rest stay tonal.
    return base.copyWith(
      primary: light ? DTBrandColors.lightPrimary : DTBrandColors.darkPrimary,
      onPrimary: light ? Colors.white : const Color(0xFF00372F),
      surface: light ? DTBrandColors.lightSurface : DTBrandColors.darkSurface,
      onSurface: light
          ? DTBrandColors.lightOnSurface
          : DTBrandColors.darkOnSurface,
      onSurfaceVariant: light
          ? DTBrandColors.lightOnSurfaceVariant
          : DTBrandColors.darkOnSurfaceVariant,
      surfaceContainerLowest: light
          ? DTBrandColors.lightCard
          : const Color(0xFF0A100E),
      surfaceContainerLow: light
          ? DTBrandColors.lightCard
          : DTBrandColors.darkCard,
      surfaceContainer: light
          ? const Color(0xFFEDF1F0)
          : const Color(0xFF1E2826),
      surfaceContainerHigh: light
          ? const Color(0xFFE3E9E7)
          : const Color(0xFF252F2D),
      surfaceContainerHighest: light
          ? const Color(0xFFDDE5E2)
          : const Color(0xFF2E3936),
      outline: light ? DTBrandColors.lightOutline : DTBrandColors.darkOutline,
      outlineVariant: light
          ? DTBrandColors.lightOutlineVariant
          : DTBrandColors.darkOutlineVariant,
      error: light ? DTBrandColors.lightError : DTBrandColors.darkError,
      onError: light ? Colors.white : const Color(0xFF690005),
      tertiary: warning.primary,
      onTertiary: warning.onPrimary,
      tertiaryContainer: warning.primaryContainer,
      onTertiaryContainer: warning.onPrimaryContainer,
      tertiaryFixed: warning.primaryFixed,
      tertiaryFixedDim: warning.primaryFixedDim,
      onTertiaryFixed: warning.onPrimaryFixed,
      onTertiaryFixedVariant: warning.onPrimaryFixedVariant,
    );
  }

  static ThemeData _themeFromScheme(
    ColorScheme scheme,
    DTCategoryColors categories,
  ) {
    final textTheme = Typography.material2021().black.apply(
      fontFamily: DTFonts.family,
      displayColor: scheme.onSurface,
      bodyColor: scheme.onSurface,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: DTFonts.family,
      colorScheme: scheme,
      extensions: [categories],
      scaffoldBackgroundColor: scheme.surface,
      textTheme: textTheme,
      visualDensity: VisualDensity.standard,
      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: scheme.onSurface,
          fontWeight: FontWeight.w500,
        ),
        iconTheme: IconThemeData(color: scheme.onSurfaceVariant),
        actionsIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: DTRadii.cardRadius),
        color: scheme.surfaceContainerLowest,
      ),
      listTileTheme: ListTileThemeData(
        minTileHeight: 64,
        shape: RoundedRectangleBorder(borderRadius: DTRadii.cardRadius),
        iconColor: scheme.primary,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: DTSpacing.md,
          vertical: DTSpacing.xs,
        ),
        titleTextStyle: textTheme.bodyLarge?.copyWith(
          color: scheme.onSurface,
          fontWeight: FontWeight.w500,
        ),
        subtitleTextStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest,
        border: OutlineInputBorder(
          borderRadius: DTRadii.controlRadius,
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: DTRadii.controlRadius,
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: DTRadii.controlRadius,
          borderSide: BorderSide(color: scheme.primary, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: DTRadii.controlRadius,
          borderSide: BorderSide(color: scheme.error, width: 1.2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: DTRadii.controlRadius,
          borderSide: BorderSide(color: scheme.error, width: 1.4),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: DTSpacing.lg,
          vertical: DTSpacing.md,
        ),
        helperMaxLines: 3,
        errorMaxLines: 3,
        labelStyle: TextStyle(color: scheme.onSurfaceVariant),
        floatingLabelStyle: TextStyle(
          color: scheme.primary,
          fontWeight: FontWeight.w500,
        ),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontWeight: FontWeight.w500),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        elevation: 3,
        highlightElevation: 2,
        sizeConstraints: const BoxConstraints.tightFor(width: 60, height: 60),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DTRadii.fab),
        ),
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: const StadiumBorder(),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontWeight: FontWeight.w500),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size.square(48),
          shape: RoundedRectangleBorder(borderRadius: DTRadii.controlRadius),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: DTRadii.chipRadius),
        side: BorderSide(color: scheme.outlineVariant),
        selectedColor: scheme.primaryContainer.withValues(alpha: 0.72),
        labelStyle: textTheme.labelLarge?.copyWith(
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w500,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: DTRadii.controlRadius),
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontWeight: FontWeight.w500),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbIcon: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const Icon(Icons.check_rounded, size: 16);
          }
          return null;
        }),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(DTRadii.sheet),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(borderRadius: DTRadii.heroRadius),
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: scheme.onSurface,
          fontWeight: FontWeight.w500,
        ),
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        shape: RoundedRectangleBorder(borderRadius: DTRadii.controlRadius),
        color: scheme.surfaceContainer,
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.55),
        space: DTSpacing.lg,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainerLowest,
        indicatorColor: categories.fuel.container,
        indicatorShape: const StadiumBorder(),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? categories.fuel.accent
                : scheme.onSurfaceVariant,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: DTFonts.family,
            fontSize: 12,
            color: states.contains(WidgetState.selected)
                ? scheme.onSurface
                : scheme.onSurfaceVariant,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: DTRadii.cardRadius),
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onInverseSurface,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
