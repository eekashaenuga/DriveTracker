import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

/// Loads the bundled Plus Jakarta Sans and Material Icons so goldens show real
/// text and icons instead of the test font's boxes.
Future<void> loadGoldenFonts() async {
  final jakarta = FontLoader('PlusJakartaSans');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    jakarta.addFont(
      rootBundle.load('assets/fonts/PlusJakartaSans-$weight.ttf'),
    );
  }
  await jakarta.load();

  final icons = _materialIconsFont();
  if (icons != null) {
    final loader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
    await loader.load();
  }
}

/// Finds the SDK's Material Icons font. `FLUTTER_ROOT` is used when set;
/// otherwise walk up from the test runner binary (its depth under the SDK
/// differs between Windows, macOS and Linux) until `bin/cache` appears.
File? _materialIconsFont() {
  File fontUnder(String root) => File(
    p.join(
      root,
      'bin',
      'cache',
      'artifacts',
      'material_fonts',
      'MaterialIcons-Regular.otf',
    ),
  );

  final envRoot = Platform.environment['FLUTTER_ROOT'];
  if (envRoot != null && fontUnder(envRoot).existsSync()) {
    return fontUnder(envRoot);
  }
  var dir = p.dirname(Platform.resolvedExecutable);
  while (true) {
    final candidate = fontUnder(dir);
    if (candidate.existsSync()) return candidate;
    final parent = p.dirname(dir);
    if (parent == dir) return null;
    dir = parent;
  }
}
