import 'package:flutter/material.dart';

/// One category accent: [accent] for icons and figures, [container] for tile
/// backgrounds, [onContainer] for text placed on [container].
@immutable
class DTCategoryTone {
  const DTCategoryTone({
    required this.accent,
    required this.container,
    required this.onContainer,
  });

  final Color accent;
  final Color container;
  final Color onContainer;

  DTCategoryTone lerp(DTCategoryTone other, double t) => DTCategoryTone(
    accent: Color.lerp(accent, other.accent, t)!,
    container: Color.lerp(container, other.container, t)!,
    onContainer: Color.lerp(onContainer, other.onContainer, t)!,
  );
}

/// Category accents as a theme extension, so call sites never hard-code the
/// design hex values. Read with `DTCategoryColors.of(context)`.
@immutable
class DTCategoryColors extends ThemeExtension<DTCategoryColors> {
  const DTCategoryColors({
    required this.fuel,
    required this.expense,
    required this.service,
    required this.earnings,
    required this.neutral,
    required this.error,
  });

  final DTCategoryTone fuel;
  final DTCategoryTone expense;
  final DTCategoryTone service;
  final DTCategoryTone earnings;
  final DTCategoryTone neutral;
  final DTCategoryTone error;

  List<DTCategoryTone> get all => [fuel, expense, service, earnings, neutral, error];

  static const light = DTCategoryColors(
    fuel: DTCategoryTone(
      accent: Color(0xFF0B6E63),
      container: Color(0xFFD7EEE9),
      onContainer: Color(0xFF0A3F39),
    ),
    expense: DTCategoryTone(
      accent: Color(0xFF8A4B06),
      container: Color(0xFFFDEBD3),
      onContainer: Color(0xFF5C3204),
    ),
    service: DTCategoryTone(
      accent: Color(0xFF1F5A96),
      container: Color(0xFFE3EEF9),
      onContainer: Color(0xFF143D66),
    ),
    earnings: DTCategoryTone(
      accent: Color(0xFF4B3F9E),
      container: Color(0xFFE6E3F5),
      onContainer: Color(0xFF2F2766),
    ),
    neutral: DTCategoryTone(
      accent: Color(0xFF3D4845),
      container: Color(0xFFEDF1F0),
      onContainer: Color(0xFF16201D),
    ),
    error: DTCategoryTone(
      accent: Color(0xFFB3261E),
      container: Color(0xFFF9DEDC),
      onContainer: Color(0xFF410E0B),
    ),
  );

  static const dark = DTCategoryColors(
    fuel: DTCategoryTone(
      accent: Color(0xFF7FD6C8),
      container: Color(0xFF12403A),
      onContainer: Color(0xFFD7EEE9),
    ),
    expense: DTCategoryTone(
      accent: Color(0xFFF2B872),
      container: Color(0xFF4A2E0B),
      onContainer: Color(0xFFFDEBD3),
    ),
    service: DTCategoryTone(
      accent: Color(0xFF9CC3EE),
      container: Color(0xFF173553),
      onContainer: Color(0xFFE3EEF9),
    ),
    earnings: DTCategoryTone(
      accent: Color(0xFFBDB4F2),
      container: Color(0xFF302A5E),
      onContainer: Color(0xFFE6E3F5),
    ),
    neutral: DTCategoryTone(
      accent: Color(0xFFC2CCC9),
      container: Color(0xFF2A3331),
      onContainer: Color(0xFFE3EAE7),
    ),
    error: DTCategoryTone(
      accent: Color(0xFFFFB4AB),
      container: Color(0xFF5C1712),
      onContainer: Color(0xFFFFDAD6),
    ),
  );

  static DTCategoryColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<DTCategoryColors>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  @override
  DTCategoryColors copyWith({
    DTCategoryTone? fuel,
    DTCategoryTone? expense,
    DTCategoryTone? service,
    DTCategoryTone? earnings,
    DTCategoryTone? neutral,
    DTCategoryTone? error,
  }) {
    return DTCategoryColors(
      fuel: fuel ?? this.fuel,
      expense: expense ?? this.expense,
      service: service ?? this.service,
      earnings: earnings ?? this.earnings,
      neutral: neutral ?? this.neutral,
      error: error ?? this.error,
    );
  }

  @override
  DTCategoryColors lerp(ThemeExtension<DTCategoryColors>? other, double t) {
    if (other is! DTCategoryColors) return this;
    return DTCategoryColors(
      fuel: fuel.lerp(other.fuel, t),
      expense: expense.lerp(other.expense, t),
      service: service.lerp(other.service, t),
      earnings: earnings.lerp(other.earnings, t),
      neutral: neutral.lerp(other.neutral, t),
      error: error.lerp(other.error, t),
    );
  }
}
