import 'package:flutter/material.dart';

import '../controllers/ride_recording_controller.dart';

enum _RideDecision { save, discard }

/// Gemeinsamer Schutz für Abmelden und Kontowechsel, auch im Clerk-Menü.
class RideSessionGuard {
  RideSessionGuard(this.controller);

  final RideRecordingController controller;
  bool _isChangingSession = false;

  Future<void> run(BuildContext context, Future<void> Function() action) async {
    if (_isChangingSession) return;
    _isChangingSession = true;
    try {
      await controller.initialize();
      if (!context.mounted) return;
      if (controller.needsRestore) {
        _showError(context, controller.checkpointError!);
        return;
      }
      if (controller.isBusy) {
        _showError(context, 'Bitte warte, bis die Aufzeichnung bereit ist.');
        return;
      }

      if (controller.state != RideRecordingState.idle) {
        final decision = await showDialog<_RideDecision>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Fahrt noch nicht gespeichert'),
            content: Text(
              controller.points.isEmpty
                  ? 'Es wurden noch keine GPS-Punkte erfasst. Möchtest du '
                        'die Fahrt verwerfen oder angemeldet bleiben?'
                  : 'Speichere oder verwirf deine Fahrt, bevor du dich '
                        'abmeldest oder das Konto wechselst.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Abbrechen'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, _RideDecision.discard),
                child: const Text('Verwerfen'),
              ),
              if (controller.points.isNotEmpty)
                FilledButton(
                  onPressed: () => Navigator.pop(context, _RideDecision.save),
                  child: const Text('Speichern'),
                ),
            ],
          ),
        );
        if (!context.mounted || decision == null) return;

        if (decision == _RideDecision.save) {
          await controller.stop();
        } else {
          await controller.discard();
        }
        if (!context.mounted) return;
        if (controller.isBusy || controller.state != RideRecordingState.idle) {
          _showError(
            context,
            controller.errorMessage ?? 'Die Fahrt konnte nicht beendet werden.',
          );
          return;
        }
      }

      if (context.mounted) await controller.changeSession(action);
    } finally {
      _isChangingSession = false;
    }
  }

  void _showError(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
