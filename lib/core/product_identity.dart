class ProductIdentity {
  const ProductIdentity._();

  static const name = 'Vehnora';
  static const tagline = 'Your vehicle, organised.';
  static const displayDescription = '$name — Vehicle Manager';
  static const notificationChannelName = '$name reminders';
  static const csvExportTitle = '$name CSV export';

  /// Must match `version:` in pubspec.yaml (checked by a release test).
  static const appVersion = '1.3.0+4';
}
