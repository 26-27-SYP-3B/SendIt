import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/ride.dart';

/// Speichert abgeschlossene Fahrten getrennt nach Benutzer.
class RideStorage {
  RideStorage({required String userId}) : _key = 'rides_$userId';

  static final _pendingAdds = <String, Future<void>>{};

  final String _key;

  Future<List<Ride>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return [];

    try {
      final rides = jsonDecode(raw) as List<dynamic>;
      return rides
          .map((ride) => Ride.fromJson(ride as Map<String, dynamic>))
          .toList();
    } catch (error) {
      debugPrint('Gespeicherte Fahrten konnten nicht gelesen werden: $error');
      return [];
    }
  }

  Future<void> save(List<Ride> rides) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(rides.map((ride) => ride.toJson()).toList());
    try {
      if (!await prefs.setString(_key, encoded)) {
        throw StateError('Die Fahrt konnte nicht lokal gespeichert werden.');
      }
    } catch (_) {
      // SharedPreferences aktualisiert seinen Cache vor dem Schreibvorgang.
      await prefs.reload();
      rethrow;
    }
  }

  Future<void> add(Ride ride) async {
    final previous = _pendingAdds[_key] ?? Future<void>.value();
    final pending = previous.catchError((Object _) {}).then((_) => _add(ride));
    _pendingAdds[_key] = pending;
    try {
      await pending;
    } finally {
      if (identical(_pendingAdds[_key], pending)) _pendingAdds.remove(_key);
    }
  }

  Future<void> _add(Ride ride) async {
    final rides = await load();
    rides.removeWhere((existing) => existing.id == ride.id);
    rides.insert(0, ride);
    await save(rides);
  }
}
