class ProductIdentity {
  const ProductIdentity._();

  static const name = 'Vehnora';
  static const tagline = 'Your vehicle, organised.';
  static const displayDescription = '$name — Vehicle Manager';
  static const notificationChannelName = '$name reminders';
  static const csvExportTitle = '$name CSV export';

  /// Must match `version:` in pubspec.yaml (checked by a release test).
  static const appVersion = '1.3.0+4';

  /// Short version for the Vehicles & data footer ("Vehnora 1.3").
  static String get shortVersion {
    final parts = appVersion.split('+').first.split('.');
    return parts.take(2).join('.');
  }

  /// Recipient for "Send feedback". `null` opens a draft with no recipient,
  /// so the user chooses where it goes. Set before the Play Store release.
  static const String? feedbackEmail = null;
}
