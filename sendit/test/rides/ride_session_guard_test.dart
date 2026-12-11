import 'fake_ride_draft_storage.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sendit/rides/controllers/ride_recording_controller.dart';
import 'package:sendit/rides/models/ride.dart';
import 'package:sendit/rides/services/ride_storage.dart';
import 'package:sendit/rides/widgets/ride_session_guard.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ride_recording_controller_test.dart' show FakeRideLocationSource;

class _Storage extends RideStorage {
  _Storage() : super(userId: 'rider');

  bool fail = false;
  Completer<void>? pendingWrite;

  @override
  Future<void> add(Ride ride) async {
    await pendingWrite?.future;
    if (fail) throw StateError('Disk full');
    await super.add(ride);
  }
}

void main() {
  late FakeRideLocationSource source;
  late _Storage storage;
  late RideRecordingController controller;
  late RideSessionGuard guard;
  late BuildContext context;
  late int signOuts;

  void initialize() {
    SharedPreferences.setMockInitialValues({});
    source = FakeRideLocationSource();
    storage = _Storage();
    controller = RideRecordingController(
      draftStorage: MemoryRideDraftStorage(),
      locationSource: source,
      storage: storage,
    );
    guard = RideSessionGuard(controller);
    signOuts = 0;
  }

  tearDown(() async {
    controller.dispose();
    await source.close();
  });

  Future<void> show(
    WidgetTester tester, {
    bool start = true,
    bool points = true,
  }) async {
    initialize();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (currentContext) {
              context = currentContext;
              return TextButton(
                onPressed: () => guard.run(context, () async => signOuts++),
                child: const Text('Abmelden'),
              );
            },
          ),
        ),
      ),
    );
    if (start) await controller.start();
    if (start && points) {
      source.add(
        RideTrackPoint(
          latitude: 48.3,
          longitude: 14.28,
          timestamp: DateTime.utc(2026, 12, 11),
        ),
      );
    }
    await tester.pump();
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
  }

  Future<void> signOut(WidgetTester tester) async {
    await tester.tap(find.text('Abmelden'));
    await settle(tester);
  }

  for (final paused in [false, true]) {
    testWidgets(
      'Speichert ${paused ? 'pausierte' : 'laufende'} Fahrt vor Abmelden',
      (tester) async {
        await show(tester);
        if (paused) await tester.runAsync(controller.pause);
        await signOut(tester);
        expect(signOuts, 0);
        expect(controller.points, hasLength(1));
        storage.pendingWrite = Completer<void>();
        await tester.tap(find.text('Speichern'));
        await settle(tester);
        expect(signOuts, 0, reason: 'Abmelden muss auf den Datenträger warten');
        storage.pendingWrite!.complete();
        await settle(tester);
        expect(signOuts, 1);
        expect((await storage.load()).single.points, hasLength(1));
        expect(await RideStorage(userId: 'other-rider').load(), isEmpty);
        expect(controller.state, RideRecordingState.idle);
      },
    );

    testWidgets('Abbrechen erhält ${paused ? 'pausierte' : 'laufende'} Fahrt', (
      tester,
    ) async {
      await show(tester);
      if (paused) await tester.runAsync(controller.pause);
      final state = controller.state;
      await signOut(tester);
      await tester.tap(find.text('Abbrechen'));
      await settle(tester);
      expect(signOuts, 0);
      expect(controller.state, state);
      expect(controller.points, hasLength(1));
      await tester.runAsync(controller.pause);
    });

    testWidgets('Verwirft ${paused ? 'pausierte' : 'laufende'} Fahrt bewusst', (
      tester,
    ) async {
      await show(tester);
      if (paused) await tester.runAsync(controller.pause);
      await signOut(tester);
      await tester.tap(find.text('Verwerfen'));
      await settle(tester);
      expect(signOuts, 1);
      expect(controller.state, RideRecordingState.idle);
      expect(controller.points, isEmpty);
      expect(await storage.load(), isEmpty);
      source.add(
        RideTrackPoint(latitude: 49, longitude: 15, timestamp: DateTime.now()),
      );
      await tester.pump();
      expect(controller.points, isEmpty);
    });
  }

  testWidgets(
    'Speicherfehler verhindert Abmelden und erlaubt erneutes Speichern',
    (tester) async {
      await show(tester);
      storage.fail = true;
      await signOut(tester);
      await tester.tap(find.text('Speichern'));
      await settle(tester);
      expect(signOuts, 0);
      expect(controller.points, hasLength(1));
      expect(controller.state, RideRecordingState.paused);
      expect(
        find.text('Die Fahrt konnte nicht gespeichert werden.'),
        findsOneWidget,
      );
      storage.fail = false;
      await signOut(tester);
      await tester.tap(find.text('Speichern'));
      await settle(tester);
      expect(signOuts, 1);
      expect(await storage.load(), hasLength(1));
    },
  );

  testWidgets('Leere Fahrt wird nur ausdrücklich verworfen', (tester) async {
    await show(tester, points: false);
    await signOut(tester);
    expect(find.text('Speichern'), findsNothing);
    expect(signOuts, 0);
    await tester.tap(find.text('Verwerfen'));
    await settle(tester);
    expect(signOuts, 1);
    expect(await storage.load(), isEmpty);
  });

  testWidgets('Ohne Fahrt wird direkt abgemeldet', (tester) async {
    await show(tester, start: false);
    await signOut(tester);
    expect(signOuts, 1);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('Zurück schließt nur den Dialog und erhält GPS-Punkte', (
    tester,
  ) async {
    await show(tester);
    await signOut(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(signOuts, 0);
    expect(controller.state, RideRecordingState.recording);
    expect(controller.points, hasLength(1));
    await tester.runAsync(controller.pause);
  });

  testWidgets('Parallele Abmeldewege erzeugen nur einen Dialog', (
    tester,
  ) async {
    await show(tester);
    final first = guard.run(context, () async => signOuts++);
    await guard.run(context, () async => signOuts++);
    await settle(tester);
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('Verwerfen'));
    await settle(tester);
    await first;
    expect(signOuts, 1);
  });

  testWidgets('Ausstehende Standortberechtigung verhindert Abmelden', (
    tester,
  ) async {
    await show(tester, start: false);
    source.pendingPermission = Completer<bool>();
    final start = controller.start();
    await signOut(tester);
    expect(signOuts, 0);
    source.pendingPermission!.complete(true);
    await start;
    expect(controller.state, RideRecordingState.recording);
    await tester.runAsync(controller.pause);
  });

  testWidgets(
    'Kein neuer Start während Clerk abmeldet, Wiederholung nach Fehler möglich',
    (tester) async {
      await show(tester, start: false);
      final pending = Completer<void>();
      final signOut = guard.run(context, () => pending.future);
      expect(await controller.start(), isFalse);
      pending.completeError(StateError('Offline'));
      await expectLater(signOut, throwsStateError);
      expect(controller.isBusy, isFalse);
      await guard.run(context, () async => signOuts++);
      expect(signOuts, 1);
      expect(await controller.start(), isTrue);
      await tester.runAsync(controller.pause);
    },
  );
}
