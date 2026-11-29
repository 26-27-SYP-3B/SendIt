import 'package:flutter/material.dart';

import '../profile/driver_profile.dart';
import 'privacy_settings.dart';

/// Speichert Einstellungen und meldet, ob das Speichern geklappt hat.
typedef SavePrivacySettings = Future<bool> Function(PrivacySettings settings);

/// Legt fest, wer Profil, Touren und Standort sieht.
///
/// Jede Änderung gilt sofort und wird im Hintergrund gespeichert. Schlägt das
/// Speichern fehl, wird der zuletzt gespeicherte Stand wiederhergestellt.
class PrivacySettingsPage extends StatefulWidget {
  const PrivacySettingsPage({
    super.key,
    required this.initial,
    required this.onSave,
    this.profile = const DriverProfile(),
  });

  final PrivacySettings initial;
  final SavePrivacySettings onSave;

  /// Für die Vorschau „So sehen dich andere“.
  final DriverProfile profile;

  @override
  State<PrivacySettingsPage> createState() => _PrivacySettingsPageState();
}

class _PrivacySettingsPageState extends State<PrivacySettingsPage> {
  late PrivacySettings _current = widget.initial;
  late PrivacySettings _saved = widget.initial;
  PrivacySettings? _pending;
  bool _saving = false;

  Future<void> _apply(PrivacySettings next) async {
    if (next == _current) return;
    setState(() => _current = next);
    _pending = next;
    if (_saving) return;

    _saving = true;
    while (_pending != null) {
      final target = _pending!;
      _pending = null;
      final ok = await widget.onSave(target);
      if (!mounted) return;
      if (ok) {
        _saved = target;
        continue;
      }
      _pending = null;
      setState(() => _current = _saved);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Die Änderung konnte nicht gespeichert werden. '
              'Bitte versuche es erneut.',
            ),
          ),
        );
    }
    _saving = false;
  }

  Future<void> _onConsentChanged(bool on) async {
    if (!on) {
      await _apply(_current.withoutLocationConsent());
      return;
    }
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Standort teilen?'),
        content: const Text(
          'Dein Standort wird zunächst nur für Freunde sichtbar. '
          'Du kannst das jederzeit ändern oder wieder ausschalten.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Zustimmen'),
          ),
        ],
      ),
    );
    if (agreed == true && mounted) {
      await _apply(_current.withLocationConsent());
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = _current;

    return Scaffold(
      appBar: AppBar(title: const Text('Privatsphäre')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _AudienceTile(
              key: const Key('privacy-profile'),
              title: 'Profil',
              icon: Icons.person,
              value: settings.profile,
              onChanged: (v) => _apply(settings.copyWith(profile: v)),
            ),
            _AudienceTile(
              key: const Key('privacy-tours'),
              title: 'Touren',
              icon: Icons.route,
              value: settings.tours,
              onChanged: (v) => _apply(settings.copyWith(tours: v)),
            ),
            const Divider(height: 32),
            SwitchListTile(
              key: const Key('privacy-location-consent'),
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.location_on),
              title: const Text('Standort teilen'),
              subtitle: const Text(
                'Dein Standort wird nur mit deiner ausdrücklichen '
                'Zustimmung geteilt.',
              ),
              value: settings.locationConsent,
              onChanged: _onConsentChanged,
            ),
            if (settings.locationConsent)
              _AudienceTile(
                key: const Key('privacy-location'),
                title: 'Standort sichtbar für',
                icon: Icons.visibility,
                value: settings.location,
                onChanged: (v) => _apply(settings.copyWith(location: v)),
              ),
            const Divider(height: 32),
            _Preview(settings: settings, profile: widget.profile),
          ],
        ),
      ),
    );
  }
}

class _AudienceTile extends StatelessWidget {
  const _AudienceTile({
    super.key,
    required this.title,
    required this.icon,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final IconData icon;
  final Audience value;
  final ValueChanged<Audience> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon),
              const SizedBox(width: 12),
              Text(title, style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<Audience>(
              showSelectedIcon: false,
              segments: [
                for (final v in Audience.values)
                  ButtonSegment(value: v, label: Text(v.label)),
              ],
              selected: {value},
              onSelectionChanged: (s) => onChanged(s.first),
            ),
          ),
        ],
      ),
    );
  }
}

/// Zeigt, was Fremde und Freunde sehen. Nutzt dieselben Filter wie alle
/// anderen Stellen, an denen Daten geteilt werden.
class _Preview extends StatelessWidget {
  const _Preview({required this.settings, required this.profile});

  final PrivacySettings settings;
  final DriverProfile profile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('So sehen dich andere', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final (label, viewer) in const [
          ('Fremde', Viewer.stranger),
          ('Freunde', Viewer.friend),
        ])
          Card(
            key: Key('privacy-preview-${viewer.name}'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: theme.textTheme.labelLarge),
                  const SizedBox(height: 4),
                  _row('Profil', switch (settings.visibleProfile(
                    profile,
                    viewer,
                  )) {
                    null => null,
                    final p => p.name.isEmpty ? 'sichtbar' : p.name,
                  }),
                  _row(
                    'Touren',
                    settings.canSeeTours(viewer) ? 'sichtbar' : null,
                  ),
                  _row(
                    'Standort',
                    settings.canSeeLocation(viewer) ? 'wird geteilt' : null,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _row(String label, String? value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Icon(value == null ? Icons.visibility_off : Icons.visibility, size: 18),
        const SizedBox(width: 8),
        Text('$label: ${value ?? 'verborgen'}'),
      ],
    ),
  );
}
