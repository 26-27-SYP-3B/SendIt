import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sendit/rides/controllers/ride_recording_controller.dart';
import 'package:sendit/rides/models/ride.dart';
import 'package:sendit/rides/services/ride_location_source.dart';
import 'package:sendit/rides/services/ride_storage.dart';
import 'package:sendit/rides/widgets/ride_history_page.dart';
import 'package:sendit/rides/widgets/ride_recording_panel.dart';
import 'package:sendit/rides/widgets/ride_summary.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_ride_draft_storage.dart';

class _FakeLocationSource implements RideLocationSource {
  final controller = StreamController<RideTrackPoint>.broadcast();

  @override
  Future<bool> requestPermission() async => true;

  @override
  Stream<RideTrackPoint> get positions => controller.stream;
}

final _start = DateTime.utc(2026, 11, 23, 10);

RideTrackPoint _point(
  int seconds, {
  double? altitude,
  bool startsSegment = false,
}) => RideTrackPoint(
  latitude: 48.3 + seconds / 10000,
  longitude: 14.28,
  timestamp: _start.add(Duration(seconds: seconds)),
  altitude: altitude,
  startsSegment: startsSegment,
);

Ride _ride({List<RideTrackPoint>? points}) => Ride(
  id: 'ride-1',
  startedAt: _start,
  endedAt: _start.add(const Duration(hours: 1)),
  distanceMeters: 45250,
  durationSeconds: 3600,
  points:
      points ??
      [
        _point(0, altitude: 300, startsSegment: true),
        _point(60, altitude: 350),
        _point(120, altitude: 320),
        _point(180, altitude: 400),
      ],
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Kennzahlen', () {
    test('Durchschnittsgeschwindigkeit bezieht sich auf die Fahrzeit', () {
      expect(_ride().averageSpeedKmh, closeTo(45.25, 0.001));
      final standing = Ride(
        id: 'x',
        startedAt: _start,
        endedAt: _start,
        distanceMeters: 0,
        durationSeconds: 0,
        points: const [],
      );
      expect(standing.averageSpeedKmh, 0);
    });

    test('Höhenmeter zählen nur Anstiege', () {
      // 300 → 350 (+50), 350 → 320 (bergab), 320 → 400 (+80)
      expect(_ride().elevationGainMeters, 130);
    });

    test('GPS-Rauschen unter der Schwelle ergibt keine Höhenmeter', () {
      final ride = _ride(
        points: [
          for (var i = 0; i < 20; i++)
            _point(i * 10, altitude: i.isEven ? 300 : 302),
        ],
      );
      expect(ride.elevationGainMeters, 0);
    });

    test('Höhenunterschied über eine Pause hinweg wird nicht gezählt', () {
      final ride = _ride(
        points: [
          _point(0, altitude: 300, startsSegment: true),
          _point(60, altitude: 310),
          _point(600, altitude: 500, startsSegment: true),
          _point(660, altitude: 520),
        ],
      );
      expect(ride.elevationGainMeters, 30);
    });

    test('Ohne Höhendaten sind die Höhenmeter unbekannt', () {
      final ride = _ride(points: [_point(0), _point(60)]);
      expect(ride.elevationGainMeters, isNull);
      expect(formatRideElevation(ride), '–');
    });

    test('Höhe übersteht den JSON-Roundtrip', () {
      final restored = Ride.fromJson(_ride().toJson());
      expect(restored.points.map((p) => p.altitude), [300, 350, 320, 400]);
      final legacy = RideTrackPoint.fromJson({
        'latitude': 48.3,
        'longitude': 14.28,
        'timestamp': _start.toIso8601String(),
      });
      expect(legacy.altitude, isNull);
    });
  });

  testWidgets('Zusammenfassung zeigt Karte und alle Kennzahlen', (
    tester,
  ) async {
    await tester.pumpWidget(MaterialApp(home: RideSummaryPage(ride: _ride())));
    expect(find.text('Fahrtzusammenfassung'), findsOneWidget);
    expect(find.byType(RideTrackMap), findsOneWidget);
    expect(_text(tester, 'summary_distance'), '45,25 km');
    expect(_text(tester, 'summary_duration'), '01:00:00');
    expect(_text(tester, 'summary_speed'), '45,3 km/h');
    expect(_text(tester, 'summary_elevation'), '130 m');
  });

  testWidgets('Nach dem Beenden erscheint die Zusammenfassung', (tester) async {
    final source = _FakeLocationSource();
    var now = _start;
    final controller = RideRecordingController(
      locationSource: source,
      storage: RideStorage(userId: 'summary'),
      draftStorage: MemoryRideDraftStorage(),
      now: () => now,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RideRecordingPanel(
            controller: controller,
            onShowHistory: () {},
          ),
        ),
      ),
    );

    expect(await controller.start(), isTrue);
    source.controller.add(_point(0, altitude: 300));
    await tester.pump();
    now = _start.add(const Duration(minutes: 10));
    source.controller.add(_point(600, altitude: 340));
    await tester.pump();

    await tester.tap(find.byKey(const Key('stop_ride_button')));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Fahrtzusammenfassung'), findsOneWidget);
    expect(_text(tester, 'summary_duration'), '00:10:00');
    expect(_text(tester, 'summary_elevation'), '40 m');

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    await source.controller.close();
  });

  testWidgets('Vergangene Fahrt aus der Liste zeigt die Zusammenfassung', (
    tester,
  ) async {
    final storage = RideStorage(userId: 'history');
    await storage.add(_ride());
    await tester.pumpWidget(
      MaterialApp(home: RideHistoryPage(storage: storage)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('45,25 km'), findsOneWidget);

    await tester.tap(find.byType(ListTile));
    await tester.pump();
    expect(find.text('Fahrtdetails'), findsOneWidget);
    expect(_text(tester, 'summary_speed'), '45,3 km/h');
    expect(_text(tester, 'summary_elevation'), '130 m');
  });
}

String? _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data;
