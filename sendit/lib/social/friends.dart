import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'chat.dart';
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
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(),
          Text('Freunde', style: Theme.of(context).textTheme.titleMedium),
          if (social.error case final Object error)
            SocialStatus(socialError(error), onRetry: social.refresh)
          else if (overview == null)
            const Center(child: CircularProgressIndicator.adaptive())
          else if (overview.friends.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Du hast noch keine Freunde hinzugefügt.'),
            ),
          for (final friend in overview?.friends ?? <Conversation>[])
            _FriendRow(
              key: ValueKey(friend.driver.id),
              social: social,
              driver: friend.driver,
            ),
          OutlinedButton.icon(
            onPressed: () => openSocialPage(
              context,
              social,
              FindFriendsPage(social: social),
            ),
            icon: const Icon(CupertinoIcons.person_add),
            label: Text(
              (overview?.incoming.length ?? 0) > 0
                  ? 'Fahrer finden und Anfragen (${overview!.incoming.length})'
                  : 'Fahrer finden und Anfragen',
            ),
          ),
        ],
      );
    },
  );
}

class _FriendRow extends StatefulWidget {
  const _FriendRow({super.key, required this.social, required this.driver});

  final SocialController social;
  final Driver driver;

  @override
  State<_FriendRow> createState() => _FriendRowState();
}

class _FriendRowState extends State<_FriendRow> {
  bool _busy = false;
  String? _error;

  Future<void> _remove() async {
    final driver = widget.driver;
    final confirm = usesCupertino(context)
        ? await showCupertinoDialog<bool>(
            context: context,
            builder: (context) => CupertinoAlertDialog(
              title: Text('${driver.name} entfernen?'),
              content: const Text(
                'Der gemeinsame Chat ist danach nicht mehr verfügbar.',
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
          )
        : await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: Text('${driver.name} entfernen?'),
              content: const Text(
                'Der gemeinsame Chat ist danach nicht mehr verfügbar.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Abbrechen'),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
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
      await widget.social.api.remove(driver.id);
      if (mounted) await widget.social.refresh();
    } catch (error) {
      if (mounted) setState(() => _error = socialError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(widget.driver.name),
        subtitle: const Text('Chat öffnen'),
        onTap: () => openChat(context, widget.social, widget.driver),
        trailing: IconButton(
          tooltip: '${widget.driver.name} als Freund entfernen',
          onPressed: _busy ? null : _remove,
          icon: const Icon(CupertinoIcons.person_crop_circle_badge_minus),
        ),
      ),
      if (_error case final String error) SocialStatus(error),
    ],
  );
}

class FindFriendsPage extends StatefulWidget {
  const FindFriendsPage({super.key, required this.social});

  final SocialController social;

  @override
  State<FindFriendsPage> createState() => _FindFriendsPageState();
}

class _FindFriendsPageState extends State<FindFriendsPage> {
  final _query = TextEditingController();
  final _busy = <String>{};
  Timer? _debounce;
  int _searchVersion = 0;
  bool _searching = false;
  List<Driver> _results = const [];
  String? _searchError;
  String? _actionError;

