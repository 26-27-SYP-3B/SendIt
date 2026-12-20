import 'package:latlong2/latlong.dart';

/// Ein einzelner GPS-Punkt einer aufgezeichneten Fahrt.
class RideTrackPoint {
  const RideTrackPoint({
    required this.latitude,
    required this.longitude,
    required this.timestamp,
    this.altitude,
    this.startsSegment = false,
  });

  final double latitude;
  final double longitude;
  final DateTime timestamp;

  /// Höhe über dem Meer in Metern, falls das GPS sie liefert.
  final double? altitude;
  final bool startsSegment;

  LatLng get position => LatLng(latitude, longitude);

  Map<String, dynamic> toJson() => {
    'latitude': latitude,
    'longitude': longitude,
    'timestamp': timestamp.toIso8601String(),
    if (altitude != null) 'altitude': altitude,
    if (startsSegment) 'startsSegment': true,
  };

  factory RideTrackPoint.fromJson(Map<String, dynamic> json) => RideTrackPoint(
    latitude: (json['latitude'] as num).toDouble(),
    longitude: (json['longitude'] as num).toDouble(),
    timestamp: DateTime.parse(json['timestamp'] as String),
    altitude: (json['altitude'] as num?)?.toDouble(),
    startsSegment: json['startsSegment'] == true,
  );
}

/// Eine abgeschlossene GPS-Fahrt.
class Ride {
  const Ride({
    required this.id,
    required this.startedAt,
    required this.endedAt,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.points,
  });

  final String id;
  final DateTime startedAt;
  final DateTime endedAt;
  final double distanceMeters;
  final int durationSeconds;
  final List<RideTrackPoint> points;

  List<List<LatLng>> get segments {
    final segments = <List<LatLng>>[];
    for (final point in points) {
      if (segments.isEmpty || point.startsSegment) segments.add([]);
      segments.last.add(point.position);
    }
    return segments;
  }

  /// Durchschnittsgeschwindigkeit über die reine Fahrzeit ohne Pausen.
  double get averageSpeedKmh =>
      durationSeconds <= 0 ? 0 : distanceMeters / durationSeconds * 3.6;

  /// Bergauf gefahrene Höhenmeter oder `null`, wenn keine Höhe vorliegt.
  ///
  /// GPS-Höhen schwanken um einige Meter. Ein Anstieg zählt deshalb erst,
  /// wenn er [_elevationThreshold] überschreitet, damit Rauschen auf flacher
  /// Strecke nicht zu Höhenmetern aufsummiert wird.
  double? get elevationGainMeters {
    var hasAltitude = false;
    var gain = 0.0;
    double? reference;
    for (final point in points) {
      final altitude = point.altitude;
      if (point.startsSegment) reference = null;
      if (altitude == null || !altitude.isFinite) continue;
      hasAltitude = true;
      if (reference == null || altitude < reference) {
        reference = altitude;
      } else if (altitude - reference >= _elevationThreshold) {
        gain += altitude - reference;
        reference = altitude;
      }
    }
    return hasAltitude ? gain : null;
  }

  static const _elevationThreshold = 3.0;

  String get formattedDistance {
    if (distanceMeters < 1000) {
      return '${distanceMeters.round()} m';
    }
    return '${(distanceMeters / 1000).toStringAsFixed(2)} km';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'startedAt': startedAt.toIso8601String(),
    'endedAt': endedAt.toIso8601String(),
    'distanceMeters': distanceMeters,
    'durationSeconds': durationSeconds,
    'points': points.map((point) => point.toJson()).toList(),
  };

  factory Ride.fromJson(Map<String, dynamic> json) => Ride(
    id: json['id'] as String,
    startedAt: DateTime.parse(json['startedAt'] as String),
    endedAt: DateTime.parse(json['endedAt'] as String),
    distanceMeters: (json['distanceMeters'] as num).toDouble(),
    durationSeconds: json['durationSeconds'] as int,
    points: (json['points'] as List<dynamic>)
        .map((point) => RideTrackPoint.fromJson(point as Map<String, dynamic>))
        .toList(),
  );
}
