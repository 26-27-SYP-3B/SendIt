import 'package:flutter/material.dart';

import '../map/map_page.dart';
import '../theme/sendit_theme.dart';
import '../rides/widgets/ride_recording_panel.dart';
import '../rides/widgets/ride_history_page.dart';
import '../rides/services/ride_storage.dart';

import 'package:clerk_flutter/clerk_flutter.dart';

import '../rides/widgets/ride_session_scope.dart';
import '../social/chat.dart';
import '../social/social_api.dart';
import '../social/social_controller.dart';
import '../social/social_widgets.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.userId,
    required this.driverName,
    required this.sessionToken,
    required this.start,
    this.socialUrl = const String.fromEnvironment('SENDIT_API_URL'),
  });

  final String userId;
  final String driverName;
  final Future<String> Function() sessionToken;
  final Widget Function(SocialController?) start;
  final String socialUrl;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  SocialController? _social;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    final url = Uri.tryParse(widget.socialUrl.trim());
    if (url != null &&
        url.scheme == 'https' &&
        url.host.isNotEmpty &&
        url.userInfo.isEmpty &&
        !url.hasQuery &&
        !url.hasFragment) {
      _social = SocialController(
        SocialApi(url, () => widget.sessionToken()),
        widget.userId,
        widget.driverName,
      );
    }
    _social?.addListener(_updateBadge);
  }

  @override
  void didUpdateWidget(HomeShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.driverName != widget.driverName) {
      _social?.updateName(widget.driverName);
    }
  }

  void _updateBadge() => setState(() {});
  void _selectTab(int index) => setState(() => _index = index);

  @override
  void dispose() {
    _social?.removeListener(_updateBadge);
    _social?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final unread = _social?.overview?.unread ?? 0;
    return Column(
      children: [
        Expanded(
          child: IndexedStack(
            index: _index,
            children: [
              widget.start(_social),
              MapPage(
                key: ValueKey(widget.userId),
                userId: widget.userId,
                rideRecording: RideSessionScope.of(context).controller,
              ),
              SendItPage(
                child: Builder(
                  builder: (context) => ListView(
                    padding: EdgeInsets.all(16 + 6 * dashboardScale(context)),
                    children: [
                      Text(
                        'Ausfahrten',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 16),
                      RideRecordingPanel(
                        expanded: true,
                        controller: RideSessionScope.of(context).controller,
                        onShowHistory: () {
                          final id = widget.userId;
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => ClerkAuthBuilder(
                                builder: (context, auth) => auth.user?.id == id
                                    ? RideHistoryPage(
                                        storage: RideStorage(userId: id),
                                      )
                                    : const Scaffold(
                                        body: Center(child: BackButton()),
                                      ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
              if (_social case final SocialController social)
                ChatList(social: social),
            ],
          ),
        ),
        const Divider(height: 1),
        NavigationBar(
          height: 80 + 16 * dashboardScale(context),
          selectedIndex: _index,
          onDestinationSelected: _selectTab,
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Start',
            ),
            const NavigationDestination(
              icon: Icon(Icons.map_outlined),
              selectedIcon: Icon(Icons.map_rounded),
              label: 'Karte',
            ),
            const NavigationDestination(
              icon: Icon(Icons.two_wheeler_outlined),
              selectedIcon: Icon(Icons.two_wheeler_rounded),
              label: 'Ausfahrten',
            ),
            if (_social != null)
              NavigationDestination(
                icon: UnreadBadge(
                  count: unread,
                  child: Icon(
                    _index == 3
                        ? Icons.chat_bubble_rounded
                        : Icons.chat_bubble_outline,
                  ),
                ),
                label: 'Chats',
              ),
          ],
        ),
      ],
    );
  }
}
