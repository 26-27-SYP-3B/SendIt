import 'package:flutter/material.dart';

import '../theme/sendit_theme.dart';
import 'driver_profile.dart';
import 'edit_profile_page.dart';

/// Shows the driver profile with a button that opens [EditProfilePage].
class ProfileCard extends StatelessWidget {
  const ProfileCard({
    super.key,
    required this.profile,
    required this.onSave,
    this.friends,
  });

  final DriverProfile profile;
  final SaveDriverProfile onSave;
  final Widget? friends;

  Future<void> _edit(BuildContext context) async {
    final saved = await Navigator.of(context).push<DriverProfile>(
      MaterialPageRoute(
        builder: (_) => EditProfilePage(initial: profile, onSave: onSave),
      ),
    );
    if (context.mounted && saved != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Profil gespeichert')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scale = dashboardScale(context);

    return Card(
      semanticContainer: false,
      child: Padding(
        padding: EdgeInsets.all(16 + 6 * scale),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              container: true,
              header: true,
              child: Text(
                'Mein Profil',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 19 + 6 * scale,
                ),
              ),
            ),
            const SizedBox(height: SendItSpace.l),
            _ProfileField(label: 'Name', value: profile.name),
            _ProfileField(label: 'Wohnort', value: profile.location),
            _ProfileField(label: 'Kurzbeschreibung', value: profile.bio),
            const SizedBox(height: SendItSpace.s),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  minimumSize: Size(56, 56 + 10 * scale),
                  iconSize: 20 + 6 * scale,
                  padding: EdgeInsets.symmetric(
                    horizontal: 20 + 10 * scale,
                    vertical: 12,
                  ),
                  textStyle: theme.textTheme.labelLarge?.copyWith(
                    fontSize: 17 + 3 * scale,
                  ),
                ),
                onPressed: () => _edit(context),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Profil bearbeiten'),
              ),
            ),
            if (friends case final Widget section) ...[
              const SizedBox(height: SendItSpace.m),
              const Divider(),
              section,
            ],
          ],
        ),
      ),
    );
  }
}

class _ProfileField extends StatelessWidget {
  const _ProfileField({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scale = dashboardScale(context);
    final isEmpty = value.isEmpty;

    return Padding(
      padding: EdgeInsets.only(bottom: 12 + 6 * scale),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              fontSize: 12 + 4 * scale,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            isEmpty ? 'Noch nicht angegeben' : value,
            style: isEmpty
                ? theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 14 + 4 * scale,
                    color: theme.colorScheme.onSurfaceVariant,
                    fontStyle: FontStyle.italic,
                  )
                : theme.textTheme.bodyLarge?.copyWith(fontSize: 16 + 4 * scale),
          ),
        ],
      ),
    );
  }
}
