import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/golden_fonts.dart';
import 'helpers/stage1_harness.dart';
import 'stage1_home_test.dart' show seedFullHome;
import 'stage1_add_sheet_test.dart' show seedRepeatable;

/// Home and the Add sheet on a 390×844 phone, light and dark, at text scale
/// 1.0 and 2.0. Regenerate with `flutter test --update-goldens
/// test/stage1_golden_test.dart` after an intended visual change.
void main() {
  setUpAll(loadGoldenFonts);

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    for (final scale in [1.0, 2.0]) {
      final name = '${mode.name}_${scale == 1.0 ? '1x' : '2x'}';

      testWidgets('Home $name', (t) async {
        await Stage1App.pump(
          t,
          seed: seedFullHome,
          themeMode: mode,
          textScale: scale,
          devicePixelRatio: 2,
        );
        await drainAsync(t);
        await _withRealShadows(
          t,
          () => expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('goldens/home_$name.png'),
          ),
        );
      });

      testWidgets('Add sheet $name', (t) async {
        await Stage1App.pump(
          t,
          seed: seedRepeatable,
          themeMode: mode,
          textScale: scale,
          devicePixelRatio: 2,
        );
        await tapAndSettle(t, find.byKey(const Key('mainActionButton')));
        await pumpUntil(t, find.byKey(const Key('addRecordSheet')));
        await t.pump(const Duration(milliseconds: 500));
        await drainAsync(t);
        await _withRealShadows(
          t,
          () => expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('goldens/add_sheet_$name.png'),
          ),
        );
      });
    }
  }
}

/// Draws real shadows rather than the test framework's black outlines; the
/// flag must be restored before the test body ends.
Future<void> _withRealShadows(
  WidgetTester t,
  Future<void> Function() body,
) async {
  debugDisableShadows = false;
  void repaint(RenderObject object) {
    object.markNeedsPaint();
    object.visitChildren(repaint);
  }

  try {
    for (final view in t.binding.renderViews) {
      repaint(view);
    }
    await t.pump();
    await body();
  } finally {
    debugDisableShadows = true;
    for (final view in t.binding.renderViews) {
      repaint(view);
    }
    await t.pump();
  }
}
