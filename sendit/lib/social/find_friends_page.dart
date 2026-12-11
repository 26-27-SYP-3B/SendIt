import 'dart:async';

import 'package:flutter/cupertino.dart';

import 'social_api.dart';
import 'social_controller.dart';
import 'social_widgets.dart';

class FindFriendsPage extends StatefulWidget {
  const FindFriendsPage({super.key, required this.social});

  final SocialController social;

  @override
  State<FindFriendsPage> createState() => _FindFriendsPageState();
}

class _FindFriendsPageState extends State<FindFriendsPage> {
  final _query = TextEditingController();
  final _searchFocus = FocusNode();
  final _busy = <String>{};

  Timer? _debounce;
  int _revision = 0;
  String _term = '';
  List<Driver>? _drivers;
  String? _searchError;
  String? _actionError;

  void _search(String value, {bool immediate = false}) {
    _debounce?.cancel();
    final revision = ++_revision;
    final term = value.trim();
    setState(() {
      _term = term;
      _drivers = null;
      _searchError = term.runes.length > 120
          ? 'Gib höchstens 120 Zeichen ein.'
          : null;
    });
    if (_searchError != null || term.isEmpty) return;
    if (immediate) {
      unawaited(_loadDrivers(term, revision));
    } else {
      _debounce = Timer(
        const Duration(milliseconds: 250),
        () => unawaited(_loadDrivers(term, revision)),
      );
    }
  }

  Future<void> _loadDrivers(String term, int revision) async {
    try {
      final drivers = await widget.social.api.findDrivers(term);
      if (mounted && revision == _revision) {
        setState(() => _drivers = drivers);
      }
    } catch (error) {
      if (mounted && revision == _revision) {
        setState(() => _searchError = socialError(error));
      }
    }
  }

  Future<void> _run(Driver driver, Future<void> Function() action) async {
    final social = widget.social;
    setState(() {
      _busy.add(driver.id);
      _actionError = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _actionError = socialError(error));
    } finally {
      await social.refresh();
      if (mounted) setState(() => _busy.remove(driver.id));
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchFocus.dispose();
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.systemGroupedBackground,
      navigationBar: const CupertinoNavigationBar(
        middle: Text('Freunde hinzufügen', overflow: TextOverflow.ellipsis),
        previousPageTitle: 'Profil',
        backgroundColor: CupertinoColors.systemGroupedBackground,
        automaticBackgroundVisibility: false,
        border: null,
        transitionBetweenRoutes: false,
      ),
      child: DefaultTextStyle(
        style: CupertinoTheme.of(context).textTheme.textStyle,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: _searchField(context),
                  ),
                  Expanded(
                    child: ListenableBuilder(
                      listenable: widget.social,
                      builder: (context, _) => _driverList(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _searchField(BuildContext context) {
    final labelColor = socialSecondaryLabel(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: CupertinoColors.tertiarySystemFill.resolveFrom(context),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: CupertinoSearchTextField(
              controller: _query,
              focusNode: _searchFocus,
              placeholder: 'Nach Namen suchen',
              placeholderStyle: TextStyle(color: labelColor),
              itemColor: labelColor,
              backgroundColor: const Color(0x00000000),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
              prefixInsets: const EdgeInsetsDirectional.only(start: 12),
              suffixMode: OverlayVisibilityMode.never,
              autocorrect: false,
              onChanged: _search,
              onSubmitted: (value) {
                if (_debounce?.isActive == true) {
                  _search(value, immediate: true);
                }
              },
            ),
          ),
          if (_query.text.isNotEmpty)
            CupertinoButton(
              minimumSize: const Size(44, 44),
              padding: EdgeInsets.zero,
              onPressed: () {
                _query.clear();
                _search('');
                _searchFocus.requestFocus();
              },
              child: Icon(
                CupertinoIcons.xmark_circle_fill,
                size: 19,
                color: labelColor,
                semanticLabel: 'Suche löschen',
              ),
            ),
        ],
      ),
    );
  }

  Widget _driverList() {
    final social = widget.social;
    final overview = social.overview;
    final searching = _term.isNotEmpty;
    final visibleDrivers = searching ? _drivers : overview?.discoverable;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        if (_actionError case final error?) SocialStatus(error),
        if (social.error case final error?)
          SocialStatus(socialError(error), onRetry: social.refresh),
        if (overview == null) ...[
          if (social.error == null) const _Loading('Anfragen werden geladen'),
        ] else ...[
          if (!searching && overview.incoming.isNotEmpty)
            _section(
              'Eingegangene Anfragen',
              overview.incoming.values.map((friendship) => friendship.driver),
              overview,
            ),
          if (!searching && overview.outgoing.isNotEmpty)
            _section(
              'Gesendete Anfragen',
              overview.outgoing.values.map((friendship) => friendship.driver),
              overview,
            ),
          if (_searchError case final error?)
            SocialStatus(
              error,
              onRetry: _term.runes.length > 120
                  ? null
                  : () => _search(_query.text, immediate: true),
            )
          else if (visibleDrivers == null)
            const _Loading('Suche läuft')
          else if (visibleDrivers.isEmpty)
            SocialStatus(
              searching
                  ? 'Keine Fahrer für „$_term“ gefunden.'
                  : 'Keine weiteren Fahrer verfügbar.',
            )
          else
            _section(
              searching ? 'Suchergebnisse' : 'Fahrer entdecken',
              visibleDrivers,
              overview,
            ),
        ],
      ],
    );
  }