  void _scheduleSearch(String value) {
    _debounce?.cancel();
    final version = ++_searchVersion;
    final text = value.trim();
    setState(() {
      _results = const [];
      _searchError = null;
      _searching = text.isNotEmpty;
    });
    if (text.isEmpty) return;
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      try {
        final results = await widget.social.api.search(text);
        if (!mounted || version != _searchVersion) return;
        setState(() => _results = results);
      } catch (error) {
        if (!mounted || version != _searchVersion) return;
        setState(() => _searchError = socialError(error));
      } finally {
        if (mounted && version == _searchVersion) {
          setState(() => _searching = false);
        }
      }
    });
  }

  Future<void> _run(Driver driver, Future<void> Function() action) async {
    setState(() {
      _busy.add(driver.id);
      _actionError = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _actionError = socialError(error));
    } finally {
      if (mounted) await widget.social.refresh();
      if (mounted) setState(() => _busy.remove(driver.id));
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final social = widget.social;
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: socialAppBar(context, 'Freundschaften'),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: social,
          builder: (context, _) {
            final overview = social.overview;
            return ListView(
              padding: const EdgeInsets.all(16),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: CupertinoSearchTextField(
                    controller: _query,
                    placeholder: 'Nach Fahrernamen suchen',
                    prefixInsets: const EdgeInsetsDirectional.only(start: 12),
                    suffixInsets: const EdgeInsetsDirectional.only(end: 12),
                    style: textTheme.bodyLarge,
                    onChanged: _scheduleSearch,
                  ),
                ),
                if (_actionError case final String error) SocialStatus(error),
                if (social.error case final Object error)
                  SocialStatus(socialError(error), onRetry: social.refresh),
                if (_query.text.trim().isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text('Suchergebnisse', style: textTheme.titleMedium),
                  if (_searching)
                    const Center(child: CircularProgressIndicator.adaptive())
                  else if (_searchError case final String error)
                    SocialStatus(
                      error,
                      onRetry: () => _scheduleSearch(_query.text),
                    )
                  else if (_results.isEmpty)
                    const SocialStatus('Keine Fahrer gefunden.'),
                  for (final driver in _results)
                    _searchResult(driver, overview),
                ],
                const SizedBox(height: 24),
                Text('Eingegangene Anfragen', style: textTheme.titleMedium),
                if (overview == null && social.error == null)
                  const Center(child: CircularProgressIndicator.adaptive())
                else if (overview?.incoming.isEmpty == true)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text('Keine eingegangenen Anfragen.'),
                  ),
                for (final driver in overview?.incoming ?? <Driver>[])
                  _incoming(driver),
                if (overview?.outgoing.isNotEmpty == true) ...[
                  const SizedBox(height: 24),
                  Text('Gesendete Anfragen', style: textTheme.titleMedium),
                  for (final driver in overview!.outgoing)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(driver.name),
                      subtitle: const Text('Ausstehend'),
                      trailing: TextButton(
                        onPressed: _busy.contains(driver.id)
                            ? null
                            : () => _run(
                                driver,
                                () => widget.social.api.remove(driver.id),
                              ),
                        child: Text(
                          'Zurückziehen',
                          semanticsLabel:
                              'Anfrage an ${driver.name} zurückziehen',
                        ),
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _searchResult(Driver driver, SocialOverview? overview) {
    final status = switch (overview?.relationship(driver.id)) {
      'friends' => 'Bereits befreundet',
      'outgoing' => 'Anfrage gesendet',
      'incoming' => 'Anfrage erhalten',
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(driver.name, style: Theme.of(context).textTheme.titleSmall),
        if (status != null)
          Text(status)
        else
          FilledButton.tonal(
            onPressed: _busy.contains(driver.id) || overview == null
                ? null
                : () =>
                      _run(driver, () => widget.social.api.request(driver.id)),
            child: Text('Anfrage an ${driver.name} senden'),
          ),
        const Divider(),
      ],
    );
  }

  Widget _incoming(Driver driver) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 8),
      Text(driver.name, style: Theme.of(context).textTheme.titleSmall),
      Wrap(
        spacing: 8,
        children: [
          FilledButton.tonal(
            onPressed: _busy.contains(driver.id)
                ? null
                : () => _run(
                    driver,
                    () => widget.social.api.respond(driver.id, accept: true),
                  ),
            child: Text(
              'Annehmen',
              semanticsLabel: 'Anfrage von ${driver.name} annehmen',
            ),
          ),
          TextButton(
            onPressed: _busy.contains(driver.id)
                ? null
                : () => _run(
                    driver,
                    () => widget.social.api.respond(driver.id, accept: false),
                  ),
            child: Text(
              'Ablehnen',
              semanticsLabel: 'Anfrage von ${driver.name} ablehnen',
            ),
          ),
        ],
      ),
      const Divider(),
    ],
  );
}
