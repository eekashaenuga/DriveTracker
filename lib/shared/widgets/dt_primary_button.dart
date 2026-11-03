import 'package:flutter/material.dart';

class DTPrimaryButton extends StatelessWidget {
  const DTPrimaryButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    super.key,
  });

  final String label;
  final IconData? icon;
  final bool isLoading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final child = isLoading
        ? const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          )
        : Text(label, textAlign: TextAlign.center);

    if (icon == null || isLoading) {
      final button = FilledButton(
        onPressed: isLoading ? null : onPressed,
        child: child,
      );
      return isLoading
          ? Semantics(
              button: true,
              label: label,
              value: 'In progress',
              enabled: false,
              liveRegion: true,
              excludeSemantics: true,
              child: button,
            )
          : button;
    }

    return FilledButton.icon(
      onPressed: onPressed,
      icon: Icon(icon),
      label: child,
    );
  }
}
