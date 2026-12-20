import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models/ride.dart';
import '../services/ride_draft_storage.dart';
import '../services/ride_location_source.dart';
import '../services/ride_storage.dart';

enum RideRecordingState { idle, recording, paused }

/// Steuert Start, Pause, Fortsetzen und Beenden einer GPS-Fahrt.
class RideRecordingController extends ChangeNotifier {
  RideRecordingController({
    required this._locationSource,
    required this._storage,
    required this._draftStorage,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final RideLocationSource _locationSource;
  final RideStorage _storage;
  final RideDraftStorage _draftStorage;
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
  String? _checkpointError;
  bool _isRestoring = false;
  bool _initialized = false;
  bool _recovered = false;
  Future<void>? _initialization;
  Future<bool>? _draftWrite;
  Ride? _pendingDraft;
  Timer? _checkpointTimer;

  RideRecordingState get state => _state;
  List<RideTrackPoint> get points => List.unmodifiable(_points);
  DateTime? get startedAt => _startedAt;
  double get distanceMeters => _distanceMeters;
  String? get errorMessage => _errorMessage;
  String? get checkpointError => _checkpointError;
  bool get recovered => _recovered;
  bool get needsRestore => !_initialized;
  bool get isStopping => _isStopping;
  bool get isBusy =>
      _isStarting ||
      _isPausing ||
      _isStopping ||
      _isChangingSession ||
      _isRestoring;

  Future<void> initialize() {
    if (_initialized || _disposed) return Future<void>.value();
    return _initialization ??= _restoreDraft();
  }

  Future<void> _restoreDraft() async {
    _isRestoring = true;
    notifyListeners();
    try {
      final draft = await _draftStorage.load();
      if (_disposed) return;
      if (draft != null) {
        final saved = await _storage.load();
        if (_disposed) return;
        if (saved.any((ride) => ride.id == draft.id)) {
          // Ein Absturz zwischen Historie-Speichern und Entwurf-Löschen.
          await _draftStorage.clear();
        } else {
          _startedAt = draft.startedAt;
          _points.addAll(draft.points);
          _distanceMeters = draft.distanceMeters;
          _recordedDuration = Duration(seconds: draft.durationSeconds);
          _state = RideRecordingState.paused;
          _beginNewSegment = true;
          _recovered = true;
        }
      }
      _initialized = true;
      _checkpointError = null;
    } catch (_) {
      _checkpointError =
          'Die gesicherte Fahrt konnte nicht geladen werden. '
          'Bitte versuche es erneut. Sie wird nicht überschrieben.';
    } finally {
      _isRestoring = false;
      _initialization = null;
      if (!_disposed) notifyListeners();
    }
  }

  Ride _snapshot() => Ride(
    id: _startedAt!.microsecondsSinceEpoch.toString(),
    startedAt: _startedAt!,
    endedAt: _now(),
    distanceMeters: _distanceMeters,
    durationSeconds: duration.inSeconds,
    points: List.unmodifiable(_points),
  );

  /// Wartet auf den jüngsten Zwischenstand; langsame Schreibvorgänge sammeln
  /// höchstens einen weiteren Snapshot statt einer unbegrenzten Warteschlange.
  Future<bool> checkpoint() {
    if (_disposed || _startedAt == null || _isStopping) {
      return _draftWrite ?? Future<bool>.value(true);
    }
    _pendingDraft = _snapshot();
    return _draftWrite ??= _writeDrafts();
  }

  Future<bool> _writeDrafts() async {
    var succeeded = true;
    try {
      while (_pendingDraft != null) {
        final draft = _pendingDraft!;
        _pendingDraft = null;
        try {
          await _draftStorage.save(draft);
          _checkpointError = null;
          succeeded = true;
        } catch (_) {
          _checkpointError =
              'Zwischenspeichern fehlgeschlagen. Die Fahrt '
              'ist noch im Speicher. Bitte Speicherplatz prüfen und erneut sichern.';
          succeeded = false;
        }
      }
      return succeeded;
    } finally {
      _draftWrite = null;
      if (!_disposed) notifyListeners();
    }
  }

  void _startCheckpointTimer() {
    _checkpointTimer?.cancel();
    _checkpointTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      unawaited(checkpoint());
    });
  }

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
      await initialize();
      if (_disposed || !_initialized || _state != RideRecordingState.idle) {
        return false;
      }
      final permitted = await _locationSource.requestPermission();
      if (_disposed) return false;
      if (!permitted) {
        _errorMessage = 'Standortberechtigung oder GPS ist nicht verfügbar.';
        return false;
      }

      _startedAt = _now();
      _state = RideRecordingState.paused;
      if (!await checkpoint() || _disposed) return false;
      _listenToPositions();
      _segmentStartedAt = _startedAt;
      _state = RideRecordingState.recording;
      _startCheckpointTimer();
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
        altitude: point.altitude,
        startsSegment: _beginNewSegment,
      ),
    );
    _beginNewSegment = false;
    unawaited(checkpoint());
    notifyListeners();
  }

  Future<void> _pauseAfterGpsLoss() => _pause(
    'Die GPS-Verbindung wurde unterbrochen. Du kannst die Fahrt fortsetzen.',
  );

  Future<void> pause() => _pause();

  Future<void> _pause([String? message]) async {
    if (_disposed || isBusy || _state != RideRecordingState.recording) return;
    _isPausing = true;
    _checkpointTimer?.cancel();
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
      await checkpoint();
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
      _recovered = false;
      _startCheckpointTimer();
      await checkpoint();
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
    _checkpointTimer?.cancel();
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
      await _draftWrite;
      if (ride != null) await _storage.add(ride);
      await _draftStorage.clear();
      _reset();
      return ride;
    } catch (_) {
      _errorMessage = 'Die Fahrt konnte nicht gespeichert werden.';
      return null;
    } finally {
      _isStopping = false;
      if (!_disposed && _state != RideRecordingState.idle) await checkpoint();
      if (!_disposed) notifyListeners();
    }
  }

  /// Verwirft eine Fahrt nur nach einer ausdrücklichen Benutzerentscheidung.
  Future<bool> discard() async {
    if (_disposed || isBusy) return false;
    if (_state == RideRecordingState.recording) await pause();
    if (_disposed || isBusy) return false;
    _isStopping = true;
    notifyListeners();
    try {
      await _draftWrite;
      await _draftStorage.clear();
      _reset();
      _initialized = true;
      return true;
    } catch (_) {
      _errorMessage = 'Die gesicherte Fahrt konnte nicht verworfen werden.';
      return false;
    } finally {
      _isStopping = false;
      if (!_disposed) notifyListeners();
    }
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
    _checkpointError = null;
    _recovered = false;
    _checkpointTimer?.cancel();
  }

  @override
  void dispose() {
    _disposed = true;
    _checkpointTimer?.cancel();
    _positionSubscription?.cancel();
    super.dispose();
  }
}
