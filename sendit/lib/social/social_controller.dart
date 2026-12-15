import 'dart:async';

import 'package:flutter/foundation.dart';

import 'social_api.dart';

class SocialController extends ChangeNotifier {
  SocialController(this.api, this.userId, this._name) {
    _events = api.watch().listen((event) {
      isLive = event;
      notifyListeners();
      if (event) {
        _changes.add(null);
        unawaited(refresh());
      }
    });
    unawaited(refresh());
  }

  final SocialApi api;
  final String userId;
  final _closed = StreamController<void>.broadcast();
  Stream<void> get closed => _closed.stream;

  final _changes = StreamController<void>.broadcast();
  Stream<void> get changes => _changes.stream;
  late final StreamSubscription<bool> _events;
  String _name;
  String? _savedName;
  Future<void>? _refreshing;
  bool _refreshAgain = false;
  bool _disposed = false;
  bool isLive = true;
  SocialOverview? overview;
  Object? error;

  void updateName(String name) {
    if (_name == name) return;
    _name = name;
    unawaited(refresh());
  }

  Future<void> refresh() {
    _refreshAgain = true;
    return _refreshing ??= _refresh().whenComplete(() => _refreshing = null);
  }

  Future<void> _refresh() async {
    while (_refreshAgain && !_disposed) {
      _refreshAgain = false;
      try {
        final name = _name;
        if (_savedName != name) {
          await api.saveDriver(name);
          _savedName = name;
        }
        overview = await api.overview();
        error = null;
      } catch (failure) {
        error = failure;
      }
      if (!_disposed) notifyListeners();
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
