import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';

import '../home/home_shell.dart';
import '../profile/driver_profile.dart';
import '../profile/profile_card.dart';
import '../social/friends.dart';
import '../social/social_api.dart';
import '../social/social_controller.dart';
import '../social/social_widgets.dart';
import 'oauth_completion.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('SendIt')),
      body: SafeArea(
        child: ClerkErrorListener(
          child: ClerkAuthBuilder(
            builder: (context, auth) {
              if (auth.isNotAvailable) {
                return AuthUnavailable(
                  message:
                      'Die Anmeldung ist gerade nicht erreichbar. '
                      'Bitte prüfe deine Internetverbindung.',
                  onRetry: () => auth.safelyCall(context, () async {
                    await auth.refreshClient();
                    await auth.refreshEnvironment();
                  }),
                );
              }

              if (auth.user case final user? when auth.isSignedIn) {
                final profile = DriverProfile.fromUser(user);
                final id = user.id;
                final displayName = [
                  profile.name.trim(),
                  user.name.trim(),
                  user.username?.trim() ?? '',
                  'Fahrer ${id.length > 6 ? id.substring(id.length - 6) : id}',
                ].firstWhere((name) => name.isNotEmpty);

                return HomeShell(
                  key: ValueKey(id),
                  start: _SignedInView(
                    profile: profile,
                    driverName: String.fromCharCodes(
                      displayName.runes.take(120),
                    ),
                    accountLabel: user.email ?? user.name,
                    onSave: (profile) => saveDriverProfile(auth, profile),
                    sessionToken: () async {
                      if (auth.user?.id != id) {
                        throw const SocialException('unauthenticated');
                      }
                      final token = await auth.sessionToken();
                      if (auth.user?.id != id) {
                        throw const SocialException('unauthenticated');
                      }
                      return token.jwt;
                    },
                  ),
                );
              }

              return SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: OAuthCompletion(
                    auth: auth,
                    child: const ClerkAuthentication(),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SignedInView extends StatefulWidget {
  const _SignedInView({
    required this.profile,
    required this.driverName,
    required this.accountLabel,
    required this.onSave,
    required this.sessionToken,
  });

  final DriverProfile profile;
  final String driverName;
  final String accountLabel;
  final Future<bool> Function(DriverProfile) onSave;
  final Future<String> Function() sessionToken;

  @override
  State<_SignedInView> createState() => _SignedInViewState();
}

class _SignedInViewState extends State<_SignedInView> {
  SocialController? _social;

  @override
  void initState() {
    super.initState();
    const configuredUrl = String.fromEnvironment('SENDIT_API_URL');
    final url = Uri.tryParse(configuredUrl.trim());
    if (url != null &&
        url.scheme == 'https' &&
        url.host.isNotEmpty &&
        url.userInfo.isEmpty &&
        !url.hasQuery &&
        !url.hasFragment) {
      _social = SocialController(
        SocialApi(url, () => widget.sessionToken()),
        widget.driverName,
      );
    }
  }

  @override
  void didUpdateWidget(_SignedInView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _social?.updateName(widget.driverName);
  }

  @override
  void dispose() {
    _social?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ClerkUserButton(),
            const SizedBox(height: 24),
            Text(
              'Willkommen bei SendIt!',
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(widget.accountLabel, textAlign: TextAlign.center),
            const SizedBox(height: 24),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ProfileCard(
                profile: widget.profile,
                onSave: widget.onSave,
                friends: switch (_social) {
                  final social? => FriendsInProfile(social: social),
                  null => const SocialStatus(
                    'Die Freundesliste ist noch nicht eingerichtet.',
                  ),
                },
              ),
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (context) => const SettingsView()),
                );
              },
              icon: const Icon(Icons.settings),
              label: const Text('Einstellungen'),
            ),
          ],
        ),
      ),
    );
  }
}

class SettingsView extends StatefulWidget {
  const SettingsView({super.key});

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  bool _isSigningOut = false;

  Future<void> _signOut() async {
    setState(() {
      _isSigningOut = true;
    });

    final auth = ClerkAuth.of(context);
    bool failed = false;

    await auth.safelyCall(
      context,
      auth.signOut,
      onError: (error) {
        auth.handleError(error);
        failed = true;
      },
    );

    if (!mounted) return;

    if (failed) {
      setState(() {
        _isSigningOut = false;
      });
      return;
    }

    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Einstellungen')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const ListTile(
              leading: Icon(Icons.person),
              title: Text('Konto'),
              subtitle: Text('Kontoeinstellungen'),
            ),
            const Divider(),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _isSigningOut ? null : _signOut,
                icon: const Icon(Icons.logout),
                label: Text(_isSigningOut ? 'Abmelden...' : 'Abmelden'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AuthUnavailable extends StatelessWidget {
  const AuthUnavailable({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              FilledButton(
                onPressed: onRetry,
                child: const Text('Erneut versuchen'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
