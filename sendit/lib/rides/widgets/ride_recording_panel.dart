import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/ride_recording_controller.dart';
import 'ride_summary.dart';

/// Bedienfeld zum Starten, Pausieren und Beenden einer Fahrt.
class RideRecordingPanel extends StatefulWidget {
  const RideRecordingPanel({
    super.key,
    required this.controller,
    required this.onShowHistory,
    this.expanded = false,
  });

  final RideRecordingController controller;
  final VoidCallback onShowHistory;
  final bool expanded;

  @override
  State<RideRecordingPanel> createState() => _RideRecordingPanelState();
}

class _RideRecordingPanelState extends State<RideRecordingPanel> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_refresh);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && widget.controller.state == RideRecordingState.recording) {
        setState(() {});
      }
    });
  }

  @override
  void didUpdateWidget(covariant RideRecordingPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_refresh);
      widget.controller.addListener(_refresh);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.controller.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  String _formatDuration(Duration duration) {
    final hours = duration.inHours.toString().padLeft(2, '0');
    final minutes = (duration.inMinutes % 60).toString().padLeft(2, '0');
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }

  Future<void> _stop() async {
    final controller = widget.controller;
    if (controller.isBusy) return;
    final ride = await controller.stop();
    if (!mounted || controller.errorMessage != null) return;
    if (ride == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Keine GPS-Punkte aufgezeichnet. Fahrt wurde verworfen.',
          ),
        ),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => RideSummaryPage(ride: ride)),
    );
  }

  Future<void> _discard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Gesicherte Fahrt verwerfen?'),
        content: const Text('Die GPS-Punkte dieser Fahrt werden gelöscht.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Verwerfen'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) await widget.controller.discard();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final state = controller.state;

    final theme = Theme.of(context);
    final panel = Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: EdgeInsets.all(widget.expanded ? 20 : 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(
                  state == RideRecordingState.recording
                      ? Icons.fiber_manual_record
                      : state == RideRecordingState.paused
                      ? Icons.pause_circle
                      : Icons.route,
                  color: state == RideRecordingState.recording
                      ? Theme.of(context).colorScheme.error
                      : null,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    state == RideRecordingState.recording
                        ? 'Fahrt wird aufgezeichnet'
                        : state == RideRecordingState.paused
                        ? 'Aufzeichnung pausiert'
                        : 'Fahrt aufzeichnen',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                if (!widget.expanded)
                  IconButton(
                    tooltip: 'Gespeicherte Fahrten',
                    onPressed: controller.isStopping
                        ? null
                        : widget.onShowHistory,
                    icon: const Icon(Icons.history),
                  ),
              ],
            ),
            if (widget.expanded) ...[
              const SizedBox(height: 24),
              for (final (label, value, key) in [
                (
                  'Distanz',
                  '${(controller.distanceMeters / 1000).toStringAsFixed(2).replaceAll('.', ',')} km',
                  'ride_distance',
                ),
                (
                  'Fahrzeit',
                  _formatDuration(controller.duration),
                  'ride_duration',
                ),
              ]) ...[
                Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(value, key: Key(key), style: theme.textTheme.displaySmall),
                const SizedBox(height: 18),
              ],
            ] else if (state != RideRecordingState.idle)
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(
                    '${(controller.distanceMeters / 1000).toStringAsFixed(2)} km',
                    key: const Key('ride_distance'),
                  ),
                  Text(
                    _formatDuration(controller.duration),
                    key: const Key('ride_duration'),
                  ),
                ],
              ),
            if (controller.errorMessage != null) ...[
              const SizedBox(height: 8),
              Text(
                controller.errorMessage!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            if (controller.recovered) ...[
              const SizedBox(height: 8),
              const Text(
                'Zwischenstand wiederhergestellt. Du kannst die Fahrt '
                'fortsetzen, speichern oder verwerfen.',
              ),
              TextButton(
                onPressed: controller.isBusy ? null : _discard,
                child: const Text('Fahrt verwerfen'),
              ),
            ],
            if (controller.checkpointError != null) ...[
              const SizedBox(height: 8),
              Text(
                controller.checkpointError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              TextButton(
                onPressed: controller.isBusy
                    ? null
                    : () async {
                        if (controller.needsRestore) {
                          await controller.initialize();
                        } else {
                          await controller.checkpoint();
                        }
                      },
                child: const Text('Erneut versuchen'),
              ),
              if (controller.needsRestore)
                TextButton(
                  onPressed: controller.isBusy ? null : _discard,
                  child: const Text('Zwischenstand verwerfen'),
                ),
            ],
            const SizedBox(height: 8),
            if (state == RideRecordingState.idle)
              FilledButton.tonalIcon(
                key: const Key('start_ride_button'),
                onPressed: controller.isBusy || controller.needsRestore
                    ? null
                    : controller.start,
                icon: const Icon(Icons.play_arrow),
                label: const Text('Aufzeichnung starten'),
              )
            else
              OverflowBar(
                spacing: 8,
                overflowSpacing: 8,
                alignment: MainAxisAlignment.end,
                overflowAlignment: OverflowBarAlignment.end,
                children: [
                  if (state == RideRecordingState.recording)
                    OutlinedButton.icon(
                      key: const Key('pause_ride_button'),
                      onPressed: controller.pause,
                      icon: const Icon(Icons.pause),
                      label: const Text('Pause'),
                    )
                  else
                    OutlinedButton.icon(
                      key: const Key('resume_ride_button'),
                      onPressed: controller.isBusy ? null : controller.resume,
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Fortsetzen'),
                    ),
                  FilledButton.tonalIcon(
                    key: const Key('stop_ride_button'),
                    onPressed: controller.isBusy ? null : _stop,
                    icon: const Icon(Icons.stop),
                    label: Text(
                      controller.isStopping
                          ? 'Speichert …'
                          : controller.recovered
                          ? 'Speichern'
                          : 'Beenden',
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
    if (!widget.expanded) return panel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        panel,
        const SizedBox(height: 18),
        Card(
          child: ListTile(
            leading: const Icon(Icons.history, size: 28),
            title: const Text('Gespeicherte Fahrten'),
            subtitle: const Text('Strecken und Fahrzeiten ansehen'),
            trailing: const Icon(Icons.chevron_right),
            onTap: controller.isStopping ? null : widget.onShowHistory,
          ),
        ),
      ],
    );
  }
}
