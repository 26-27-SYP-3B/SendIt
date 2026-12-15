import 'dart:async';
import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'social_api.dart';
import 'social_controller.dart';
import 'social_widgets.dart';

const _chatAccent = Color(0xFF5045BF);

Future<void> openChat(
  BuildContext context,
  SocialController social,
  Driver driver,
) => openSocialPage(context, social, ChatPage(social: social, driver: driver));

class ChatList extends StatelessWidget {
  const ChatList({super.key, required this.social});

  final SocialController social;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: social,
    builder: (context, _) {
      final overview = social.overview;
      final error = social.error;
      if (overview == null) {
        return Center(
          child: error == null
              ? const CircularProgressIndicator.adaptive()
              : SocialStatus(socialError(error), onRetry: social.refresh),
        );
      }

      final friends = [...overview.conversations]
        ..sort((a, b) {
          final recent = (b.lastSentAt ?? 0).compareTo(a.lastSentAt ?? 0);
          return recent != 0 ? recent : a.driver.name.compareTo(b.driver.name);
        });
      return RefreshIndicator.adaptive(
        onRefresh: social.refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            if (!social.isLive)
              const SocialStatus('Verbindung wird wiederhergestellt …'),
            if (error != null)
              SocialStatus(socialError(error), onRetry: social.refresh),
            if (friends.isEmpty)
              const SocialStatus(
                'Deine Einzelchats erscheinen hier, sobald du Freunde hinzugefügt hast.',
              ),
            for (final chat in friends)
              ListTile(
                minTileHeight: 52,
                leading: const Icon(CupertinoIcons.chat_bubble),
                title: Text(
                  chat.driver.name,
                  style: chat.unread > 0
                      ? const TextStyle(fontWeight: FontWeight.bold)
                      : null,
                ),
                subtitle: Text(
                  chat.latest ?? 'Chat starten',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: UnreadBadge(count: chat.unread),
                onTap: () => openChat(context, social, chat.driver),
              ),
          ],
        ),
      );
    },
  );
}

class ChatPage extends StatefulWidget {
  const ChatPage({super.key, required this.social, required this.driver});

  final SocialController social;
  final Driver driver;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> with WidgetsBindingObserver {
  final _draft = TextEditingController();
  final _scroll = ScrollController();
  final _messages = <ChatMessage>[];
  late final StreamSubscription<void> _events;
  bool _loading = true;
  bool _refreshing = false;
  bool _reload = false;
  bool _sending = false;
  bool _reading = false;
  bool _blocked = false;
  int _readThrough = 0;
  Object? _loadError;
  String? _actionError;
  String? _retryText;
  String? _retryId;

  SocialApi get _api => widget.social.api;
  String get _peer => widget.driver.id;
  bool get _atLatest => !_scroll.hasClients || _scroll.offset < 32;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _events = widget.social.changes.listen((_) => _refresh());
    _scroll.addListener(_markReadIfVisible);
    unawaited(_refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_refresh());
  }

