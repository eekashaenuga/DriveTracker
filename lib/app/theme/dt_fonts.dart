import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Bundled typefaces. Nothing is fetched at runtime (no INTERNET permission).
class DTFonts {
  const DTFonts._();

  static const family = 'PlusJakartaSans';
  static const licenseAsset = 'assets/fonts/PlusJakartaSans-OFL.txt';
  static const notoLicenseAsset = 'assets/fonts/LICENSE.txt';

  static bool _registered = false;

  /// Adds the bundled fonts' OFL texts to the app's licence page.
  static void registerLicenses() {
    if (_registered) return;
    _registered = true;
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks(
        const ['Plus Jakarta Sans'],
        await rootBundle.loadString(licenseAsset),
      );
      yield LicenseEntryWithLineBreaks(
        const ['Noto Sans'],
        await rootBundle.loadString(notoLicenseAsset),
      );
    });
  }
}
