import 'dart:async';

import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';

import '../map/map_page.dart';
import '../map/services/route_storage.dart';
import '../map/services/routing_service.dart';
import '../rides/ride.dart';
import '../rides/ride_details.dart';
import '../rides/rides_api.dart';
import '../rides/rides_controller.dart';
import '../rides/rides_page.dart';
import '../rides/services/ride_storage.dart';
import '../rides/widgets/ride_history_page.dart';
import '../rides/widgets/ride_recording_panel.dart';
import '../rides/widgets/ride_session_scope.dart';
import '../social/chat.dart';
import '../social/social_api.dart';
import '../social/social_controller.dart';
import '../social/social_widgets.dart';
import '../theme/sendit_theme.dart';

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
  static const _mapTab = 1;
  static const _ridesTab = 2;
  final _routing = RoutingService();
  late final _routes = RouteStorage(userId: widget.userId);
  late final RidesController _rides;
  AppLifecycleListener? _lifecycle;
  String? _focusedRideId;
  int _focusRequest = 0;

  @override
  void initState() {
    super.initState();
    final api = RidesApi(
      baseUrl: widget.socialUrl,
      sessionToken: () => widget.sessionToken(),
    );
    _rides = RidesController(api);
    if (api.isConfigured) {
      unawaited(_rides.refresh());
      _lifecycle = AppLifecycleListener(onResume: _rides.refresh);
    }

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
  void _selectTab(int index) {
    setState(() => _index = index);
    if ((index == _mapTab || index == _ridesTab) &&
        _rides.api.isConfigured &&
        !_rides.loading) {
      unawaited(_rides.refresh());
    }
  }

  void _focusRide(Ride ride, {bool showMap = true}) {
    setState(() {
      if (showMap) _index = _mapTab;
      _focusedRideId = ride.id;
      _focusRequest++;
    });
  }

  Future<void> _refreshMapRides() async {
    if (_rides.loading) return;
    await _rides.refresh();
    final error = _rides.error;
    if (!mounted || error == null) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
  }

  Future<void> _selectMapRide(List<Ride> rides) async {
    final Ride? selected;
    if (rides.length == 1) {
      selected = rides.single;
    } else {
      final ids = rides.map((ride) => ride.id).toSet();
      selected = await showModalBottomSheet<Ride>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (context) => FractionallySizedBox(
          heightFactor: .6,
          child: SafeArea(
            child: ListenableBuilder(
              listenable: _rides,
              builder: (context, _) => ListView(
                children: [
                  const ListTile(
                    title: Text('Ausfahrten an diesem Treffpunkt'),
                  ),
                  for (final ride in _rides.rides)
                    if (ids.contains(ride.id))
                      ListTile(
                        title: Text(ride.title),
                        subtitle: Text(formatDeparture(ride.departure)),
                        onTap: () => Navigator.of(context).pop(ride),
                      ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    if (!mounted || selected == null) return;
    _focusRide(selected);
    await showRideDetails(context, ride: selected, controller: _rides);
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _rides.dispose();
    _routing.close();
    _social?.removeListener(_updateBadge);
    _social?.dispose();
    super.dispose();
  }

  void _showRideHistory() {
    final id = widget.userId;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ClerkAuthBuilder(
          builder: (context, auth) => auth.user?.id == id
              ? RideHistoryPage(storage: RideStorage(userId: id))
              : const Scaffold(body: Center(child: BackButton())),
        ),
      ),
    );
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
              ListenableBuilder(
                listenable: _rides,
                builder: (context, _) => MapPage(
                  key: ValueKey(widget.userId),
                  userId: widget.userId,
                  rideRecording: RideSessionScope.of(context).controller,
                  routeStorage: _routes,
                  routingService: _routing,
                  rides: _rides.rides,
                  onRidesAtPoint: _selectMapRide,
                  onRefreshRides: _rides.api.isConfigured
                      ? _refreshMapRides
                      : null,
                  focusedRideId: _focusedRideId,
                  focusRequest: _focusRequest,
                ),
              ),
              SendItPage(
                child: RidesPage(
                  controller: _rides,
                  routeStorage: _routes,
                  routing: _routing,
                  recording: RideRecordingPanel(
                    expanded: true,
                    controller: RideSessionScope.of(context).controller,
                    onShowHistory: _showRideHistory,
                  ),
                  onRideCreated: (ride) => _focusRide(ride, showMap: false),
                  onRideTap: (ride) => showRideDetails(
                    context,
                    ride: ride,
                    controller: _rides,
                    onShowOnMap: () => _focusRide(ride),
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
