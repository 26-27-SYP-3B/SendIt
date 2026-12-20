import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../map/widgets/map_tiles.dart';
import '../../theme/sendit_theme.dart';
import '../models/ride.dart';

String formatRideDate(BuildContext context, DateTime date) {
  final local = date.toLocal();
  final material = MaterialLocalizations.of(context);
  return '${material.formatShortDate(local)}, '
      '${material.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
}

String formatRideDuration(int seconds) {
  final duration = Duration(seconds: seconds);
  final hours = duration.inHours.toString().padLeft(2, '0');
  final minutes = (duration.inMinutes % 60).toString().padLeft(2, '0');
  final rest = (duration.inSeconds % 60).toString().padLeft(2, '0');
  return '$hours:$minutes:$rest';
}

String _decimal(double value, int digits) =>
    value.toStringAsFixed(digits).replaceAll('.', ',');

String formatRideKilometers(Ride ride) =>
    '${_decimal(ride.distanceMeters / 1000, 2)} km';

String formatRideSpeed(Ride ride) =>
    '${_decimal(ride.averageSpeedKmh, 1)} km/h';

String formatRideElevation(Ride ride) {
  final gain = ride.elevationGainMeters;
  return gain == null ? '–' : '${gain.round()} m';
}

/// Eigene Seite, die direkt nach dem Beenden einer Fahrt erscheint.
class RideSummaryPage extends StatelessWidget {
  const RideSummaryPage({super.key, required this.ride});

  final Ride ride;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Fahrtzusammenfassung')),
      body: RideSummaryView(ride: ride),
    );
  }
}

/// Route auf der Karte und die Kennzahlen einer abgeschlossenen Fahrt.
class RideSummaryView extends StatelessWidget {
  const RideSummaryView({super.key, required this.ride});

  final Ride ride;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final elevationMissing = ride.elevationGainMeters == null;
    final stats = [
      ('Kilometer', formatRideKilometers(ride), 'summary_distance'),
      ('Dauer', formatRideDuration(ride.durationSeconds), 'summary_duration'),
      ('Ø Geschwindigkeit', formatRideSpeed(ride), 'summary_speed'),
      ('Höhenmeter', formatRideElevation(ride), 'summary_elevation'),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final mapHeight = (constraints.maxHeight * 0.45).clamp(220.0, 420.0);
        return ListView(
          padding: const EdgeInsets.only(bottom: SendItSpace.xl),
          children: [
            SizedBox(
              height: mapHeight,
              child: RideTrackMap(ride: ride),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                SendItSpace.l,
                SendItSpace.l,
                SendItSpace.l,
                SendItSpace.s,
              ),
              child: Text(
                formatRideDate(context, ride.startedAt),
                style: theme.textTheme.titleMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: SendItSpace.l),
              child: Column(
                children: [
                  for (var row = 0; row < stats.length; row += 2) ...[
                    if (row > 0) const SizedBox(height: SendItSpace.m),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final (i, stat)
                              in stats.sublist(row, row + 2).indexed) ...[
                            if (i > 0) const SizedBox(width: SendItSpace.m),
                            Expanded(
                              child: _StatTile(
                                label: stat.$1,
                                value: stat.$2,
                                valueKey: Key(stat.$3),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (elevationMissing)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  SendItSpace.l,
                  SendItSpace.m,
                  SendItSpace.l,
                  0,
                ),
                child: Text(
                  'Für diese Fahrt liegen keine Höhendaten vor.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.valueKey,
  });

  final String label;
  final String value;
  final Key valueKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      label: '$label: $value',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(SendItSpace.l),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(SendItSpace.m),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: SendItSpace.xs),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                key: valueKey,
                style: theme.textTheme.displaySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Zeigt die aufgezeichneten GPS-Abschnitte einer Fahrt auf der Karte.
class RideTrackMap extends StatelessWidget {
  const RideTrackMap({super.key, required this.ride});

  final Ride ride;

  @override
  Widget build(BuildContext context) {
    if (ride.points.isEmpty) {
      return const Center(
        child: Text('Für diese Fahrt gibt es keine GPS-Punkte.'),
      );
    }
    final coordinates = ride.points.map((point) => point.position).toList();
    final segments = ride.segments;
    // Fahrbahnblau ist laut Designkonzept für Routen auf der Karte reserviert.
    final color = Theme.of(context).colorScheme.tertiary;
    return FlutterMap(
      options: MapOptions(
        initialCenter: coordinates.first,
        initialZoom: 16,
        initialCameraFit: coordinates.any((point) => point != coordinates.first)
            ? CameraFit.coordinates(
                coordinates: coordinates,
                padding: const EdgeInsets.all(40),
                maxZoom: 17,
              )
            : null,
        maxZoom: 19,
      ),
      children: [
        openStreetMapTiles(),
        PolylineLayer(
          polylines: [
            for (final segment in segments)
              if (segment.length > 1)
                Polyline(points: segment, strokeWidth: 5, color: color),
          ],
        ),
        CircleLayer(
          circles: [
            for (final segment in segments)
              if (segment.length == 1)
                CircleMarker(point: segment.single, radius: 5, color: color),
          ],
        ),
        openStreetMapAttribution(),
      ],
    );
  }
}
