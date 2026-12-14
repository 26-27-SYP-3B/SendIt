import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:clerk_flutter/src/utils/clerk_telemetry.dart';
import 'package:clerk_flutter/src/widgets/authentication/clerk_oauth_panel.dart';
import 'package:clerk_flutter/src/widgets/authentication/clerk_sign_in_panel.dart';
import 'package:clerk_flutter/src/widgets/authentication/clerk_sign_up_panel.dart';
import 'package:clerk_flutter/src/widgets/ui/clerk_panel_header.dart';
import 'package:clerk_flutter/src/widgets/ui/clerk_vertical_card.dart';
import 'package:clerk_flutter/src/widgets/ui/closeable.dart';
import 'package:clerk_flutter/src/widgets/ui/common.dart';
import 'package:clerk_flutter/src/widgets/ui/or_divider.dart';
import 'package:flutter/material.dart';

enum _AuthState {
  signingIn,
  signingUp;

  bool get isSigningIn => this == signingIn;

  bool get isSigningUp => this == signingUp;

  _AuthState get nextState => values[(index + 1) % values.length];
}

/// The [ClerkAuthentication] renders a UI for signing users or up.
///
/// The functionality of the [ClerkAuthentication] is controlled by the instance settings you
/// specify in your Clerk Dashboard, such as sign-in and sign-ip options and social
/// connections. You can further customize you [ClerkAuthentication] by passing additional
/// properties.
///
@immutable
class ClerkAuthentication extends StatefulWidget {
  /// Constructs a new [ClerkAuthentication].
  const ClerkAuthentication({super.key, this.branding});

  /// Optional branding displayed above the sign-in or registration title.
  final Widget? branding;

  @override
  State<ClerkAuthentication> createState() => _ClerkAuthenticationState();
}

class _ClerkAuthenticationState extends State<ClerkAuthentication>
    with ClerkTelemetryStateMixin {
  _AuthState _state = _AuthState.signingIn;

  @override
  Widget build(BuildContext context) {
    final authState = ClerkAuth.of(context);
    if (authState.isNotAvailable) {
      // We have no environment, implying ClerkAuth has not been initialised
      // or initialisation has failed (no connectivity?).
      return emptyWidget;
    }

    final display = ClerkAuth.displayConfigOf(context);
    final localizations = ClerkAuth.localizationsOf(context);

    // Coerce [_state] if we're in one specific one
    if (authState.isSigningIn && authState.isSigningUp == false) {
      _state = _AuthState.signingIn;
    } else if (authState.isSigningUp) {
      _state = _AuthState.signingUp;
    }

    final form = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.branding case final branding?)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
            child: Column(
              children: [
                branding,
                if (!_state.isSigningIn) ...[
                  verticalMargin12,
                  Text(localizations.signUp,
                      style: Theme.of(context).textTheme.headlineSmall)
                ],
              ],
            ),
          )
        else
          ClerkPanelHeader(
            title: _state.isSigningIn
                ? localizations.signInTo(display.applicationName)
                : localizations.signUpTo(display.applicationName),
            subtitle: _state.isSigningIn
                ? localizations.welcomeBackPleaseSignInToContinue
                : localizations.welcomePleaseFillInTheDetailsToGetStarted,
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              if (authState.env.hasOauthStrategies) ...[
                Closeable(
                  closed: authState.isSigningUp ||
                      (authState.isSigningIn &&
                          authState.signIn!.verification?.strategy.isOauth !=
                              true),
                  child: const ClerkOAuthPanel(),
                ),
                Closeable(
                  closed: authState.isSigningUp || authState.isSigningIn,
                  child: const OrDivider(),
                ),
              ],
              Openable(
                open: _state.isSigningIn,
                keepAlive: true,
                child: const ClerkSignInPanel(),
              ),
              Openable(
                open: _state.isSigningUp,
                keepAlive: true,
                child: const ClerkSignUpPanel(),
              ),
            ],
          ),
        ),
      ],
    );
    final footer = _BottomPortion(
      state: _state,
      onChange: () => setState(() => _state = _state.nextState),
    );
    if (widget.branding != null &&
        !display.branded &&
        !display.showDevmodeWarning) {
      return Column(mainAxisSize: MainAxisSize.min, children: [form, footer]);
    }
    return ClerkVerticalCard(topPortion: form, bottomPortion: footer);
  }
}

@immutable
class _BottomPortion extends StatelessWidget {
  const _BottomPortion({required this.onChange, required this.state});

  final VoidCallback onChange;
  final _AuthState state;

  @override
  Widget build(BuildContext context) {
    final localizations = ClerkAuth.localizationsOf(context);
    final themeExtension = ClerkAuth.themeExtensionOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        verticalMargin12,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            children: [
              Text(
                state.isSigningIn
                    ? localizations.dontHaveAnAccount
                    : localizations.alreadyHaveAnAccount,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: themeExtension.colors.lightweightText),
                textAlign: TextAlign.center,
              ),
              TextButton(
                onPressed: onChange,
                child: Text(state.isSigningIn
                    ? localizations.signUp
                    : localizations.signIn),
              ),
            ],
          ),
        ),
        verticalMargin12,
      ],
    );
  }
}
