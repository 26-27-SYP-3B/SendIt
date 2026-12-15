import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'find_friends_page.dart';
import 'social_api.dart';
import 'social_controller.dart';
import 'social_widgets.dart';

class FriendsInProfile extends StatelessWidget {
  const FriendsInProfile({super.key, required this.social});

  final SocialController social;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: social,
    builder: (context, _) {
      final overview = social.overview;
      final incoming = overview?.incoming.length ?? 0;
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(),
          Semantics(
            container: true,
            header: true,
            child: Text('Freunde', style: theme.textTheme.titleMedium),
          ),
          const SizedBox(height: 8),
          CupertinoButton(
            color: colors.primaryContainer,
            foregroundColor: colors.onPrimaryContainer,
            borderRadius: BorderRadius.circular(12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            onPressed: () => openSocialPage(
              context,
              social,
              FindFriendsPage(social: social),
            ),
            child: Row(
              children: [
                const Icon(CupertinoIcons.person_add, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Freunde hinzufügen',
                    semanticsLabel: switch (incoming) {
                      0 => 'Freunde hinzufügen',
                      1 => 'Freunde hinzufügen, eine eingegangene Anfrage',
                      _ =>
                        'Freunde hinzufügen, $incoming eingegangene Anfragen',
                    },
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (incoming > 0) ...[
                  const SizedBox(width: 8),
                  ExcludeSemantics(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.primary,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        child: Text(
                          incoming > 99 ? '99+' : '$incoming',
                          style: TextStyle(
                            color: colors.onPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (social.error case final Object error)
            SocialStatus(socialError(error), onRetry: social.refresh)
          else if (overview == null)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CupertinoActivityIndicator()),
            )
          else if (overview.friends.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text('Du hast noch keine Freunde hinzugefügt.'),
            ),
          for (final friendship in overview?.friends.values ?? <Friendship>[])
            _FriendRow(
              key: ValueKey(friendship.id),
              social: social,
              friendship: friendship,
            ),
        ],
      );
    },
  );
}

class _FriendRow extends StatefulWidget {
  const _FriendRow({super.key, required this.social, required this.friendship});

  final SocialController social;
  final Friendship friendship;

  @override
  State<_FriendRow> createState() => _FriendRowState();
}

class _FriendRowState extends State<_FriendRow> {
  bool _busy = false;
  String? _error;

  Future<void> _remove() async {
    final friendship = widget.friendship;
    final social = widget.social;
    final confirm = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('Freundschaft entfernen?'),
        content: Text(
          '${friendship.driver.name} wird aus deiner Freundesliste entfernt.',
        ),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Entfernen'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await social.api.remove(friendship);
    } catch (error) {
      if (mounted) setState(() => _error = socialError(error));
    } finally {
      await social.refresh();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      DriverRow(
        driver: widget.friendship.driver,
        trailing: Tooltip(
          message: '${widget.friendship.driver.name} als Freund entfernen',
          child: CupertinoButton(
            padding: EdgeInsets.zero,
            onPressed: _busy ? null : _remove,
            child: const Icon(CupertinoIcons.person_crop_circle_badge_minus),
          ),
        ),
      ),
      if (_error case final String error) SocialStatus(error),
    ],
  );
}
