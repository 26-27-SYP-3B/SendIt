import 'dart:io';

import 'package:clerk_auth/clerk_auth.dart' as clerk;
import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sendit/profile/driver_profile.dart';

clerk.User _user([Map<String, dynamic>? metadata]) => clerk.User.fromJson({
  'id': 'driver-test',
  'first_name': 'Anna',
  'last_name': 'Berg',
  'create_organization_enabled': false,
  'unsafe_metadata': metadata,
});

class _Auth extends Fake implements ClerkAuthState {
  _Auth({this.user, this.afterUpdate, this.updateError});

  @override
  clerk.User? user;

  final clerk.User? Function(Map<String, dynamic>? metadata)? afterUpdate;
  final Exception? updateError;
  final updates = <Map<String, dynamic>?>[];

  @override
  Future<void> updateUser({
    String? username,
    String? firstName,
    String? lastName,
    String? primaryEmailAddressId,
    String? primaryPhoneNumberId,
    String? primaryWeb3WalletId,
    Map<String, dynamic>? metadata,
    File? avatar,
  }) async {
    updates.add(metadata);
    if (updateError case final error?) throw error;
    if (afterUpdate case final update?) user = update(metadata);
  }
}

void main() {
  const profile = DriverProfile(
    name: 'Anna B.',
    location: 'Linz',
    bio: 'Radfahrerin',
  );

  test('Verwendet den Kontonamen solange kein Profil gespeichert ist', () {
    expect(
      DriverProfile.fromUser(_user()),
      const DriverProfile(name: 'Anna Berg'),
    );
  });

  test('Fehlerhafte Profilfelder fallen auf Standardwerte zurück', () {
    final user = _user({
      DriverProfile.metadataKey: {
        'name': 123,
        'location': 'Linz',
        'bio': false,
      },
    });
    expect(
      DriverProfile.fromUser(user),
      const DriverProfile(name: 'Anna Berg', location: 'Linz'),
    );
    expect(
      DriverProfile.fromUser(_user({DriverProfile.metadataKey: []})).name,
      'Anna Berg',
    );
  });

  test('Ein bewusst leerer Profilname bleibt leer', () {
    final user = _user({
      DriverProfile.metadataKey: {'name': ''},
    });
    expect(DriverProfile.fromUser(user).name, isEmpty);
  });

  test('Ohne Sitzung wird kein Schreibvorgang ausgelöst', () async {
    final auth = _Auth();
    expect(await saveDriverProfile(auth, profile), isFalse);
    expect(auth.updates, isEmpty);
  });

  test('Bereits gespeichertes Profil wird nicht erneut geschrieben', () async {
    final auth = _Auth(user: _user(profile.mergeInto(null)));
    expect(await saveDriverProfile(auth, profile), isTrue);
    expect(auth.updates, isEmpty);
  });

  test('Speichern bestätigt Profil und erhält fremde Metadaten', () async {
    final original = {
      'preferences': {'unit': 'km'},
    };
    final auth = _Auth(user: _user(original), afterUpdate: _user);
    expect(await saveDriverProfile(auth, profile), isTrue);
    expect(auth.updates.single, profile.mergeInto(original));
    expect(DriverProfile.fromUser(auth.user!), profile);
    expect(original, {
      'preferences': {'unit': 'km'},
    });
  });

  test(
    'Unveränderte Clerk-Antwort wird als Speicherfehler behandelt',
    () async {
      final auth = _Auth(user: _user());
      expect(await saveDriverProfile(auth, profile), isFalse);
      expect(auth.updates, hasLength(1));
    },
  );

  test('Abgelaufene Sitzung beim Speichern wird als Fehler gemeldet', () async {
    final auth = _Auth(user: _user(), afterUpdate: (_) => null);
    expect(await saveDriverProfile(auth, profile), isFalse);
    expect(auth.user, isNull);
  });

  test('Clerk-Fehler lässt das angezeigte Profil unverändert', () async {
    final user = _user();
    final auth = _Auth(user: user, updateError: Exception('Connection lost'));
    expect(await saveDriverProfile(auth, profile), isFalse);
    expect(auth.user, same(user));
  });
}
