import 'package:clerk_auth/clerk_auth.dart' as clerk;
import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../profile/driver_profile.dart';

/// Wer darf etwas sehen?
enum Audience {
  public('Öffentlich'),
  friends('Nur Freunde'),
  private('Privat');

  const Audience(this.label);

  final String label;

  static Audience? fromName(Object? name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return null;
  }
}

/// Wer schaut zu?
enum Viewer { stranger, friend, self }

/// Privatsphäre-Einstellungen eines Fahrers (US #9).
///
/// Wie das [DriverProfile] in den `unsafeMetadata` des Clerk-Benutzers unter
/// [metadataKey] gespeichert. Damit gelten sie pro Konto und bleiben über
/// App-Neustarts erhalten.
///
/// Alle Funktionen, die Daten eines Fahrers anderen zeigen, müssen sie über
/// [visibleProfile], [visibleTours] und [visibleLocation] filtern.
@immutable
class PrivacySettings {
  const PrivacySettings({
    this.profile = Audience.public,
    this.tours = Audience.friends,
    this._location = Audience.private,
    this.locationConsent = false,
  });

  factory PrivacySettings.fromUser(clerk.User user) =>
      PrivacySettings.fromMetadata(user.unsafeMetadata);

  /// Liest die Einstellungen aus [metadata]. Fehlende oder ungültige Werte
  /// fallen auf die Standardwerte zurück; ohne Zustimmung ist der Standort
  /// immer privat.
  factory PrivacySettings.fromMetadata(Map<String, dynamic>? metadata) {
    final data = metadata?[metadataKey];
    final stored = data is Map ? data : const {};
    const defaults = PrivacySettings();
    final consent = stored[_consentKey] == true;
    return PrivacySettings(
      profile: Audience.fromName(stored[_profileKey]) ?? defaults.profile,
      tours: Audience.fromName(stored[_toursKey]) ?? defaults.tours,
      location: consent
          ? Audience.fromName(stored[_locationKey]) ?? Audience.private
          : Audience.private,
      locationConsent: consent,
    );
  }

  static const metadataKey = 'privacy';
  static const _profileKey = 'profile';
  static const _toursKey = 'tours';
  static const _locationKey = 'location';
  static const _consentKey = 'locationConsent';

  /// Wer das Profil (Name, Wohnort, Kurzbeschreibung) sieht.
  final Audience profile;

  /// Wer die Touren sieht.
  final Audience tours;

  /// Hat der Fahrer dem Teilen des Standorts ausdrücklich zugestimmt?
  final bool locationConsent;

  final Audience _location;

  /// Wer den Standort sieht. Ohne Zustimmung immer [Audience.private].
  Audience get location => locationConsent ? _location : Audience.private;

  PrivacySettings copyWith({
    Audience? profile,
    Audience? tours,
    Audience? location,
  }) => PrivacySettings(
    profile: profile ?? this.profile,
    tours: tours ?? this.tours,
    location: location ?? _location,
    locationConsent: locationConsent,
  );

  /// Zustimmung erteilt. Der Standort bleibt zunächst nur für Freunde
  /// sichtbar, bis der Fahrer etwas anderes wählt.
  PrivacySettings withLocationConsent() => PrivacySettings(
    profile: profile,
    tours: tours,
    location: _location == Audience.private ? Audience.friends : _location,
    locationConsent: true,
  );

  /// Zustimmung widerrufen: der Standort wird sofort nicht mehr geteilt.
  PrivacySettings withoutLocationConsent() =>
      PrivacySettings(profile: profile, tours: tours);

  bool canSeeProfile(Viewer viewer) => _allows(profile, viewer);
  bool canSeeTours(Viewer viewer) => _allows(tours, viewer);
  bool canSeeLocation(Viewer viewer) => _allows(location, viewer);

  /// Das Profil, so wie [viewer] es sehen darf, oder `null`.
  DriverProfile? visibleProfile(DriverProfile value, Viewer viewer) =>
      canSeeProfile(viewer) ? value : null;

  /// Die Touren, die [viewer] sehen darf.
  List<T> visibleTours<T>(List<T> value, Viewer viewer) =>
      canSeeTours(viewer) ? List.unmodifiable(value) : List<T>.empty();

  /// Der Standort, so wie [viewer] ihn sehen darf, oder `null`.
  LatLng? visibleLocation(LatLng? value, Viewer viewer) =>
      canSeeLocation(viewer) ? value : null;

  static bool _allows(Audience audience, Viewer viewer) {
    if (viewer == Viewer.self) return true;
    return switch (audience) {
      Audience.public => true,
      Audience.friends => viewer == Viewer.friend,
      Audience.private => false,
    };
  }

  /// Gibt [existing] mit diesen Einstellungen zurück. Clerk ersetzt die
  /// `unsafeMetadata` als Ganzes, andere Einträge müssen also mitgeschickt
  /// werden.
  Map<String, dynamic> mergeInto(Map<String, dynamic>? existing) => {
    ...?existing,
    metadataKey: {
      _profileKey: profile.name,
      _toursKey: tours.name,
      _locationKey: location.name,
      _consentKey: locationConsent,
    },
  };

  @override
  bool operator ==(Object other) =>
      other is PrivacySettings &&
      other.profile == profile &&
      other.tours == tours &&
      other.location == location &&
      other.locationConsent == locationConsent;

  @override
  int get hashCode => Object.hash(profile, tours, location, locationConsent);
}

/// Speichert [settings] für den angemeldeten Benutzer und meldet, ob Clerk sie
/// übernommen hat.
Future<bool> savePrivacySettings(
  ClerkAuthState auth,
  PrivacySettings settings,
) async {
  final user = auth.user;
  if (user == null) return false;
  if (PrivacySettings.fromUser(user) == settings) return true;
  try {
    await auth.updateUser(metadata: settings.mergeInto(user.unsafeMetadata));
  } catch (error, stack) {
    debugPrint('Privatsphäre konnte nicht gespeichert werden: $error\n$stack');
    return false;
  }
  final updated = auth.user;
  return updated != null && PrivacySettings.fromUser(updated) == settings;
}
