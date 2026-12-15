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
import '../rides/services/ride_storage.dart';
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

              return SendItPage(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 12,
                    ),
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
            size: Size(
              84 + 14 * dashboardScale(context),
              50 + 8 * dashboardScale(context),
            ),
            painter: _RoadMark(
              theme.colorScheme.primary,
              theme.colorScheme.onPrimary,
            ),
          ),
        ),
        const SizedBox(height: SendItSpace.s),
        Text(
          'SendIt',
          style: theme.textTheme.displaySmall?.copyWith(
            fontSize: 48 + 8 * dashboardScale(context),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Gemeinsam fahren. Gemeinsam ankommen.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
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

    final scale = dashboardScale(context);
    final gap = 12 + 6 * scale;
    final actionHeight = 56 + 10 * scale;
    final buttonText = theme.textTheme.labelLarge!.copyWith(
      fontSize: 17 + 3 * scale,
    );

    Future<void> openSettings() => Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            SendItPage(child: SettingsView(rideSession: rideSession)),
      ),
    );

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(
        horizontal: 16 + 6 * scale,
        vertical: 12 + 4 * scale,
      ),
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
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontSize: 30 + 4 * scale,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: SendItSpace.s),
                  IconButton(
                    iconSize: 24 + 6 * scale,
                    tooltip: 'Benachrichtigungen',
                    onPressed: () => _planned(context),
                    icon: const Icon(Icons.notifications_none_rounded),
                  ),
                ],
              ),
              SizedBox(height: gap),
              _RideStats(userId: user.id),
              SizedBox(height: gap),
              ProfileCard(
                profile: profile,
                onSave: (profile) => saveDriverProfile(auth, profile),
                friends: social == null
                    ? null
                    : FriendsInProfile(social: social!),
              ),
              SizedBox(height: gap),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: Size(56, actionHeight),
                  textStyle: buttonText,
                  iconSize: 20 + 6 * scale,
                ),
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

void _planned(BuildContext context) {
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('Diese Funktion ist noch in Arbeit.')),
  );
}

class _RideStats extends StatelessWidget {
  const _RideStats({required this.userId});
  final String userId;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scale = dashboardScale(context);
    const demo = bool.fromEnvironment('SENDIT_PREVIEW');
    return FutureBuilder(
      future: RideStorage(userId: userId).load(),
      builder: (context, snapshot) {
        final rides = snapshot.data;
        final distance = rides?.fold<double>(
          0,
          (total, ride) => total + ride.distanceMeters,
        );
        final values = [
          (
            demo
                ? '1.240'
                : distance == null
                ? '–'
                : (distance / 1000).round().toString(),
            'km',
          ),
          (demo ? '12' : rides?.length.toString() ?? '–', 'Fahrten'),
          (demo ? '4' : '–', 'Level'),
        ];
        return LayoutBuilder(
          builder: (context, bounds) {
            final compact =
                MediaQuery.textScalerOf(context).scale(16) >
                bounds.maxWidth / 13;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (value, label) in values)
                  Container(
                    width: compact
                        ? bounds.maxWidth
                        : (bounds.maxWidth - 16) / 3,
                    padding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10 + 7 * scale,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          value,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontSize: 28 + 6 * scale,
                          ),
                        ),
                        Text(
                          label,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontSize: 12 + 4 * scale,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        );
      },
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
    final scale = dashboardScale(context);
    final mode = AppearanceScope.maybeOf(context);
    final email = ClerkAuth.of(context, listen: false).user?.email;
    return Scaffold(
      appBar: AppBar(title: const Text('Einstellungen')),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: SendItSpace.maxWidth),
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.all(16 + 6 * scale),
                  sliver: SliverFillRemaining(
                    hasScrollBody: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (icon, title, detail) in [
                          (
                            Icons.person_outline_rounded,
                            'Konto',
                            email ?? 'Name, E-Mail, Passwort',
                          ),
                          (
                            Icons.shield_outlined,
                            'Privatsphäre',
                            'Wer sieht deine Fahrten',
                          ),
                          (
                            Icons.notifications_none_rounded,
                            'Benachrichtigungen',
                            'Ausfahrten, Freunde',
                          ),
                        ]) ...[
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(icon, size: 26 + 5 * scale),
                            title: Text(title),
                            subtitle: Text(detail),
                            trailing: Icon(
                              Icons.chevron_right_rounded,
                              size: 26 + 4 * scale,
                            ),
                            onTap: () => title == 'Konto'
                                ? _openAccount(context, widget.rideSession)
                                : _planned(context),
                          ),
                          const Divider(height: 1),
                        ],
                        if (mode != null) ...[
                          SizedBox(height: 26 + 10 * scale),
                          Text(
                            'Darstellung',
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                          const SizedBox(height: 8),
                          ValueListenableBuilder(
                            valueListenable: mode,
                            builder: (context, selected, _) {
                              return SegmentedButton<ThemeMode>(
                                direction:
                                    MediaQuery.textScalerOf(context).scale(16) >
                                            20 ||
                                        MediaQuery.sizeOf(context).width < 360
                                    ? Axis.vertical
                                    : Axis.horizontal,
                                style: SegmentedButton.styleFrom(
                                  minimumSize: Size(48, 60 + 8 * scale),
                                  textStyle: Theme.of(context)
                                      .textTheme
                                      .labelLarge
                                      ?.copyWith(
                                        fontSize: 15 + 2 * scale,
                                        fontWeight: FontWeight.w600,
                                      ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                segments: const [
                                  ButtonSegment(
                                    value: ThemeMode.light,
                                    label: Text('Hell'),
                                  ),
                                  ButtonSegment(
                                    value: ThemeMode.dark,
                                    label: Text('Dunkel'),
                                  ),
                                  ButtonSegment(
                                    value: ThemeMode.system,
                                    label: Text('System'),
                                  ),
                                ],
                                selected: {selected},
                                onSelectionChanged: (selection) =>
                                    mode.value = selection.single,
                              );
                            },
                          ),
                        ],
                        const Spacer(),
                        const SizedBox(height: 24),
                        FilledButton.icon(
                          onPressed: _isSigningOut ? null : _signOut,
                          icon: const Icon(Icons.logout_rounded),
                          label: Text(
                            _isSigningOut ? 'Abmelden...' : 'Abmelden',
                          ),
                          style: destructiveButtonStyle(context),
                        ),
                      ],
                    ),
                  ),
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