  Widget _section(
    String title,
    Iterable<Driver> drivers,
    SocialOverview overview,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: CupertinoListSection.insetGrouped(
        margin: EdgeInsets.zero,
        dividerMargin: 14,
        additionalDividerMargin: 50,
        header: Semantics(container: true, header: true, child: Text(title)),
        children: [
          for (final driver in drivers)
            DriverRow(
              key: ValueKey(driver.id),
              driver: driver,
              trailing: _action(driver, overview),
            ),
        ],
      ),
    );
  }

  Widget _action(Driver driver, SocialOverview overview) {
    final api = widget.social.api;
    final busy = _busy.contains(driver.id);
    return switch (overview.relationship(driver.id)) {
      FriendshipStatus.available => FriendAction(
        label: 'Hinzufügen',
        semanticsLabel: 'Freundschaftsanfrage an ${driver.name} senden',
        primary: true,
        onPressed: busy
            ? null
            : () => _run(driver, () => api.request(driver.id)),
      ),
      FriendshipStatus.incoming => _responseActions(
        overview.incoming[driver.id]!,
      ),
      FriendshipStatus.outgoing => Wrap(
        children: [
          _RelationshipLabel(
            'Anfrage gesendet',
            semanticsLabel: 'Anfrage an ${driver.name} gesendet',
          ),
          FriendAction(
            label: 'Zurückziehen',
            semanticsLabel: 'Anfrage an ${driver.name} zurückziehen',
            onPressed: busy
                ? null
                : () => _run(
                    driver,
                    () => api.remove(overview.outgoing[driver.id]!),
                  ),
          ),
        ],
      ),
      FriendshipStatus.friends => _RelationshipLabel(
        'Befreundet',
        semanticsLabel: 'Mit ${driver.name} befreundet',
      ),
    };
  }

  Widget _responseActions(Friendship friendship) {
    final driver = friendship.driver;
    final api = widget.social.api;
    final busy = _busy.contains(driver.id);
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        FriendAction(
          label: 'Annehmen',
          semanticsLabel: 'Anfrage von ${driver.name} annehmen',
          primary: true,
          onPressed: busy
              ? null
              : () => _run(driver, () => api.respond(friendship, accept: true)),
        ),
        FriendAction(
          label: 'Ablehnen',
          semanticsLabel: 'Anfrage von ${driver.name} ablehnen',
          onPressed: busy
              ? null
              : () =>
                    _run(driver, () => api.respond(friendship, accept: false)),
        ),
      ],
    );
  }
}

class _RelationshipLabel extends StatelessWidget {
  const _RelationshipLabel(this.label, {required this.semanticsLabel});

  final String label;
  final String semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      liveRegion: true,
      child: Text(
        label,
        semanticsLabel: semanticsLabel,
        style: TextStyle(color: socialSecondaryLabel(context), fontSize: 15),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Semantics(
        label: label,
        child: const Center(child: CupertinoActivityIndicator()),
      ),
    );
  }
}
