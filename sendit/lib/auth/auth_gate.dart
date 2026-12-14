import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';

import '../home/home_shell.dart';
import '../profile/driver_profile.dart';
import '../profile/profile_card.dart';
import '../rides/widgets/ride_session_guard.dart';
import '../rides/widgets/ride_session_scope.dart';
import '../social/friends.dart';
import '../social/social_api.dart';
import '../social/social_controller.dart';
import '../social/social_widgets.dart';
import '../theme/appearance_scope.dart';
import '../theme/sendit_theme.dart';
import 'oauth_completion.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
                final name = [
                  profile.name.trim(),
                  user.name.trim(),
                  user.username?.trim() ?? '',
                  'Fahrer ${user.id.substring(user.id.length - 6)}',
                ].firstWhere((value) => value.isNotEmpty);
                return RideSessionScope(
                  key: ValueKey(user.id),
                  userId: user.id,
                  child: HomeShell(
                    userId: user.id,
                    driverName: String.fromCharCodes(name.runes.take(120)),
                    sessionToken: () async {
                      if (auth.user?.id != user.id) {
                        throw const SocialException('unauthenticated');
                      }
                      final token = await auth.sessionToken();
                      if (auth.user?.id != user.id) {
                        throw const SocialException('unauthenticated');
                      }
                      return token.jwt;
                    },
                    start: (social) => _SignedInView(social: social),
                  ),
                );
              }

              return SingleChildScrollView(
                padding: const EdgeInsets.all(SendItSpace.l),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: SendItSpace.maxWidth,
                    ),
                    child: OAuthCompletion(
                      auth: auth,
                      child: const ClerkAuthentication(
                        branding: _SendItBrand(),
                      ),
                    ),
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

class _SendItBrand extends StatelessWidget {
  const _SendItBrand();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        ExcludeSemantics(
          child: CustomPaint(
            size: const Size(54, 32),
            painter: _RoadMark(
              theme.colorScheme.primary,
              theme.colorScheme.onPrimary,
            ),
          ),
        ),
        const SizedBox(height: SendItSpace.s),
        Text('SendIt', style: theme.textTheme.displaySmall),
      ],
    );
  }
}

class _RoadMark extends CustomPainter {
  const _RoadMark(this.road, this.line);

  final Color road;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * .08, size.height * .87)
      ..cubicTo(
        size.width * .36,
        size.height * .87,
        size.width * .4,
        size.height * .13,
        size.width * .92,
        size.height * .13,
      );
    final paint = Paint()
      ..color = road
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, paint);
    paint
      ..color = line
      ..strokeWidth = 1.2;
    final metric = path.computeMetrics().first;
    for (double offset = 0; offset < metric.length; offset += 7) {
      canvas.drawPath(metric.extractPath(offset, offset + 3), paint);
    }
  }

  @override
  bool shouldRepaint(_RoadMark oldDelegate) =>
      road != oldDelegate.road || line != oldDelegate.line;
}

class _SignedInView extends StatelessWidget {
  const _SignedInView({required this.social});

  final SocialController? social;

  @override
  Widget build(BuildContext context) {
    final auth = ClerkAuth.of(context);
    final user = auth.user!;
    final rideSession = RideSessionScope.of(context);
    final profile = DriverProfile.fromUser(user);
    final name = profile.name.trim().split(RegExp(r'\s+')).first;
    final theme = Theme.of(context);

    Future<void> openSettings() => Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => SettingsView(rideSession: rideSession)),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(SendItSpace.l),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: SendItSpace.maxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        name.isEmpty ? 'Servus!' : 'Servus, $name',
                        style: theme.textTheme.displaySmall,
                      ),
                    ),
                  ),
                  const SizedBox(width: SendItSpace.s),
                  IconButton(
                    tooltip: 'Konto verwalten',
                    onPressed: () => _openAccount(context, rideSession),
                    icon: const Icon(Icons.account_circle_outlined),
                  ),
                ],
              ),
              const SizedBox(height: SendItSpace.xl),
              FilledButton.icon(
                onPressed: () => HomeShell.openMap(context),
                icon: const Icon(Icons.alt_route_rounded),
                label: const Text('Route planen'),
              ),
              const SizedBox(height: SendItSpace.l),
              ProfileCard(
                profile: profile,
                onSave: (profile) => saveDriverProfile(auth, profile),
                friends: social == null
                    ? const SocialStatus(
                        'Die Freundesliste ist noch nicht eingerichtet.',
                      )
                    : FriendsInProfile(social: social!),
              ),
              const SizedBox(height: SendItSpace.m),
              OutlinedButton.icon(
                onPressed: openSettings,
                icon: const Icon(Icons.settings_outlined),
                label: const Text('Einstellungen'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void _openAccount(BuildContext context, RideSessionGuard rideSession) {
  showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(SendItSpace.l),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: SendItSpace.maxWidth),
            child: ClerkUserButton(onSessionChange: rideSession.run),
          ),
        ),
      ),
    ),
  );
}

class SettingsView extends StatefulWidget {
  const SettingsView({super.key, required this.rideSession});

  final RideSessionGuard rideSession;

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  bool _isSigningOut = false;

  Future<void> _signOut() async {
    if (_isSigningOut) return;
    setState(() {
      _isSigningOut = true;
    });

    try {
      await widget.rideSession.run(context, _performSignOut);
    } finally {
      if (mounted) setState(() => _isSigningOut = false);
    }
  }

  Future<void> _performSignOut() async {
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
    final mode = AppearanceScope.maybeOf(context);
    final email = ClerkAuth.of(context, listen: false).user?.email;
    return Scaffold(
      appBar: AppBar(title: const Text('Einstellungen')),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: SendItSpace.maxWidth),
            child: ListView(
              padding: const EdgeInsets.all(SendItSpace.l),
              children: [
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.person_outline_rounded),
                    title: Text(
                      'Konto',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    subtitle: email == null ? null : Text(email),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _openAccount(context, widget.rideSession),
                  ),
                ),
                if (mode != null) ...[
                  const SizedBox(height: SendItSpace.xl),
                  Text(
                    'Darstellung',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: SendItSpace.s),
                  ValueListenableBuilder(
                    valueListenable: mode,
                    builder: (context, selected, _) => Card(
                      child: RadioGroup<ThemeMode>(
                        groupValue: selected,
                        onChanged: (value) {
                          if (value != null) mode.value = value;
                        },
                        child: const Column(
                          children: [
                            RadioListTile(
                              value: ThemeMode.light,
                              title: Text('Hell'),
                            ),
                            Divider(height: 1),
                            RadioListTile(
                              value: ThemeMode.dark,
                              title: Text('Dunkel'),
                            ),
                            Divider(height: 1),
                            RadioListTile(
                              value: ThemeMode.system,
                              title: Text('System'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: SendItSpace.xl),
                FilledButton.icon(
                  onPressed: _isSigningOut ? null : _signOut,
                  icon: const Icon(Icons.logout_rounded),
                  label: Text(_isSigningOut ? 'Abmelden...' : 'Abmelden'),
                  style: destructiveButtonStyle(context),
                ),
              ],
            ),
          ),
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
