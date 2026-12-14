import 'package:clerk_auth/clerk_auth.dart' as clerk;
import 'package:clerk_flutter/src/widgets/control/clerk_auth.dart';
import 'package:clerk_flutter/src/widgets/ui/clerk_cached_image.dart';
import 'package:clerk_flutter/src/widgets/ui/common.dart';
import 'package:flutter/material.dart';

extension on clerk.SocialConnection {
  bool get invertLogoForDarkMode => const [
        clerk.Strategy.oauthApple,
        clerk.Strategy.oauthGithub,
        clerk.Strategy.oauthX,
        clerk.Strategy.oauthTiktok,
        clerk.Strategy.oauthNotion,
        clerk.Strategy.oauthVercel,
      ].contains(strategy);
}

/// An accessible button for a configured sign-in provider.
class SocialConnectionButton extends StatelessWidget {
  const SocialConnectionButton({
    super.key,
    required this.connection,
    required this.onPressed,
  });

  final clerk.SocialConnection connection;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = ClerkAuth.themeExtensionOf(context);
    return Tooltip(
      message: connection.name,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.square(48),
          padding: const EdgeInsets.all(8),
        ),
        child: ExcludeSemantics(
          child: connection.logoUrl.isNotEmpty
              ? ClerkCachedImage(
                  connection.logoUrl,
                  invertColors: connection.invertLogoForDarkMode &&
                      theme.brightness == Brightness.dark,
                  width: 20,
                )
              : Text(connection.name.initials, textAlign: TextAlign.center),
        ),
      ),
    );
  }
}
