import 'dart:async';

import 'package:flutter/foundation.dart';

import 'social_api.dart';

class SocialController extends ChangeNotifier {
  SocialController(this.api, this.userId, this._name) {
    _events = api.watch().listen((connected) {
      if (_disposed) return;
      isLive = connected;
      notifyListeners();
      if (connected) {
        _changes.add(null);
        unawaited(refresh());
      }
    });
    unawaited(refresh());
  }

  final SocialApi api;
  final String userId;
  final _changes = StreamController<void>.broadcast();
  Stream<void> get changes => _changes.stream;
  bool isLive = true;
  final _closed = StreamController<void>.broadcast();
  Stream<void> get closed => _closed.stream;
  late final StreamSubscription<bool> _events;
  String _name;
  String? _savedName;
  Future<void>? _refreshing;
  bool _refreshAgain = false;
  bool _disposed = false;
  SocialOverview? overview;
  Object? error;

  void updateName(String name) {
    if (_name == name) return;
    _name = name;
    unawaited(refresh());
  }

  Future<void> refresh() {
    if (_disposed) return Future<void>.value();
    _refreshAgain = true;
    return _refreshing ??= Future<void>.microtask(_refresh);
  }

  Future<void> _refresh() async {
    try {
      while (_refreshAgain && !_disposed) {
        _refreshAgain = false;
        try {
          final name = _name;
          if (_savedName != name) {
            await api.saveDriver(name);
            if (_disposed) return;
            _savedName = name;
          }
          overview = await api.overview();
          error = null;
        } catch (failure) {
          error = failure;
        }
        if (!_disposed) notifyListeners();
      }
    } finally {
      _refreshing = null;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_closed.close());
    api.close();
    unawaited(_events.cancel());
    unawaited(_changes.close());
    super.dispose();
  }
}
