import 'rides/fake_ride_draft_storage.dart';

import 'dart:async';

import 'package:clerk_auth/clerk_auth.dart' as clerk;
import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sendit/auth/auth_gate.dart';
import 'package:sendit/home/home_shell.dart';
import 'package:sendit/map/map_page.dart';
import 'package:sendit/rides/widgets/ride_session_scope.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _DisabledTelemetry extends Fake implements clerk.Telemetry {
  @override
  bool get isEnabled => false;
}

class _Auth extends ChangeNotifier implements ClerkAuthState {
  @override
  final clerk.Telemetry telemetry = _DisabledTelemetry();

  @override
  final ClerkAuthConfig config = ClerkAuthConfig(
    publishableKey: 'pk_test_unused',
  );

  @override
  final clerk.Client client = clerk.Client.empty;

  @override
  final clerk.Environment env = clerk.Environment.empty;

  @override
  final Stream<clerk.ClerkError> errorStream = const Stream.empty();

  @override
  bool get isNotAvailable => true;

  @override
  bool get isSigningIn => false;

  @override
  bool get isSigningUp => false;

  @override
  final clerk.User user = clerk.User.fromJson({
    'id': 'driver-42',
    'create_organization_enabled': false,
  });

  final requests = <String>[];
  final errors = <Object>[];
  Future<void> Function()? onSignOut;

  @override
  Future<void> refreshClient() async => requests.add('client');

  @override
  Future<void> refreshEnvironment() async => requests.add('environment');

  @override
  Future<void> signOut() async {
    requests.add('sign-out');
    await onSignOut?.call();
  }

  @override
  Future<T?> safelyCall<T>(
    BuildContext context,
    Future<T> Function() fn, {
    ClerkErrorCallback? onError,
  }) async {
    try {
      return await fn();
    } on clerk.ClerkError catch (error) {
      onError?.call(error);
      return null;
    }
  }

  @override
  void handleError(Object error) => errors.add(error);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _show(WidgetTester tester, _Auth auth, Widget home) async {
  addTearDown(auth.dispose);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => ClerkAuth(authState: auth, child: child!),
      home: home,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _showSettings(WidgetTester tester, _Auth auth) async {
  await _show(
    tester,
    auth,
    RideSessionScope(
      draftStorage: MemoryRideDraftStorage(),
      userId: auth.user.id,
      child: Scaffold(
        body: Builder(
          builder: (context) {
            final rideSession = RideSessionScope.of(context);
            return TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SettingsView(rideSession: rideSession),
                ),
              ),
              child: const Text('Einstellungen öffnen'),
            );
          },
        ),
      ),
    ),
  );
  await tester.tap(find.text('Einstellungen öffnen'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Nicht erreichbare Anmeldung bietet erneute Verbindung an', (
    tester,
  ) async {
    final auth = _Auth();
    await _show(tester, auth, const AuthGate());

    expect(
      find.textContaining('Anmeldung ist gerade nicht erreichbar'),
      findsOneWidget,
    );
    expect(find.byType(HomeShell), findsNothing);
    await tester.tap(find.text('Erneut versuchen'));
    await tester.pumpAndSettle();
    expect(auth.requests, ['client', 'environment']);
  });

  testWidgets('Abmelden sperrt die Aktion bis zum Ergebnis', (tester) async {
    final operation = Completer<void>();
    final auth = _Auth()..onSignOut = () => operation.future;
    await _showSettings(tester, auth);

    await tester.tap(find.text('Abmelden'));
    await tester.pump();
    final pending = find.widgetWithText(FilledButton, 'Abmelden...');
    expect(tester.widget<FilledButton>(pending).onPressed, isNull);
    expect(auth.requests, ['sign-out']);

    operation.complete();
    await tester.pumpAndSettle();
    expect(find.text('Einstellungen öffnen'), findsOneWidget);
    expect(find.byType(SettingsView), findsNothing);
  });

  testWidgets(
    'Fehlgeschlagene Abmeldung bleibt auf der Seite und erlaubt Wiederholung',
    (tester) async {
      final error = clerk.ClerkError.external(Exception('Sign-out failed'));
      final auth = _Auth()..onSignOut = () async => throw error;
      await _showSettings(tester, auth);

      await tester.tap(find.text('Abmelden'));
      await tester.pumpAndSettle();
      expect(auth.errors, [error]);
      expect(find.byType(SettingsView), findsOneWidget);

      auth.onSignOut = null;
      await tester.tap(find.text('Abmelden'));
      await tester.pumpAndSettle();
      expect(auth.requests, ['sign-out', 'sign-out']);
      expect(find.byType(SettingsView), findsNothing);
    },
  );

  testWidgets(
    'Die Karte verwendet das Konto und bleibt beim Tabwechsel erhalten',
    (tester) async {
      final auth = _Auth();
      await _show(
        tester,
        auth,
        RideSessionScope(
          draftStorage: MemoryRideDraftStorage(),
          userId: auth.user.id,
          child: Scaffold(
            body: HomeShell(
              userId: auth.user.id,
              driverName: 'Testfahrer',
              sessionToken: () async =>
                  throw StateError('Chat ist deaktiviert'),
              start: (_) => const Text('Startansicht'),
              socialUrl: '',
            ),
          ),
        ),
      );

      expect(find.text('Startansicht'), findsOneWidget);
      expect(find.byType(MapPage), findsNothing);
      await tester.tap(find.text('Karte'));
      await tester.pumpAndSettle();
      final map = find.byType(MapPage);
      expect(tester.widget<MapPage>(map).userId, 'driver-42');
      expect(
        tester.widget<MapPage>(map).rideRecording,
        same(RideSessionScope.of(tester.element(map)).controller),
      );
      final mapState = tester.state(map);

      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();
      expect(find.text('Startansicht'), findsOneWidget);
      await tester.tap(find.text('Karte'));
      await tester.pumpAndSettle();
      expect(tester.state(map), same(mapState));
    },
  );
}
