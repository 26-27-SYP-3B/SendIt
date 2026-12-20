import 'package:flutter/material.dart';

import '../models/ride.dart';
import '../services/ride_storage.dart';
import 'ride_summary.dart';

class RideHistoryPage extends StatefulWidget {
  const RideHistoryPage({super.key, required this.storage});

  final RideStorage storage;

  @override
  State<RideHistoryPage> createState() => _RideHistoryPageState();
}

class _RideHistoryPageState extends State<RideHistoryPage> {
  late Future<List<Ride>> _rides = widget.storage.load();
  Ride? _selectedRide;

  String _summary(Ride ride) =>
      '${formatRideKilometers(ride)} · '
      '${formatRideDuration(ride.durationSeconds)} · '
      '${formatRideSpeed(ride)}';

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
                        title: Text(formatRideDate(context, ride.startedAt)),
                        subtitle: Text(_summary(ride)),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => setState(() => _selectedRide = ride),
                      );
                    },
                  );
                },
              )
            : RideSummaryView(ride: ride),
      ),
    );
  }
}
