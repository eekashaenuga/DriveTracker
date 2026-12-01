import 'package:flutter/material.dart';

import 'dt_category_colors.dart';

class DTSpacing {
  const DTSpacing._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 40;
}

class DTRadii {
  const DTRadii._();

  static const double xs = 6;
  static const double chip = 10;
  static const double card = 20;
  static const double control = 12;
  static const double fab = 20;
  static const double hero = 28;
  static const double sheet = 28;

  static BorderRadius get smallRadius => BorderRadius.circular(xs);
  static BorderRadius get chipRadius => BorderRadius.circular(chip);
  static BorderRadius get cardRadius => BorderRadius.circular(card);
  static BorderRadius get controlRadius => BorderRadius.circular(control);
  static BorderRadius get heroRadius => BorderRadius.circular(hero);
}

class DTIconSizes {
  const DTIconSizes._();

  static const double sm = 18;
  static const double md = 22;
  static const double lg = 30;
}

class DTDurations {
  const DTDurations._();

  static const Duration fast = Duration(milliseconds: 160);
  static const Duration normal = Duration(milliseconds: 240);
  static const Duration slow = Duration(milliseconds: 420);
}

/// Accent helpers, now backed by [DTCategoryColors] so every screen follows
/// the V1.3 category palette in light and dark.
class DTAccents {
  const DTAccents._();

  static DTCategoryColors _c(BuildContext context) =>
      DTCategoryColors.of(context);

  static Color fuel(BuildContext context) => _c(context).fuel.accent;

  static Color service(BuildContext context) => _c(context).service.accent;

  static Color expense(BuildContext context) => _c(context).expense.accent;

  static Color income(BuildContext context) => _c(context).earnings.accent;

  static Color earnings(BuildContext context) => _c(context).earnings.accent;

  static Color odometer(BuildContext context) => _c(context).neutral.accent;

  static Color maintenance(BuildContext context) => _c(context).service.accent;

  static Color documents(BuildContext context) => _c(context).neutral.accent;

  static Color storage(BuildContext context) => _c(context).neutral.accent;

  static Color neutral(BuildContext context) {
    return Theme.of(context).colorScheme.primary;
  }

  static Color warning(BuildContext context) => _c(context).expense.accent;

  static Color danger(BuildContext context) {
    return Theme.of(context).colorScheme.error;
  }
}
