import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/ride.dart';

abstract interface class RideDraftStorage {
  Future<Ride?> load();
  Future<void> save(Ride draft);
  Future<void> clear();
}

/// Ein dauerhafter Zwischenstand pro Konto, getrennt von der Fahrtenhistorie.
/// Erst die vollständig geschriebene Datei ersetzt den letzten Zwischenstand.
class FileRideDraftStorage implements RideDraftStorage {
  FileRideDraftStorage({
    required this._userId,
    Future<Directory> Function()? directory,
  }) : _directory = directory ?? getApplicationSupportDirectory;

  final String _userId;
  final Future<Directory> Function() _directory;
  static final _pending = <String, Future<void>>{};

  Future<T> _access<T>(Future<T> Function(File file) action) async {
    final previous = _pending[_userId] ?? Future<void>.value();
    final operation = previous.then((_) async {
      final directory = await _directory();
      // Das Konto darf keine Pfadbestandteile einschleusen.
      final name = base64Url.encode(utf8.encode(_userId));
      return action(File('${directory.path}/ride-drafts/$name.json'));
    });
    final completed = operation.then<void>((_) {}, onError: (Object _) {});
    _pending[_userId] = completed;
    try {
      return await operation;
    } finally {
      if (identical(_pending[_userId], completed)) {
        _pending.remove(_userId);
      }
    }
  }

  @override
  Future<Ride?> load() => _access((file) async {
    if (!await file.exists()) return null;
    final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    if (json['version'] != 1) {
      throw const FormatException('Unknown draft version');
    }
    final ride = Ride.fromJson(json['ride'] as Map<String, dynamic>);
    if (!ride.distanceMeters.isFinite ||
        ride.distanceMeters < 0 ||
        ride.durationSeconds < 0 ||
        ride.endedAt.isBefore(ride.startedAt) ||
        ride.points.any(
          (point) =>
              !point.latitude.isFinite ||
              !point.longitude.isFinite ||
              point.latitude.abs() > 90 ||
              point.longitude.abs() > 180,
        )) {
      throw const FormatException('Invalid ride draft');
    }
    return ride;
  });

  @override
  Future<void> save(Ride draft) => _access((file) async {
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(
      jsonEncode({'version': 1, 'ride': draft.toJson()}),
      flush: true,
    );
    // Gleicher Ordner: atomarer Austausch auf Android/iOS. Die alte Datei
    // bleibt bei einem Abbruch vor dem Umbenennen weiterhin lesbar.
    await temporary.rename(file.path);
  });

  @override
  Future<void> clear() => _access((file) async {
    final temporary = File('${file.path}.tmp');
    if (await temporary.exists()) await temporary.delete();
    if (await file.exists()) await file.delete();
  });
}
