import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/sendit_theme.dart';
import 'driver_profile.dart';

/// Saves a profile and reports whether saving succeeded.
typedef SaveDriverProfile = Future<bool> Function(DriverProfile profile);

/// Form for editing the driver profile. Pops with the saved profile, or with
/// `null` when editing is cancelled. Nothing is saved on cancel.
class EditProfilePage extends StatefulWidget {
  const EditProfilePage({
    super.key,
    required this.initial,
    required this.onSave,
  });

  final DriverProfile initial;
  final SaveDriverProfile onSave;

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  late final _name = TextEditingController(text: widget.initial.name);
  late final _location = TextEditingController(text: widget.initial.location);
  late final _bio = TextEditingController(text: widget.initial.bio);
  bool _saving = false;
  bool _failed = false;

  @override
  void dispose() {
    _name.dispose();
    _location.dispose();
    _bio.dispose();
    super.dispose();
  }

  void _cancel() => Navigator.of(context).pop();

  Future<void> _save() async {
    final profile = DriverProfile(
      name: _name.text,
      location: _location.text,
      bio: _bio.text,
    ).trimmed();
    setState(() {
      _saving = true;
      _failed = false;
    });
    final bool saved;
    try {
      saved = await widget.onSave(profile);
    } catch (error) {
      debugPrint('Profile save failed: $error');
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
      return;
    }
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop(profile);
    } else {
      setState(() {
        _saving = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Profil bearbeiten'),
          leading: IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Abbrechen',
            onPressed: _saving ? null : _cancel,
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: SendItSpace.maxWidth),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact =
                      constraints.maxHeight < 500 ||
                      MediaQuery.textScalerOf(context).scale(16) > 24;
                  final fields = <Widget>[
                    TextField(
                      key: const Key('profile-name'),
                      controller: _name,
                      enabled: !_saving,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(labelText: 'Name'),
                    ),
                    const SizedBox(height: SendItSpace.l),
                    TextField(
                      key: const Key('profile-location'),
                      controller: _location,
                      enabled: !_saving,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(labelText: 'Wohnort'),
                    ),
                    const SizedBox(height: SendItSpace.l),
                    TextField(
                      key: const Key('profile-bio'),
                      controller: _bio,
                      enabled: !_saving,
                      minLines: 5,
                      maxLines: 6,
                      maxLength: DriverProfile.maxBioLength,
                      maxLengthEnforcement: MaxLengthEnforcement.enforced,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Kurzbeschreibung',
                        hintText: 'Erzähl anderen kurz, wer du bist.',
                        alignLabelWithHint: true,
                      ),
                    ),
                    if (_failed) ...[
                      const SizedBox(height: 8),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          'Das Profil konnte nicht gespeichert werden. '
                          'Bitte versuche es erneut.',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    ],
                    if (!compact) const Spacer(),
                    const SizedBox(height: 24),
                    Builder(
                      builder: (context) {
                        final cancel = OutlinedButton(
                          onPressed: _saving ? null : _cancel,
                          child: const Text('Abbrechen'),
                        );
                        final save = FilledButton(
                          onPressed: _saving ? null : _save,
                          child: _saving
                              ? Semantics(
                                  liveRegion: true,
                                  child: Wrap(
                                    alignment: WrapAlignment.center,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: SendItSpace.s,
                                    children: [
                                      const SizedBox.square(
                                        dimension: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                      const Text('Wird gespeichert…'),
                                    ],
                                  ),
                                )
                              : const Text('Speichern'),
                        );
                        final fontSize = MediaQuery.textScalerOf(context)
                            .scale(15);
                        if (MediaQuery.sizeOf(context).width - 32 <
                            fontSize * 16) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              save,
                              const SizedBox(height: SendItSpace.s),
                              cancel,
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: cancel),
                            const SizedBox(width: SendItSpace.m),
                            Expanded(child: save),
                          ],
                        );
                      },
                    ),
                  ];
                  if (compact) {
                    return ListView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.all(16),
                      children: fields,
                    );
                  }
                  return SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.all(16),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: (constraints.maxHeight - 32).clamp(
                          0.0,
                          double.infinity,
                        ),
                      ),
                      child: IntrinsicHeight(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: fields,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
