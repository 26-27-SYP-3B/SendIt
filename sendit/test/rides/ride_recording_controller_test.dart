import 'fake_ride_draft_storage.dart';

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sendit/rides/controllers/ride_recording_controller.dart';
import 'package:sendit/rides/models/ride.dart';
import 'package:sendit/rides/services/ride_location_source.dart';
import 'package:sendit/rides/services/ride_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeRideLocationSource implements RideLocationSource {
  final StreamController<RideTrackPoint> _controller =
      StreamController<RideTrackPoint>.broadcast();

  bool permissionGranted = true;
  Completer<bool>? pendingPermission;
  int streamRequests = 0;

  @override
  Future<bool> requestPermission() async => pendingPermission == null
      ? permissionGranted
      : await pendingPermission!.future;

  @override
  Stream<RideTrackPoint> get positions {
    streamRequests++;
    return _controller.stream;
  }

  void add(RideTrackPoint point) => _controller.add(point);

  Future<void> close() => _controller.close();
}

class FailingRideStorage extends RideStorage {
  FailingRideStorage() : super(userId: 'retry-test');

  bool fail = true;

  @override
  Future<void> add(Ride ride) async {
    if (fail) throw StateError('Schreibfehler');
    await super.add(ride);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Starten, GPS-Punkte erfassen und Fahrt speichern', () async {
    final source = FakeRideLocationSource();
    var now = DateTime.utc(2026, 11, 23, 10);
    final controller = RideRecordingController(
      draftStorage: MemoryRideDraftStorage(),
      locationSource: source,
      storage: RideStorage(userId: 'test'),
      now: () => now,
    );

    expect(await controller.start(), isTrue);
    expect(controller.state, RideRecordingState.recording);

    source.add(
      RideTrackPoint(latitude: 48.3, longitude: 14.28, timestamp: now),
    );
    await Future<void>.delayed(Duration.zero);

    now = now.add(const Duration(seconds: 10));
    source.add(
      RideTrackPoint(latitude: 48.31, longitude: 14.29, timestamp: now),
    );
    await Future<void>.delayed(Duration.zero);

    final pendingRide = controller.stop();
    expect(await controller.stop(), isNull);
    final ride = await pendingRide;

    expect(ride, isNotNull);
    expect(ride!.points, hasLength(2));
    expect(ride.distanceMeters, greaterThan(0));
    expect(ride.durationSeconds, 10);
    expect(controller.state, RideRecordingState.idle);

    final stored = await RideStorage(userId: 'test').load();
    expect(stored.single.id, ride.id);
    await source.close();
    controller.dispose();
  });

  test('Pause zählt nicht zur Aufzeichnungsdauer', () async {
    final source = FakeRideLocationSource();
    var now = DateTime.utc(2026, 11, 23, 10);
    final controller = RideRecordingController(
      draftStorage: MemoryRideDraftStorage(),
      locationSource: source,
      storage: RideStorage(userId: 'pause-test'),
      now: () => now,
    );

    expect(await controller.start(), isTrue);
    source.add(
      RideTrackPoint(latitude: 48.3, longitude: 14.28, timestamp: now),
    );
    await Future<void>.delayed(Duration.zero);

    now = now.add(const Duration(seconds: 10));
    await controller.pause();
    expect(controller.state, RideRecordingState.paused);
    expect(controller.duration, const Duration(seconds: 10));

    now = now.add(const Duration(minutes: 5));
    await controller.resume();
    now = now.add(const Duration(seconds: 20));

    final ride = await controller.stop();
    expect(ride!.durationSeconds, 30);
    await source.close();
    controller.dispose();
  });

  test('Bewegung während der Pause wird nicht zur Strecke gerechnet', () async {
    final source = FakeRideLocationSource();
    var now = DateTime.utc(2026, 11, 23, 10);
    final controller = RideRecordingController(
      draftStorage: MemoryRideDraftStorage(),
      locationSource: source,
      storage: RideStorage(userId: 'pause-distance-test'),
      now: () => now,
    );

    await controller.start();
    source.add(
      RideTrackPoint(latitude: 48.3, longitude: 14.28, timestamp: now),
    );
    await Future<void>.delayed(Duration.zero);

    now = now.add(const Duration(seconds: 10));
    await controller.pause();

    now = now.add(const Duration(minutes: 5));
    await controller.resume();
    source.add(
      RideTrackPoint(latitude: 48.4, longitude: 14.38, timestamp: now),
    );
    await Future<void>.delayed(Duration.zero);

    final ride = await controller.stop();
    expect(ride, isNotNull);
    expect(ride!.points, hasLength(2));
    expect(ride.distanceMeters, 0);
    final savedRide = (await RideStorage(
      userId: 'pause-distance-test',
    ).load()).single;
    expect(savedRide.segments.map((segment) => segment.length), [1, 1]);
    await source.close();
    controller.dispose();
  });

  test('Start wird ohne Standortberechtigung abgelehnt', () async {
    final source = FakeRideLocationSource()..permissionGranted = false;
    final controller = RideRecordingController(
      draftStorage: MemoryRideDraftStorage(),
      locationSource: source,
      storage: RideStorage(userId: 'denied-test'),
    );

    expect(await controller.start(), isFalse);
    expect(controller.state, RideRecordingState.idle);
    expect(controller.errorMessage, isNotNull);
    await source.close();
    controller.dispose();
  });

  test('Start reagiert nur einmal während der Berechtigungsprüfung', () async {
    final permission = Completer<bool>();
    final source = FakeRideLocationSource()..pendingPermission = permission;
    final controller = RideRecordingController(
      draftStorage: MemoryRideDraftStorage(),
      locationSource: source,
      storage: RideStorage(userId: 'double-start-test'),
    );
    addTearDown(() async {
      controller.dispose();
      await source.close();
    });

    final firstStart = controller.start();
    expect(await controller.start(), isFalse);
    permission.complete(true);
    expect(await firstStart, isTrue);
    expect(source.streamRequests, 1);
  });

  test('Eine ausstehende Berechtigung startet nach dispose kein GPS', () async {
    final permission = Completer<bool>();
    final source = FakeRideLocationSource()..pendingPermission = permission;
    final controller = RideRecordingController(
      draftStorage: MemoryRideDraftStorage(),
      locationSource: source,
      storage: RideStorage(userId: 'dispose-test'),
    );
    addTearDown(source.close);

    final start = controller.start();
    controller.dispose();
    permission.complete(true);
    expect(await start, isFalse);
    expect(source.streamRequests, 0);
  });

  test(
    'Ein Speicherfehler erlaubt einen erneuten Stopp ohne Datenverlust',
    () async {
      final source = FakeRideLocationSource();
      final storage = FailingRideStorage();
      final controller = RideRecordingController(
        draftStorage: MemoryRideDraftStorage(),
        locationSource: source,
        storage: storage,
      );
      addTearDown(() async {
        controller.dispose();
        await source.close();
      });

      await controller.start();
      source.add(
        RideTrackPoint(
          latitude: 48.3,
          longitude: 14.28,
          timestamp: DateTime.now(),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(await controller.stop(), isNull);
      expect(controller.errorMessage, isNotNull);
      expect(controller.points, hasLength(1));

      storage.fail = false;
      expect(await controller.stop(), isNotNull);
      expect((await storage.load()).single.points, hasLength(1));
    },
  );
}
