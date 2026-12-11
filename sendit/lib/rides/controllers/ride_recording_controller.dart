import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models/ride.dart';
import '../services/ride_location_source.dart';
import '../services/ride_storage.dart';

enum RideRecordingState { idle, recording, paused }

/// Steuert Start, Pause, Fortsetzen und Beenden einer GPS-Fahrt.
class RideRecordingController extends ChangeNotifier {
  RideRecordingController({
    required this._locationSource,
    required this._storage,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final RideLocationSource _locationSource;
  final RideStorage _storage;
  final DateTime Function() _now;
  final List<RideTrackPoint> _points = [];

  StreamSubscription<RideTrackPoint>? _positionSubscription;
  RideRecordingState _state = RideRecordingState.idle;
  DateTime? _startedAt;
  DateTime? _segmentStartedAt;
  Duration _recordedDuration = Duration.zero;
  double _distanceMeters = 0;
  bool _beginNewSegment = true;
  bool _isStarting = false;
  bool _isPausing = false;
  bool _isStopping = false;
  bool _isChangingSession = false;
  bool _disposed = false;
  String? _errorMessage;

  RideRecordingState get state => _state;
  List<RideTrackPoint> get points => List.unmodifiable(_points);
  DateTime? get startedAt => _startedAt;
  double get distanceMeters => _distanceMeters;
  String? get errorMessage => _errorMessage;
  bool get isStopping => _isStopping;
  bool get isBusy =>
      _isStarting || _isPausing || _isStopping || _isChangingSession;

  Duration get duration {
    if (_state == RideRecordingState.recording && _segmentStartedAt != null) {
      return _recordedDuration + _now().difference(_segmentStartedAt!);
    }
    return _recordedDuration;
  }

  Future<bool> start() async {
    if (_disposed || isBusy || _state != RideRecordingState.idle) return false;

    _isStarting = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final permitted = await _locationSource.requestPermission();
      if (_disposed) return false;
      if (!permitted) {
        _errorMessage = 'Standortberechtigung oder GPS ist nicht verfügbar.';
        return false;
      }

      _listenToPositions();
      _startedAt = _now();
      _segmentStartedAt = _startedAt;
      _state = RideRecordingState.recording;
      return true;
    } catch (_) {
      _errorMessage = 'Die GPS-Aufzeichnung konnte nicht gestartet werden.';
      return false;
    } finally {
      _isStarting = false;
      if (!_disposed) notifyListeners();
    }
  }

  void _listenToPositions() {
    _positionSubscription = _locationSource.positions.listen(
      _addPosition,
      onError: (Object _) => unawaited(_pauseAfterGpsLoss()),
      onDone: () => unawaited(_pauseAfterGpsLoss()),
    );
  }

  void _addPosition(RideTrackPoint point) {
    if (_disposed || _state != RideRecordingState.recording) return;
    if (!point.latitude.isFinite ||
        !point.longitude.isFinite ||
        point.latitude < -90 ||
        point.latitude > 90 ||
        point.longitude < -180 ||
        point.longitude > 180) {
      return;
    }

    if (_points.isNotEmpty) {
      final previous = _points.last;
      if (!point.timestamp.isAfter(previous.timestamp)) return;

      if (!_beginNewSegment) {
        _distanceMeters += const Distance().as(
          LengthUnit.Meter,
          previous.position,
          point.position,
        );
      }
    }

    _points.add(
      RideTrackPoint(
        latitude: point.latitude,
        longitude: point.longitude,
        timestamp: point.timestamp,
        startsSegment: _beginNewSegment,
      ),
    );
    _beginNewSegment = false;
    notifyListeners();
  }

  Future<void> _pauseAfterGpsLoss() => _pause(
    'Die GPS-Verbindung wurde unterbrochen. Du kannst die Fahrt fortsetzen.',
  );

  Future<void> pause() => _pause();

  Future<void> _pause([String? message]) async {
    if (_disposed || isBusy || _state != RideRecordingState.recording) return;
    _isPausing = true;
    _recordedDuration += _now().difference(_segmentStartedAt!);
    _segmentStartedAt = null;
    _state = RideRecordingState.paused;
    _beginNewSegment = true;
    _errorMessage = message;
    final subscription = _positionSubscription;
    _positionSubscription = null;
    notifyListeners();
    try {
      await subscription?.cancel();
    } catch (_) {
      _errorMessage = 'Die GPS-Verbindung konnte nicht sauber beendet werden.';
    } finally {
      _isPausing = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> resume() async {
    if (_disposed || isBusy || _state != RideRecordingState.paused) return;

    _isStarting = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final permitted = await _locationSource.requestPermission();
      if (_disposed) return;
      if (!permitted) {
        _errorMessage = 'Standortberechtigung oder GPS ist nicht verfügbar.';
        return;
      }
      _listenToPositions();
      _segmentStartedAt = _now();
      _state = RideRecordingState.recording;
    } catch (_) {
      _errorMessage = 'Die GPS-Aufzeichnung konnte nicht fortgesetzt werden.';
    } finally {
      _isStarting = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<Ride?> stop() async {
    if (_disposed || isBusy || _state == RideRecordingState.idle) return null;
    _isStopping = true;
    _errorMessage = null;

    if (_state == RideRecordingState.recording) {
      _recordedDuration += _now().difference(_segmentStartedAt!);
    }

    _state = RideRecordingState.paused;
    _segmentStartedAt = null;
    _beginNewSegment = true;
    final subscription = _positionSubscription;
    _positionSubscription = null;
    notifyListeners();

    final start = _startedAt!;
    final ride = _points.isEmpty
        ? null
        : Ride(
            id: start.microsecondsSinceEpoch.toString(),
            startedAt: start,
            endedAt: _now(),
            distanceMeters: _distanceMeters,
            durationSeconds: _recordedDuration.inSeconds,
            points: List.unmodifiable(_points),
          );

    try {
      await subscription?.cancel();
      if (ride != null) await _storage.add(ride);
      _reset();
      return ride;
    } catch (_) {
      _errorMessage = 'Die Fahrt konnte nicht gespeichert werden.';
      return null;
    } finally {
      _isStopping = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Verwirft eine Fahrt nur nach einer ausdrücklichen Benutzerentscheidung.
  Future<bool> discard() async {
    if (_disposed || isBusy) return false;
    if (_state == RideRecordingState.recording) await pause();
    if (_disposed || isBusy) return false;
    _reset();
    notifyListeners();
    return true;
  }

  /// Verhindert einen neuen Start, während Clerk die Sitzung beendet/wechselt.
  Future<void> changeSession(Future<void> Function() action) async {
    if (_disposed || isBusy || _state != RideRecordingState.idle) return;
    _isChangingSession = true;
    notifyListeners();
    try {
      await action();
    } finally {
      _isChangingSession = false;
      if (!_disposed) notifyListeners();
    }
  }

  void _reset() {
    _state = RideRecordingState.idle;
    _startedAt = null;
    _segmentStartedAt = null;
    _recordedDuration = Duration.zero;
    _distanceMeters = 0;
    _beginNewSegment = true;
    _points.clear();
    _errorMessage = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _positionSubscription?.cancel();
    super.dispose();
  }
}
