import 'package:flutter/material.dart';

/// Vehnora V1.3 palette inputs (docs/design/screens). UI code reads the
/// generated Material roles and [DTCategoryColors], never these directly.
class DTBrandColors {
  const DTBrandColors._();

  static const primarySeed = Color(0xFF0B6E63);

  // Light roles tuned to the design.
  static const lightPrimary = Color(0xFF0B6E63);
  static const lightSurface = Color(0xFFF4F7F6);
  static const lightCard = Color(0xFFFFFFFF);
  static const lightOutline = Color(0xFFBFCBC7);
  static const lightOutlineVariant = Color(0xFFE3E9E7);
  static const lightOnSurface = Color(0xFF16201D);
  static const lightOnSurfaceVariant = Color(0xFF55625E);
  static const lightError = Color(0xFFB3261E);

  // Dark equivalents; every text role keeps at least 4.5:1 on its surface.
  static const darkPrimary = Color(0xFF7FD6C8);
  static const darkSurface = Color(0xFF0E1513);
  static const darkCard = Color(0xFF18211F);
  static const darkOutline = Color(0xFF52605C);
  static const darkOutlineVariant = Color(0xFF2B3532);
  static const darkOnSurface = Color(0xFFE3EAE7);
  static const darkOnSurfaceVariant = Color(0xFFB4C1BD);
  static const darkError = Color(0xFFFFB4AB);
}
