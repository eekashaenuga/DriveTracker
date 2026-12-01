import 'package:flutter/services.dart';

import '../product_identity.dart';

/// Opens the user's email app with a feedback draft (Android `ACTION_SENDTO`
/// with a `mailto:` URI). Nothing is sent or tracked by Vehnora itself, and no
/// permission is needed.
class FeedbackLauncher {
  const FeedbackLauncher({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  static const channelName = 'drivetracker/feedback';

  final MethodChannel _channel;

  /// `false` when no email app could take the draft.
  Future<bool> openEmailDraft() async {
    try {
      final opened = await _channel.invokeMethod<bool>('email', {
        'to': ProductIdentity.feedbackEmail ?? '',
        'subject': '${ProductIdentity.name} feedback (${ProductIdentity.appVersion})',
      });
      return opened ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
