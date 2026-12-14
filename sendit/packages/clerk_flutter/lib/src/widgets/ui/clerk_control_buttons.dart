import 'package:clerk_flutter/src/widgets/control/clerk_auth.dart';
import 'package:flutter/material.dart';

/// Navigation and primary action for an authentication step.
class ClerkControlButtons extends StatelessWidget {
  const ClerkControlButtons({
    super.key,
    required this.onContinue,
    required this.onBack,
    this.continueLabel,
  });

  final VoidCallback? onContinue;
  final VoidCallback? onBack;
  final String? continueLabel;

  @override
  Widget build(BuildContext context) {
    final l10ns = ClerkAuth.localizationsOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onContinue != null)
          FilledButton(
            onPressed: onContinue,
            child:
                Text(continueLabel ?? l10ns.cont, textAlign: TextAlign.center),
          ),
        if (onBack != null)
          OutlinedButton(
            onPressed: onBack,
            child: Text(l10ns.back, textAlign: TextAlign.center),
          ),
      ],
    );
  }
}