  Future<void> _refresh() async {
    _reload = true;
    if (_refreshing) return;
    _refreshing = true;
    try {
      while (_reload && mounted) {
        _reload = false;
        try {
          final after = _messages.isEmpty ? 0 : _messages.last.id;
          final messages = await _api.messages(_peer, after: after);
          if (!mounted) return;
          setState(() {
            _messages.addAll(messages);
            _loading = false;
            _blocked = false;
            _loadError = null;
          });
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _markReadIfVisible(),
          );
        } catch (error) {
          if (!mounted) return;
          setState(() {
            _loading = false;
            _loadError = error;
            if (error is SocialException && error.code == 'not_friends') {
              _blocked = true;
              _messages.clear();
            }
          });
        }
      }
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _markReadIfVisible() async {
    if (!mounted ||
        _reading ||
        !_atLatest ||
        _messages.isEmpty ||
        ModalRoute.of(context)?.isCurrent != true ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }

    final through = _messages.last.id;
    if (through <= _readThrough) return;
    _reading = true;
    try {
      await _api.markRead(_peer, through);
      _readThrough = through;
    } catch (_) {
      // A stream reconnect or the next refresh will retry the read marker.
      return;
    } finally {
      _reading = false;
    }
    if (mounted && _messages.isNotEmpty && _messages.last.id > through) {
      unawaited(_markReadIfVisible());
    }
  }

  Future<void> _send() async {
    final text = _draft.text.trim();
    if (_sending || _blocked || text.isEmpty || text.runes.length > 2000) {
      return;
    }

    if (_retryText != text) {
      final random = Random.secure();
      _retryId = List.generate(
        16,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      _retryText = text;
    }
    setState(() {
      _sending = true;
      _actionError = null;
    });
    try {
      await _api.send(_peer, text, _retryId!);
      if (!mounted) return;
      if (_draft.text.trim() == text) _draft.clear();
      _retryText = null;
      if (_scroll.hasClients) _scroll.jumpTo(0);
      await _refresh();
    } catch (error) {
      if (mounted) setState(() => _actionError = socialError(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_events.cancel());
    _draft.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.driver.name;
    final surface = CupertinoColors.systemBackground.resolveFrom(context);
    final title = _ChatTitle(name: name);
    return Scaffold(
      backgroundColor: surface,
      appBar: usesCupertino(context)
          ? CupertinoNavigationBar(
              transitionBetweenRoutes: false,
              backgroundColor: surface,
              middle: title,
            )
          : AppBar(
              backgroundColor: surface,
              scrolledUnderElevation: 0,
              title: title,
            ),
      body: SafeArea(
        child: Column(
          children: [
            ListenableBuilder(
              listenable: widget.social,
              builder: (context, _) => widget.social.isLive || _blocked
                  ? const SizedBox.shrink()
                  : const SocialStatus('Verbindung wird wiederhergestellt …'),
            ),
            Expanded(child: _history()),
            if (!_loading && !_blocked) _composer(),
          ],
        ),
      ),
    );
  }

  Widget _history() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator.adaptive());
    }
    if (_messages.isEmpty && _loadError == null) {
      return const Center(child: SocialStatus('Schreib die erste Nachricht.'));
    }
    if (_messages.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          child: SocialStatus(socialError(_loadError!), onRetry: _refresh),
        ),
      );
    }
    return Column(
      children: [
        if (_loadError case final Object error)
          SocialStatus(socialError(error), onRetry: _refresh),
        Expanded(
          child: RefreshIndicator.adaptive(
            onRefresh: _refresh,
            child: CustomScrollView(
              controller: _scroll,
              reverse: true,
              physics: const AlwaysScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverPadding(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 12),
                  sliver: SliverList.builder(
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      final position = _messages.length - 1 - index;
                      final message = _messages[position];
                      final previous = position > 0
                          ? _messages[position - 1]
                          : null;
                      final startsDay =
                          previous != null &&
                          !DateUtils.isSameDay(previous.sentAt, message.sentAt);
                      final startsGroup =
                          previous == null ||
                          startsDay ||
                          previous.sender != message.sender;
                      final next = position < _messages.length - 1
                          ? _messages[position + 1]
                          : null;
                      final endsGroup =
                          next == null ||
                          next.sender != message.sender ||
                          !DateUtils.isSameDay(message.sentAt, next.sentAt);
                      final own = message.sender == widget.social.userId;
                      return Column(
                        key: ValueKey(message.id),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (startsDay) _DayDivider(date: message.sentAt),
                          _MessageBubble(
                            message: message,
                            own: own,
                            sender: own ? 'Du' : widget.driver.name,
                            startsGroup: startsGroup,
                            endsGroup: endsGroup,
                          ),
                        ],
                      );
                    },
                  ),
                ),
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: _DayDivider(date: _messages.first.sentAt),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _composer() {
    final separator = CupertinoColors.separator.resolveFrom(context);
    final secondary = CupertinoColors.secondaryLabel.resolveFrom(context);
    final composerFill = CupertinoColors.systemGrey6.resolveFrom(context);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(24),
      borderSide: BorderSide(color: separator),
    );
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 12, 8),
      child: ValueListenableBuilder(
        valueListenable: _draft,
        builder: (context, value, _) {
          final text = value.text.trim();
          final tooLong = text.runes.length > 2000;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_actionError case final String error)
                SocialStatus('Nachricht konnte nicht gesendet werden. $error'),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 6,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _draft,
                      keyboardType: TextInputType.multiline,
                      textCapitalization: TextCapitalization.sentences,
                      minLines: 1,
                      maxLines: 3,
                      decoration: InputDecoration(
                        constraints: const BoxConstraints(minHeight: 48),
                        filled: true,
                        fillColor: composerFill,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 17,
                          vertical: 13,
                        ),
                        border: border,
                        enabledBorder: border,
                        focusedBorder: border.copyWith(
                          borderSide: const BorderSide(
                            color: _chatAccent,
                            width: 1.5,
                          ),
                        ),
                        hintText: 'Nachricht',
                        hintStyle: TextStyle(color: secondary),
                        errorText: tooLong ? 'Maximal 2000 Zeichen' : null,
                        errorMaxLines: 2,
                      ),
                    ),
                  ),
                  IconButton(
                    iconSize: 36,
                    style: IconButton.styleFrom(
                      fixedSize: const Size.square(48),
                      minimumSize: const Size.square(48),
                    ),
                    tooltip: _sending
                        ? 'Nachricht wird gesendet'
                        : 'Nachricht senden',
                    onPressed: _sending || text.isEmpty || tooLong
                        ? null
                        : _send,
                    icon: Ink(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _sending || text.isEmpty || tooLong
                            ? composerFill
                            : _chatAccent,
                      ),
                      child: Center(
                        child: _sending
                            ? SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: secondary,
                                ),
                              )
                            : Icon(
                                CupertinoIcons.arrow_up,
                                color: text.isEmpty || tooLong
                                    ? secondary
                                    : Colors.white,
                                size: 20,
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ChatTitle extends StatelessWidget {
  const _ChatTitle({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 8,
    children: [
      ExcludeSemantics(
        child: CircleAvatar(
          radius: 14,
          backgroundColor: _chatAccent,
          foregroundColor: Colors.white,
          child: Text(
            name.trim().characters.take(1).toString().toUpperCase(),
            textScaler: TextScaler.noScaling,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ),
      Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis)),
    ],
  );
}

class _DayDivider extends StatelessWidget {
  const _DayDivider({required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondary = CupertinoColors.secondaryLabel.resolveFrom(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Center(
        heightFactor: 1,
        child: Semantics(
          header: true,
          child: Text(
            MaterialLocalizations.of(context).formatFullDate(date),
            textAlign: TextAlign.center,
            style: theme.textTheme.labelMedium?.copyWith(
              color: secondary,
              letterSpacing: 0,
            ),
          ),
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.own,
    required this.sender,
    required this.startsGroup,
    required this.endsGroup,
  });

  final ChatMessage message;
  final bool own;
  final String sender;
  final bool startsGroup;
  final bool endsGroup;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    final date = localizations.formatShortDate(message.sentAt);
    final time = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(message.sentAt),
    );
    final foreground = own
        ? Colors.white
        : CupertinoColors.label.resolveFrom(context);
    final timeColor = CupertinoColors.secondaryLabel.resolveFrom(context);
    const corner = Radius.circular(21);
    const innerCorner = Radius.circular(6);
    return FractionallySizedBox(
      widthFactor: 0.84,
      alignment: own
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: Align(
        alignment: own
            ? AlignmentDirectional.centerEnd
            : AlignmentDirectional.centerStart,
        child: Semantics(
          label: '$sender, $date, $time',
          container: true,
          child: Container(
            margin: EdgeInsets.only(top: startsGroup ? 12 : 3),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: own
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: own
                        ? _chatAccent
                        : CupertinoColors.systemGrey5.resolveFrom(context),
                    borderRadius: BorderRadiusDirectional.only(
                      topStart: !own && !startsGroup ? innerCorner : corner,
                      topEnd: own && !startsGroup ? innerCorner : corner,
                      bottomStart: !own && endsGroup ? innerCorner : corner,
                      bottomEnd: own && endsGroup ? innerCorner : corner,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    child: SelectableText(
                      message.text,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: foreground,
                      ),
                    ),
                  ),
                ),
                if (endsGroup)
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(7, 3, 7, 0),
                    child: ExcludeSemantics(
                      child: Text(
                        time,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: timeColor,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
