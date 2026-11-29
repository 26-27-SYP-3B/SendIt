import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:sendit/privacy/privacy_settings.dart';
import 'package:sendit/privacy/privacy_settings_page.dart';
import 'package:sendit/profile/driver_profile.dart';

const _profile = DriverProfile(name: 'Max Muster', location: 'Linz');
const _linz = LatLng(48.3, 14.3);

/// Holds the settings like the Clerk user would and records save calls.
class _Host extends StatefulWidget {
  const _Host({this.initial = const PrivacySettings(), this.succeed = true});

  final PrivacySettings initial;
  final bool succeed;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late PrivacySettings stored = widget.initial;
  final saved = <PrivacySettings>[];

  Future<bool> _save(PrivacySettings value) async {
    saved.add(value);
    if (widget.succeed) stored = value;
    return widget.succeed;
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: PrivacySettingsPage(
      initial: stored,
      profile: _profile,
      onSave: _save,
    ),
  );
}

Future<_HostState> _open(
  WidgetTester tester, {
  PrivacySettings initial = const PrivacySettings(),
  bool succeed = true,
}) async {
  await tester.pumpWidget(_Host(initial: initial, succeed: succeed));
  return tester.state<_HostState>(find.byType(_Host));
}

Finder _segment(String tile, String label) =>
    find.descendant(of: find.byKey(Key(tile)), matching: find.text(label));

Finder _preview(Viewer viewer, String text) => find.descendant(
  of: find.byKey(Key('privacy-preview-${viewer.name}')),
  matching: find.text(text),
);

void main() {
  group('PrivacySettings', () {
    test('Standort ist ohne Zustimmung immer privat', () {
      const s = PrivacySettings(location: Audience.public);
      expect(s.location, Audience.private);
      expect(s.canSeeLocation(Viewer.friend), isFalse);
      expect(s.visibleLocation(_linz, Viewer.friend), isNull);
    });

    test('Zustimmung teilt zuerst nur mit Freunden, Widerruf sofort', () {
      final on = const PrivacySettings().withLocationConsent();
      expect(on.location, Audience.friends);
      expect(on.visibleLocation(_linz, Viewer.friend), _linz);
      expect(on.visibleLocation(_linz, Viewer.stranger), isNull);

      final off = on
          .copyWith(location: Audience.public)
          .withoutLocationConsent();
      expect(off.locationConsent, isFalse);
      expect(off.visibleLocation(_linz, Viewer.friend), isNull);
    });

    test('Regeln filtern Profil und Touren', () {
      const s = PrivacySettings(
        profile: Audience.friends,
        tours: Audience.private,
      );
      expect(s.visibleProfile(_profile, Viewer.stranger), isNull);
      expect(s.visibleProfile(_profile, Viewer.friend), _profile);
      expect(s.visibleTours([1, 2], Viewer.friend), isEmpty);
      expect(s.visibleTours([1, 2], Viewer.self), [1, 2]);
    });

    test('Metadaten: Rundreise und andere Einträge bleiben erhalten', () {
      final s = const PrivacySettings(
        profile: Audience.private,
      ).withLocationConsent().copyWith(location: Audience.public);
      final meta = s.mergeInto({
        'driverProfile': {'name': 'Max'},
      });
      expect(meta['driverProfile'], {'name': 'Max'});
      expect(PrivacySettings.fromMetadata(meta), s);
    });

    test('Metadaten: gespeicherter Standort ohne Zustimmung bleibt privat', () {
      final s = PrivacySettings.fromMetadata({
        'privacy': {'location': 'public', 'locationConsent': false},
      });
      expect(s.location, Audience.private);
    });

    test('Metadaten: fehlend oder kaputt ergibt Standardwerte', () {
      expect(PrivacySettings.fromMetadata(null), const PrivacySettings());
      expect(
        PrivacySettings.fromMetadata({'privacy': 'kaputt'}),
        const PrivacySettings(),
      );
      expect(
        PrivacySettings.fromMetadata({
          'privacy': {'profile': 'gibtsnicht'},
        }).profile,
        Audience.public,
      );
    });
  });

  group('PrivacySettingsPage', () {
    testWidgets('Änderung wirkt sofort und wird gespeichert', (tester) async {
      final host = await _open(tester);
      expect(_preview(Viewer.stranger, 'Profil: Max Muster'), findsOneWidget);

      await tester.tap(_segment('privacy-profile', 'Nur Freunde'));
      await tester.pump();

      expect(_preview(Viewer.stranger, 'Profil: verborgen'), findsOneWidget);
      expect(_preview(Viewer.friend, 'Profil: Max Muster'), findsOneWidget);
      expect(host.saved.single.profile, Audience.friends);
    });

    testWidgets('Standort nur nach Zustimmung im Dialog', (tester) async {
      final host = await _open(tester);
      final consent = find.byKey(const Key('privacy-location-consent'));

      await tester.tap(consent);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      expect(host.saved, isEmpty);
      expect(find.byKey(const Key('privacy-location')), findsNothing);

      await tester.tap(consent);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Zustimmen'));
      await tester.pumpAndSettle();
      expect(host.saved.last.locationConsent, isTrue);
      expect(_preview(Viewer.friend, 'Standort: wird geteilt'), findsOneWidget);
      expect(_preview(Viewer.stranger, 'Standort: verborgen'), findsOneWidget);

      await tester.tap(consent);
      await tester.pumpAndSettle();
      expect(host.saved.last.locationConsent, isFalse);
      expect(_preview(Viewer.friend, 'Standort: verborgen'), findsOneWidget);
    });

    testWidgets('Fehler beim Speichern stellt alten Stand wieder her', (
      tester,
    ) async {
      final host = await _open(tester, succeed: false);

      await tester.tap(_segment('privacy-tours', 'Öffentlich'));
      await tester.pump();
      await tester.pump();

      expect(host.saved.single.tours, Audience.public);
      expect(_preview(Viewer.stranger, 'Touren: verborgen'), findsOneWidget);
      expect(
        find.textContaining('konnte nicht gespeichert werden'),
        findsOneWidget,
      );
    });
  });
}
