import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/ride_recording_controller.dart';
import '../services/ride_location_source.dart';
import '../services/ride_storage.dart';
import '../services/ride_draft_storage.dart';
import 'ride_session_guard.dart';

/// Eine Aufzeichnung pro angemeldetem Benutzer, gemeinsam für Karte und Konto.
class RideSessionScope extends StatefulWidget {
  const RideSessionScope({
    super.key,
    required this.userId,
    required this.child,
    this.draftStorage,
  });

  final String userId;
  final Widget child;
  final RideDraftStorage? draftStorage;

  static RideSessionGuard of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_RideSessionData>()!.session;

  @override
  State<RideSessionScope> createState() => _RideSessionScopeState();
}

class _RideSessionScopeState extends State<RideSessionScope>
    with WidgetsBindingObserver {
  late final _controller = RideRecordingController(
    locationSource: const GeolocatorRideLocationSource(),
    storage: RideStorage(userId: widget.userId),
    draftStorage:
        widget.draftStorage ?? FileRideDraftStorage(userId: widget.userId),
  );
  late final _session = RideSessionGuard(_controller);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_controller.initialize());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(_controller.checkpoint());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _RideSessionData(session: _session, child: widget.child);
}

class _RideSessionData extends InheritedWidget {
  const _RideSessionData({required this.session, required super.child});

  final RideSessionGuard session;

  @override
  bool updateShouldNotify(_RideSessionData oldWidget) =>
      session != oldWidget.session;
}
