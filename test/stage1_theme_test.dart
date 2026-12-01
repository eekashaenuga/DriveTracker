import 'dart:io';
import 'dart:math' as math;

import 'package:drivetracker/app/theme/dt_category_colors.dart';
import 'package:drivetracker/app/theme/dt_fonts.dart';
import 'package:drivetracker/app/theme/dt_theme.dart';
import 'package:drivetracker/app/theme/dt_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _luminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a), lb = _luminance(b);
  final hi = math.max(la, lb), lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  test('light theme uses the design key roles', () {
    final c = DTTheme.light().colorScheme;
    expect(c.primary, const Color(0xFF0B6E63));
    expect(c.surface, const Color(0xFFF4F7F6));
    expect(c.surfaceContainerLowest, const Color(0xFFFFFFFF));
    expect(c.outline, const Color(0xFFBFCBC7));
    expect(c.onSurface, const Color(0xFF16201D));
    expect(c.onSurfaceVariant, const Color(0xFF55625E));
    expect(c.error, const Color(0xFFB3261E));
  });

  test('category accents match the design in light mode', () {
    final c = DTTheme.light().extension<DTCategoryColors>()!;
    expect(c.fuel.accent, const Color(0xFF0B6E63));
    expect(c.fuel.container, const Color(0xFFD7EEE9));
    expect(c.expense.accent, const Color(0xFF8A4B06));
    expect(c.expense.container, const Color(0xFFFDEBD3));
    expect(c.service.accent, const Color(0xFF1F5A96));
    expect(c.service.container, const Color(0xFFE3EEF9));
    expect(c.earnings.accent, const Color(0xFF4B3F9E));
    expect(c.earnings.container, const Color(0xFFE6E3F5));
    expect(c.neutral.accent, const Color(0xFF3D4845));
    expect(c.neutral.container, const Color(0xFFEDF1F0));
    expect(c.error.accent, const Color(0xFFB3261E));
  });

  for (final theme in [DTTheme.light(), DTTheme.dark()]) {
    test('category text keeps 4.5:1 contrast in ${theme.brightness}', () {
      final c = theme.extension<DTCategoryColors>()!;
      final card = theme.colorScheme.surfaceContainerLowest;
      final surface = theme.colorScheme.surface;
      for (final tone in c.all) {
        for (final pair in <(Color, Color, String)>[
          (tone.accent, tone.container, 'accent/container'),
          (tone.onContainer, tone.container, 'onContainer/container'),
          (tone.accent, card, 'accent/card'),
          (tone.accent, surface, 'accent/surface'),
        ]) {
          expect(
            _contrast(pair.$1, pair.$2),
            greaterThanOrEqualTo(4.5),
            reason: '${pair.$3} ${pair.$1} on ${pair.$2}',
          );
        }
      }
      expect(
        _contrast(theme.colorScheme.onSurfaceVariant, card),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('${theme.brightness} theme uses the bundled font and V1.3 shapes', () {
      expect(theme.textTheme.bodyMedium?.fontFamily, DTFonts.family);
      expect(theme.textTheme.titleLarge?.fontFamily, DTFonts.family);
      final card = theme.cardTheme.shape! as RoundedRectangleBorder;
      expect(card.borderRadius, BorderRadius.circular(20));
      final chip = theme.chipTheme.shape! as RoundedRectangleBorder;
      expect(chip.borderRadius, BorderRadius.circular(10));
      expect(
        theme.filledButtonTheme.style!.shape!.resolve({}),
        isA<StadiumBorder>(),
      );
      expect(DTRadii.card, 20);
      expect(theme.extension<DTCategoryColors>(), isNotNull);
    });
  }

  test('Plus Jakarta Sans is bundled with its licence, never downloaded', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('family: PlusJakartaSans'));
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      final path = 'assets/fonts/PlusJakartaSans-$weight.ttf';
      expect(pubspec, contains(path));
      expect(File(path).lengthSync(), greaterThan(50000), reason: path);
    }
    for (final weight in [400, 500, 600, 700]) {
      expect(pubspec, contains('weight: $weight'));
    }
    expect(pubspec, contains(DTFonts.licenseAsset));
    expect(
      File(DTFonts.licenseAsset).readAsStringSync(),
      contains('SIL Open Font License'),
    );
    expect(pubspec, isNot(contains('google_fonts')));
    expect(
      File('lib/main.dart').readAsStringSync(),
      contains('DTFonts.registerLicenses()'),
    );
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    expect(manifest, isNot(contains('android.permission.INTERNET')));
  });

  testWidgets('the licence registry lists the bundled fonts', (tester) async {
    DTFonts.registerLicenses();
    final packages = <String>{};
    await tester.runAsync(() async {
      await for (final entry in LicenseRegistry.licenses) {
        packages.addAll(entry.packages);
      }
    });
    expect(packages, containsAll(['Plus Jakarta Sans', 'Noto Sans']));
  });
}
