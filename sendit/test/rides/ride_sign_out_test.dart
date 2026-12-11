import 'fake_ride_draft_storage.dart';

import 'package:clerk_auth/clerk_auth.dart' as clerk;
import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sendit/auth/auth_gate.dart';
import 'package:sendit/rides/controllers/ride_recording_controller.dart';
import 'package:sendit/rides/models/ride.dart';
import 'package:sendit/rides/services/ride_storage.dart';
import 'package:sendit/rides/widgets/ride_session_guard.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ride_recording_controller_test.dart' show FakeRideLocationSource;

clerk.Session _session(String id) => clerk.Session.fromJson({
  'id': id,
  'status': 'active',
  'public_user_data': <String, dynamic>{},
  'user': {'id': id, 'first_name': id, 'create_organization_enabled': false},
});

class _Telemetry implements clerk.Telemetry {
  @override
  bool get isEnabled => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth extends ChangeNotifier implements ClerkAuthState {
  _Auth({required bool multiple})
    : client = clerk.Client(
        sessions: [_session('rider'), if (multiple) _session('other')],
        lastActiveSessionId: 'rider',
      );

  @override
  final clerk.Client client;
  @override
  final config = ClerkAuthConfig(publishableKey: 'pk_test_example');
  @override
  clerk.Environment get env => const clerk.Environment();
  @override
  clerk.User? get user => client.user;
  @override
  final clerk.Telemetry telemetry = _Telemetry();
  @override
  ClerkSdkLocalizations localizationsOf(BuildContext context) =>
      config.fallbackLocalization;

  int signOuts = 0;
  int singleSignOuts = 0;
  int switches = 0;

  @override
  Future<void> signOut() async => signOuts++;
  @override
  Future<void> signOutOf(clerk.Session session) async => singleSignOuts++;
  @override
  Future<void> activate(clerk.Session session) async => switches++;
  @override
  Future<T?> safelyCall<T>(
    BuildContext context,
    Future<T> Function() fn, {
    ClerkErrorCallback? onError,
  }) => fn();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final entry in ['settings', 'clerk', 'single', 'all', 'switch']) {
    testWidgets('$entry schützt die Fahrt vor dem Clerk-Sitzungswechsel', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final source = FakeRideLocationSource();
      final storage = RideStorage(userId: 'rider');
      final controller = RideRecordingController(
        draftStorage: MemoryRideDraftStorage(),
        locationSource: source,
        storage: storage,
      );
      final guard = RideSessionGuard(controller);
      final auth = _Auth(multiple: ['single', 'all', 'switch'].contains(entry));
      addTearDown(() async {
        controller.dispose();
        await source.close();
        auth.dispose();
      });
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) =>
              ClerkAuth(authState: auth, child: child!),
          home: entry == 'settings'
              ? SettingsView(rideSession: guard)
              : Scaffold(
                  body: SingleChildScrollView(
                    child: ClerkUserButton(onSessionChange: guard.run),
                  ),
                ),
        ),
      );
      await controller.start();
      source.add(
        RideTrackPoint(
          latitude: 48.3,
          longitude: 14.28,
          timestamp: DateTime.now(),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> openSignOut() async {
        final label = switch (entry) {
          'settings' => 'Abmelden',
          'all' => auth.config.fallbackLocalization.signOutOfAllAccounts,
          'switch' => 'other',
          _ => auth.config.fallbackLocalization.signOut,
        };
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        if (entry != 'settings' && entry != 'switch') {
          await tester.tap(
            find.text(auth.config.fallbackLocalization.ok.toUpperCase()),
          );
          await tester.pumpAndSettle();
        }
      }

      await openSignOut();
      expect(find.text('Fahrt noch nicht gespeichert'), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      expect(auth.signOuts + auth.singleSignOuts + auth.switches, 0);
      expect(controller.points, hasLength(1));
      expect(controller.state, RideRecordingState.recording);

      await openSignOut();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect((await storage.load()).single.points, hasLength(1));
      expect(
        auth.signOuts,
        ['settings', 'clerk', 'all'].contains(entry) ? 1 : 0,
      );
      expect(auth.singleSignOuts, entry == 'single' ? 1 : 0);
      expect(auth.switches, entry == 'switch' ? 1 : 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
