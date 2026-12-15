import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../models/ride.dart';
import '../services/ride_storage.dart';

class RideHistoryPage extends StatefulWidget {
  const RideHistoryPage({super.key, required this.storage});

  final RideStorage storage;

  @override
  State<RideHistoryPage> createState() => _RideHistoryPageState();
}

class _RideHistoryPageState extends State<RideHistoryPage> {
  late Future<List<Ride>> _rides = widget.storage.load();
  Ride? _selectedRide;

  String _date(BuildContext context, Ride ride) {
    final local = ride.startedAt.toLocal();
    final material = MaterialLocalizations.of(context);
    return '${material.formatShortDate(local)}, '
        '${material.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
  }

  String _summary(Ride ride) {
    final duration = Duration(seconds: ride.durationSeconds);
    final hours = duration.inHours.toString().padLeft(2, '0');
    final minutes = (duration.inMinutes % 60).toString().padLeft(2, '0');
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '${ride.formattedDistance} · $hours:$minutes:$seconds';
  }

  void _closeDetails() => setState(() => _selectedRide = null);

  @override
  Widget build(BuildContext context) {
    final ride = _selectedRide;
    return PopScope(
      canPop: ride == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selectedRide != null) _closeDetails();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(ride == null ? 'Gespeicherte Fahrten' : 'Fahrtdetails'),
          leading: ride == null ? null : BackButton(onPressed: _closeDetails),
        ),
        body: ride == null
            ? FutureBuilder<List<Ride>>(
                future: _rides,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: FilledButton(
                        onPressed: () =>
                            setState(() => _rides = widget.storage.load()),
                        child: const Text('Fahrten erneut laden'),
                      ),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final rides = snapshot.data!;
                  if (rides.isEmpty) {
                    return const Center(
                      child: Text('Keine gespeicherten Fahrten.'),
                    );
                  }
                  return ListView.builder(
                    itemCount: rides.length,
                    itemBuilder: (context, index) {
                      final ride = rides[index];
                      return ListTile(
                        leading: const Icon(Icons.route),
                        title: Text(_date(context, ride)),
                        subtitle: Text(_summary(ride)),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => setState(() => _selectedRide = ride),
                      );
                    },
                  );
                },
              )
            : Column(
                children: [
                  ListTile(
                    title: Text(_date(context, ride)),
                    subtitle: Text(_summary(ride)),
                  ),
                  Expanded(child: _RideTrackMap(ride: ride)),
                ],
              ),
      ),
    );
  }
}

class _RideTrackMap extends StatelessWidget {
  const _RideTrackMap({required this.ride});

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
    final color = Theme.of(context).colorScheme.primary;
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
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'at.sendit.app',
          maxNativeZoom: 19,
        ),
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
        RichAttributionWidget(
          attributions: const [
            TextSourceAttribution('OpenStreetMap-Mitwirkende'),
          ],
        ),
      ],
    );
  }
}
