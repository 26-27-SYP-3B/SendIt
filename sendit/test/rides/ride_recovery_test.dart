import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sendit/rides/controllers/ride_recording_controller.dart';
import 'package:sendit/rides/models/ride.dart';
import 'package:sendit/rides/services/ride_draft_storage.dart';
import 'package:sendit/rides/services/ride_storage.dart';
import 'package:sendit/rides/widgets/ride_recording_panel.dart';
import 'package:sendit/rides/widgets/ride_session_scope.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_ride_draft_storage.dart';
import 'ride_recording_controller_test.dart' show FakeRideLocationSource;

class _SlowDrafts extends MemoryRideDraftStorage {
  Completer<void>? pendingWrite;

  @override
  Future<void> save(Ride value) async {
    await pendingWrite?.future;
    await super.save(value);
  }
}

Ride _draft() => Ride(
  id: DateTime.utc(2026, 12, 11).microsecondsSinceEpoch.toString(),
  startedAt: DateTime.utc(2026, 12, 11),
  endedAt: DateTime.utc(2026, 12, 11, 0, 0, 10),
  distanceMeters: 100,
  durationSeconds: 10,
  points: [
    RideTrackPoint(
      latitude: 48.3,
      longitude: 14.28,
      timestamp: DateTime.utc(2026, 12, 11),
      startsSegment: true,
    ),
  ],
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Dauerhafte Zwischenstände', () {
    late Directory directory;
    late FakeRideLocationSource source;
    late DateTime now;
    final controllers = <RideRecordingController>[];

    FileRideDraftStorage files([String user = 'rider']) =>
        FileRideDraftStorage(userId: user, directory: () async => directory);

    RideRecordingController create({RideDraftStorage? drafts}) {
      final controller = RideRecordingController(
        locationSource: source,
        storage: RideStorage(userId: 'rider'),
        draftStorage: drafts ?? files(),
        now: () => now,
      );
      controllers.add(controller);
      return controller;
    }

    void crash(RideRecordingController controller) {
      // Kein stop/checkpoint: simuliert den Verlust des Arbeitsspeichers.
      controllers.remove(controller);
      controller.dispose();
    }

    Future<void> point(double latitude, double longitude) async {
      source.add(
        RideTrackPoint(
          latitude: latitude,
          longitude: longitude,
          timestamp: now,
        ),
      );
      await Future<void>.delayed(Duration.zero);
    }

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('sendit-ride-drafts-');
      source = FakeRideLocationSource();
      now = DateTime.utc(2026, 12, 11);
    });
    tearDown(() async {
      for (final controller in controllers) {
        await controller.checkpoint();
        controller.dispose();
      }
      controllers.clear();
      await source.close();
      // Ausschließlich das von diesem Test angelegte temporäre Verzeichnis.
      expect(
        directory.parent.absolute.path,
        Directory.systemTemp.absolute.path,
      );
      await directory.delete(recursive: true);
    });

    test(
      'GPS-Punkte überleben ohne Beenden und werden pausiert wiederhergestellt',
      () async {
        final controller = create();
        expect(await controller.start(), isTrue);
        await point(48.3, 14.28);
        now = now.add(const Duration(seconds: 10));
        await point(48.31, 14.29);
        // Vor dem simulierten Abbruch den jüngsten Zwischenstand abschließen.
        await controller.checkpoint();
        final saved = (await files().load())!;
        expect(saved.points, hasLength(2));
        expect(saved.durationSeconds, 10);
        crash(controller);

        now = now.add(const Duration(hours: 2));
        final restored = create();
        await restored.initialize();
        expect(restored.state, RideRecordingState.paused);
        expect(restored.recovered, isTrue);
        expect(restored.duration.inSeconds, 10);
        expect(restored.distanceMeters, saved.distanceMeters);
        expect(
          source.streamRequests,
          1,
          reason: 'Wiederherstellung startet kein GPS',
        );
        expect(await restored.start(), isFalse);

        await restored.resume();
        await point(49, 15);
        expect(restored.points.last.startsSegment, isTrue);
        expect(
          restored.distanceMeters,
          saved.distanceMeters,
          reason: 'Keine Strecke durch die Unterbrechung',
        );
        final ride = await restored.stop();
        expect(ride!.points, hasLength(3));
        expect(await files().load(), isNull);
        expect(await RideStorage(userId: 'rider').load(), hasLength(1));
        expect(await RideStorage(userId: 'other').load(), isEmpty);
      },
    );

    test('Pausierte Dauer bleibt beim Neustart unverändert', () async {
      final controller = create();
      await controller.start();
      await point(48.3, 14.28);
      now = now.add(const Duration(seconds: 12));
      await controller.pause();
      crash(controller);
      now = now.add(const Duration(days: 1));
      final restored = create();
      await restored.initialize();
      expect(restored.duration, const Duration(seconds: 12));
      expect(restored.points, hasLength(1));
    });

    test(
      'Unfertige temporäre Datei überschreibt keinen gültigen Zwischenstand',
      () async {
        await files().save(_draft());
        final file =
            (await directory
                    .list(recursive: true)
                    .where((file) => file.path.endsWith('.json'))
                    .toList())
                .single;
        await File('${file.path}.tmp').writeAsString('{"version":1,');
        expect((await files().load())!.points, hasLength(1));
        expect(await files('other').load(), isNull);
        await files().save(_draft());
        expect((await files().load())!.durationSeconds, 10);
        await files().clear();
        expect(await files().load(), isNull);
        expect(await File('${file.path}.tmp').exists(), isFalse);
      },
    );

    test('Defekte Datei wird nicht still überschrieben', () async {
      await files().save(_draft());
      final file =
          (await directory
                      .list(recursive: true)
                      .where((file) => file.path.endsWith('.json'))
                      .toList())
                  .single
              as File;
      await file.writeAsString('broken');
      final controller = create();
      await controller.initialize();
      expect(controller.needsRestore, isTrue);
      expect(await controller.start(), isFalse);
      expect(await file.readAsString(), 'broken');
      expect(source.streamRequests, 0);
      await files().save(_draft());
      await controller.initialize();
      expect(controller.recovered, isTrue);
      expect(controller.checkpointError, isNull);
    });

    test(
      'Schreibfehler erhält den letzten Zwischenstand und erlaubt Wiederholung',
      () async {
        final drafts = MemoryRideDraftStorage();
        final controller = create(drafts: drafts);
        await controller.start();
        await point(48.3, 14.28);
        expect(
          drafts.draft!.points,
          hasLength(1),
          reason: 'GPS löst automatisches Speichern aus',
        );
        drafts.failSave = true;
        now = now.add(const Duration(seconds: 10));
        await point(48.31, 14.29);
        expect(await controller.checkpoint(), isFalse);
        expect(drafts.draft!.points, hasLength(1));
        expect(controller.points, hasLength(2));
        expect(controller.checkpointError, isNotNull);
        drafts.failSave = false;
        expect(await controller.checkpoint(), isTrue);
        expect(drafts.draft!.points, hasLength(2));
        expect(controller.checkpointError, isNull);
      },
    );

    test(
      'Langsames Zwischenspeichern kann verworfene Fahrt nicht wieder anlegen',
      () async {
        final drafts = _SlowDrafts();
        final controller = create(drafts: drafts);
        await controller.start();
        drafts.pendingWrite = Completer<void>();
        await point(48.3, 14.28);
        final discarding = controller.discard();
        expect(controller.isBusy, isTrue);
        drafts.pendingWrite!.complete();
        expect(await discarding, isTrue);
        expect(await drafts.load(), isNull);
        crash(controller);
        final restored = create(drafts: drafts);
        await restored.initialize();
        expect(restored.state, RideRecordingState.idle);
        expect(await RideStorage(userId: 'rider').load(), isEmpty);
      },
    );

    test('Abbruch nach Historie-Speichern erzeugt keine doppelte Wiederherstellung', () async {
      final drafts = MemoryRideDraftStorage();
      final controller = create(drafts: drafts);
      await controller.start();
      await point(48.3, 14.28);
      drafts.failClear = true;
      expect(await controller.stop(), isNull);
      expect(await RideStorage(userId: 'rider').load(), hasLength(1));
      expect(drafts.draft, isNotNull);
      crash(controller);
      drafts.failClear = false;
      final restored = create(drafts: drafts);
      await restored.initialize();
      expect(restored.state, RideRecordingState.idle);
      expect(restored.recovered, isFalse);
      expect(drafts.draft, isNull);
    });
  });

  testWidgets('Sichert auch ohne neue GPS-Punkte regelmäßig die Dauer', (
    tester,
  ) async {
    var now = DateTime.utc(2026, 12, 11);
    final drafts = MemoryRideDraftStorage();
    final source = FakeRideLocationSource();
    final controller = RideRecordingController(
      locationSource: source,
      storage: RideStorage(userId: 'timer'),
      draftStorage: drafts,
      now: () => now,
    );
    await controller.start();
    now = now.add(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 5));
    expect(drafts.draft!.durationSeconds, 5);
    controller.dispose();
    await source.close();
  });

  testWidgets(
    'Wiederherstellung bietet Fortsetzen, Speichern und bewusstes Verwerfen',
    (tester) async {
      final drafts = MemoryRideDraftStorage()..draft = _draft();
      await tester.pumpWidget(
        MaterialApp(
          home: RideSessionScope(
            userId: 'rider',
            draftStorage: drafts,
            child: Scaffold(
              body: Builder(
                builder: (context) => RideRecordingPanel(
                  controller: RideSessionScope.of(context).controller,
                  onShowHistory: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Zwischenstand wiederhergestellt'),
        findsOneWidget,
      );
      expect(find.text('Fortsetzen'), findsOneWidget);
      expect(find.text('Speichern'), findsOneWidget);
      final saves = drafts.saves;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(drafts.saves, greaterThan(saves));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.tap(find.text('Fahrt verwerfen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      expect(drafts.draft, isNotNull);
      await tester.tap(find.text('Fahrt verwerfen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Verwerfen'));
      await tester.pumpAndSettle();
      expect(drafts.draft, isNull);
      expect(find.text('Aufzeichnung starten'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
