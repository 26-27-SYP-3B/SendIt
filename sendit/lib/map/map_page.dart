import 'dart:async';
import 'dart:math' as math;

import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../rides/controllers/ride_recording_controller.dart';
import '../rides/ride.dart';
import '../rides/services/ride_location_source.dart';
import '../rides/services/ride_storage.dart';
import '../rides/services/ride_draft_storage.dart';
import '../rides/widgets/ride_history_page.dart';
import '../rides/widgets/ride_recording_panel.dart';
import '../theme/sendit_theme.dart';
import 'map_points_controller.dart';
import 'models/map_point.dart';
import 'models/saved_route.dart';
import 'services/connectivity_service.dart';
import 'services/location_service.dart';
import 'services/point_storage.dart';
import 'services/route_storage.dart';
import 'services/routing_service.dart';
import 'widgets/map_tiles.dart';

/// Kartenansicht: OSM-Karte, eigener Standort, gespeicherte Punkte, Routen.
class MapPage extends StatefulWidget {
  const MapPage({
    super.key,
    required this.userId,
    this.locationService = const LocationService(),
    this.connectivityService,
    this.routingService,
    this.rideRecording,
    this.tileProvider,
    this.draftStorage,
    this.routeStorage,
    this.rides = const [],
    this.onRidesAtPoint,
    this.onRefreshRides,
    this.focusedRideId,
    this.focusRequest = 0,
  });

  final String userId;
  final LocationService locationService;
  final ConnectivityService? connectivityService;
  final RoutingService? routingService;
  final RideRecordingController? rideRecording;
  final TileProvider? tileProvider;
  final RideDraftStorage? draftStorage;
  final RouteStorage? routeStorage;
  final List<Ride> rides;
  final ValueChanged<List<Ride>>? onRidesAtPoint;
  final VoidCallback? onRefreshRides;
  final String? focusedRideId;
  final int focusRequest;

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  static const _initialZoom = 7.0;

  final _mapController = MapController();
  late final MapPointsController _points;
  late final ConnectivityService _connectivity;
  late final RoutingService _routing;
  late final RideRecordingController _rideRecording;
  late final RideStorage _rideStorage;
  StreamSubscription<bool>? _connectivitySub;

  bool _online = true;
  bool _tileError = false;
  int _tileReloadKey = 0;
  LatLng? _myLocation;
  RouteResult? _route;
  bool _routeLoading = false;
  bool _routeSaving = false;
  int _pointRevision = 0;

  @override
  void initState() {
    super.initState();
    _points = MapPointsController(PointStorage(userId: widget.userId))
      ..addListener(_onPointsChanged)
      ..load();
    _connectivity = widget.connectivityService ?? ConnectivityService();
    _routing = widget.routingService ?? RoutingService();
    _rideStorage = RideStorage(userId: widget.userId);
    _rideRecording =
        widget.rideRecording ??
        RideRecordingController(
          locationSource: const GeolocatorRideLocationSource(),
          storage: _rideStorage,
          draftStorage:
              widget.draftStorage ??
              FileRideDraftStorage(userId: widget.userId),
        );
    if (widget.rideRecording == null) unawaited(_rideRecording.initialize());

    _connectivity.isOnline().then(_setOnline);
    _connectivitySub = _connectivity.onlineChanges.listen(
      _setOnline,
      onError: (_) {},
    );
  }

  @override
  void didUpdateWidget(covariant MapPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusRequest != oldWidget.focusRequest) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final ride = _focusedRide;
        if (ride == null) return;
        final coordinates = [ride.meetingPoint, ...?ride.route?.result.points];
        if (coordinates.length == 1) {
          _mapController.move(
            ride.meetingPoint,
            15,
            offset: const Offset(0, -60),
          );
        } else {
          _mapController.fitCamera(
            CameraFit.coordinates(
              coordinates: coordinates,
              padding: const EdgeInsets.fromLTRB(32, 40, 32, 150),
              maxZoom: 16,
            ),
          );
        }
      });
    }
  }

  Ride? get _focusedRide =>
      widget.rides.where((ride) => ride.id == widget.focusedRideId).firstOrNull;

  @override
  void dispose() {
    _connectivitySub?.cancel();
    if (widget.rideRecording == null) _rideRecording.dispose();
    _points
      ..removeListener(_onPointsChanged)
      ..dispose();
    _mapController.dispose();
    if (widget.routingService == null) _routing.close();
    super.dispose();
  }

  void _onPointsChanged() {
    if (!mounted) return;
    setState(() {
      // Punkte haben sich geändert → alte Route passt nicht mehr.
      _route = null;
      _pointRevision++;
    });
  }

  void _setOnline(bool online) {
    if (!mounted || online == _online) return;
    setState(() {
      _online = online;
      if (online) _reloadTiles();
    });
  }

  void _reloadTiles() {
    _tileError = false;
    _tileReloadKey++;
  }

  void _onTileError(TileImage tile, Object error, StackTrace? stackTrace) {
    if (!mounted || _tileError) return;
    // Callback kann während eines Frames kommen → nach dem Frame setzen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_tileError) setState(() => _tileError = true);
    });
  }

  void _showSnack(String text, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(text), action: action, persist: false),
      );
  }

  // --- Mein Standort -------------------------------------------------------

  Future<void> _goToMyLocation() async {
    final result = await widget.locationService.getCurrentLocation();
    if (!mounted) return;

    if (result.isSuccess) {
      setState(() => _myLocation = result.position);
      _mapController.move(result.position!, 15);
      return;
    }

    switch (result.failure!) {
      case LocationFailure.serviceDisabled:
        _showSnack(
          'Standortdienste sind deaktiviert.',
          action: SnackBarAction(
            label: 'Aktivieren',
            onPressed: widget.locationService.openLocationSettings,
          ),
        );
      case LocationFailure.denied:
        _showSnack(
          'Ohne Standortberechtigung kann deine Position nicht angezeigt '
          'werden. Die Karte kannst du trotzdem nutzen.',
        );
      case LocationFailure.deniedForever:
        _showSnack(
          'Standortberechtigung wurde abgelehnt. Du kannst sie in den '
          'Einstellungen erlauben.',
          action: SnackBarAction(
            label: 'Einstellungen',
            onPressed: widget.locationService.openAppSettings,
          ),
        );
      case LocationFailure.unavailable:
        _showSnack('Dein Standort konnte gerade nicht ermittelt werden.');
    }
  }

  // --- Punkte --------------------------------------------------------------

  Future<String?> _askForName({
    String initial = '',
    required String title,
    int? maxLength,
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) =>
          _NameDialog(title: title, initial: initial, maxLength: maxLength),
    );
  }

  Future<void> _addPoint(LatLng position) async {
    final name = await _askForName(title: 'Punkt hinzufügen');
    if (name == null || !mounted) return;
    await _points.add(name, position);
  }

  Future<void> _onPointTap(MapPoint point) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                point.name,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              subtitle: Text(
                '${point.latitude.toStringAsFixed(5)}, '
                '${point.longitude.toStringAsFixed(5)}',
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('Umbenennen'),
              onTap: () => Navigator.of(context).pop('rename'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Löschen'),
              onTap: () => Navigator.of(context).pop('delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;

    if (action == 'rename') {
      final name = await _askForName(
        title: 'Punkt umbenennen',
        initial: point.name,
      );
      if (name != null && mounted) await _points.rename(point.id, name);
    } else if (action == 'delete') {
      await _points.remove(point.id);
    }
  }

  Future<void> _findWaypoint() async {
    final point = await showSearch<MapPoint?>(
      context: context,
      delegate: _WaypointSearch(
        _points.points,
        () => _addPoint(_mapController.camera.center),
      ),
    );
    if (mounted && point != null) {
      _mapController.move(point.position, 14);
    }
  }

  // --- Route ---------------------------------------------------------------

  Future<void> _createRoute() async {
    if (!_points.canCreateRoute || _routeLoading) return;
    if (!_online) {
      _showSnack('Für die Routenberechnung wird Internet benötigt.');
      return;
    }

    final revision = _pointRevision;
    setState(() => _routeLoading = true);
    try {
      final route = await _routing.route(
        _points.points.map((p) => p.position).toList(),
      );
      if (!mounted || revision != _pointRevision) return;
      setState(() => _route = route);
      if (route.points.length >= 2) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !identical(_route, route)) return;
          final size = _mapController.camera.nonRotatedSize;
          _mapController.fitCamera(
            CameraFit.coordinates(
              coordinates: route.points,
              padding: EdgeInsets.fromLTRB(
                math.min(66, size.width * .20),
                math.min(128, size.height * .30),
                math.min(100, size.width * .28),
                math.min(40, size.height * .15),
              ),
            ),
          );
        });
      }
    } on RoutingException catch (e) {
      if (mounted && revision == _pointRevision) {
        _showSnack(
          e.message,
          action: SnackBarAction(
            label: 'Erneut versuchen',
            onPressed: _createRoute,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _routeLoading = false);
    }
  }

  Future<void> _saveRoute(RouteResult route) async {
    if (_routeSaving) return;
    if (route.points.length < 2 || route.points.length > maxRideRoutePoints) {
      _showSnack('Die Route ist zu groß oder ungültig. Ändere die Wegpunkte.');
      return;
    }
    setState(() => _routeSaving = true);
    try {
      final name = await _askForName(title: 'Route speichern', maxLength: 80);
      if (!mounted || name == null) return;
      final storage =
          widget.routeStorage ?? RouteStorage(userId: widget.userId);
      await storage.save(SavedRoute(name: name, result: route));
      if (mounted) _showSnack('Route gespeichert.');
    } catch (_) {
      if (mounted) _showSnack('Die Route konnte nicht gespeichert werden.');
    } finally {
      if (mounted) setState(() => _routeSaving = false);
    }
  }

  void _acceptRoute() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: RideRecordingPanel(
            controller: _rideRecording,
            onShowHistory: _showRideHistory,
          ),
        ),
      ),
    );
  }

  void _showRideHistory() {
    final userId = widget.userId;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ClerkAuthBuilder(
          builder: (context, auth) => auth.user?.id == userId
              ? RideHistoryPage(storage: _rideStorage)
              : const Scaffold(body: Center(child: BackButton())),
        ),
      ),
    );
  }

  // --- UI ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return SendItPage(child: Builder(builder: _mapContent));
  }

  Widget _mapContent(BuildContext context) {
    final scale = dashboardScale(context);
    final scheme = Theme.of(context).colorScheme;
    final points = _points.points;
    final rideRoute = _focusedRide?.route?.result;
    final ridesByPoint = <LatLng, List<Ride>>{};
    for (final ride in widget.rides) {
      (ridesByPoint[ride.meetingPoint] ??= []).add(ride);
    }

    return LayoutBuilder(
      builder: (context, constraints) => Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: mapInitialCenter,
                    initialZoom: _initialZoom,
                    minZoom: 3,
                    maxZoom: 19,
                    onLongPress: (_, position) => _addPoint(position),
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                    ),
                  ),
                  children: [
                    TileLayer(
                      key: ValueKey(_tileReloadKey),
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'at.sendit.app',
                      maxNativeZoom: 19,
                      tileProvider: widget.tileProvider,
                      errorTileCallback: _onTileError,
                      tileBuilder: scheme.brightness == Brightness.dark
                          ? darkModeTileBuilder
                          : null,
                    ),
                    if (_route != null || rideRoute != null)
                      PolylineLayer(
                        polylines: [
                          if (_route case final route?)
                            Polyline(
                              points: route.points,
                              strokeWidth: 6,
                              color: scheme.tertiary,
                              borderStrokeWidth: 2,
                              borderColor: Colors.white,
                            ),
                          if (rideRoute != null)
                            Polyline(
                              points: rideRoute.points,
                              strokeWidth: 5,
                              color: scheme.primary,
                              borderStrokeWidth: 2,
                              borderColor: Colors.white,
                            ),
                        ],
                      ),
                    MarkerLayer(
                      markers: [
                        for (final (i, p) in points.indexed)
                          Marker(
                            point: p.position,
                            width: 140,
                            height: 64,
                            alignment: Alignment.topCenter,
                            child: _PointMarker(
                              label: '${i + 1}. ${p.name}',
                              isStart: points.length > 1 && i == 0,
                              onTap: () => _onPointTap(p),
                            ),
                          ),
                        if (_myLocation != null)
                          Marker(
                            point: _myLocation!,
                            width: 24,
                            height: 24,
                            child: const _MyLocationDot(),
                          ),
                        for (final entry in ridesByPoint.entries)
                          Marker(
                            point: entry.key,
                            width: 48,
                            height: 48,
                            alignment: Alignment.bottomCenter,
                            child: IconButton.filledTonal(
                              tooltip: entry.value.length == 1
                                  ? entry.value.first.title
                                  : '${entry.value.length} Ausfahrten an diesem Treffpunkt',
                              icon: const Icon(Icons.two_wheeler),
                              onPressed: () =>
                                  widget.onRidesAtPoint?.call(entry.value),
                            ),
                          ),
                      ],
                    ),
                    openStreetMapAttribution(),
                  ],
                ),
                Positioned(
                  top: 14 + 5 * scale,
                  left: 16 + 4 * scale,
                  right: 16 + 4 * scale,
                  child: OutlinedButton.icon(
                    onPressed: _findWaypoint,
                    style: OutlinedButton.styleFrom(
                      backgroundColor: scheme.surfaceContainerLowest,
                      shape: const StadiumBorder(),
                      side: BorderSide.none,
                      elevation: 2,
                      foregroundColor: scheme.onSurfaceVariant,
                    ),
                    icon: Icon(Icons.search_rounded, size: 26 + 4 * scale),
                    label: const Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Ziel suchen'),
                    ),
                  ),
                ),
                Positioned(
                  bottom: SendItSpace.l,
                  right: SendItSpace.m,
                  child: Column(
                    children: [
                      if (widget.onRefreshRides case final refresh?) ...[
                        IconButton.filledTonal(
                          tooltip: 'Ausfahrten aktualisieren',
                          onPressed: refresh,
                          icon: const Icon(Icons.refresh),
                        ),
                        const SizedBox(height: SendItSpace.s),
                      ],
                      FloatingActionButton(
                        heroTag: 'my_location',
                        tooltip: 'Mein Standort',
                        onPressed: _goToMyLocation,
                        child: Icon(
                          Icons.my_location_rounded,
                          size: 26 + 4 * scale,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Material(
            color: scheme.surfaceContainerLowest,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: constraints.maxHeight * .54,
              ),
              child: SingleChildScrollView(
                primary: false,
                padding: EdgeInsets.fromLTRB(
                  18 + 5 * scale,
                  10,
                  18 + 5 * scale,
                  16 + 6 * scale,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: SendItSpace.maxWidth,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: scheme.outline,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const SizedBox(width: 48, height: 5),
                          ),
                        ),
                        const SizedBox(height: SendItSpace.s),
                        if (!_online || _tileError) ...[
                          _ErrorBanner(
                            message: !_online
                                ? 'Keine Internetverbindung. Die Karte kann nicht geladen werden.'
                                : 'Kartenteile konnten nicht geladen werden.',
                            onRetry: () async {
                              final online = await _connectivity.isOnline();
                              if (!mounted) return;
                              setState(() {
                                _online = online;
                                if (online) _reloadTiles();
                              });
                            },
                          ),
                          const SizedBox(height: SendItSpace.s),
                        ],
                        if (_route case final route?) ...[
                          _RouteInfoCard(
                            route: route,
                            onSave: _routeSaving
                                ? null
                                : () => _saveRoute(route),
                            onClose: () => setState(() => _route = null),
                          ),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(text: '${points.first.name} '),
                                const WidgetSpan(
                                  alignment: PlaceholderAlignment.middle,
                                  child: Icon(
                                    Icons.arrow_forward,
                                    size: 16,
                                    semanticLabel: 'nach',
                                  ),
                                ),
                                TextSpan(text: ' ${points.last.name}'),
                              ],
                            ),
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ] else if (_points.isLoaded && !_points.canCreateRoute)
                          _Hint(
                            points.isEmpty
                                ? 'Lange auf die Karte drücken, um einen Punkt zu setzen.'
                                : 'Setze einen zweiten Punkt, um eine Route zu erstellen.',
                          ),
                        if (_route != null || !_points.canCreateRoute)
                          SizedBox(height: 14 + 5 * scale),
                        FilledButton.icon(
                          key: const Key('create_route_button'),
                          onPressed: _points.canCreateRoute && !_routeLoading
                              ? (_route == null ? _createRoute : _acceptRoute)
                              : null,
                          icon: _routeLoading
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.alt_route_rounded),
                          label: Semantics(
                            liveRegion: _routeLoading,
                            child: Text(
                              _routeLoading
                                  ? 'Route wird berechnet…'
                                  : _route == null
                                  ? 'Route erstellen'
                                  : 'Route übernehmen',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.initial,
    this.maxLength,
  });

  final String title;
  final String initial;
  final int? maxLength;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _showError = false;

  void _submit() {
    final name = _controller.text.trim();
    final maxLength = widget.maxLength;
    if (name.isNotEmpty && (maxLength == null || name.length <= maxLength)) {
      Navigator.of(context).pop(name);
    } else {
      setState(() => _showError = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: widget.maxLength,
        textCapitalization: TextCapitalization.sentences,
        onChanged: (_) {
          if (_showError) setState(() => _showError = false);
        },
        decoration: InputDecoration(
          labelText: 'Name',
          hintText: 'z. B. Lager Linz',
          errorText: _showError ? 'Gib einen Namen für den Punkt ein.' : null,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Speichern')),
      ],
    );
  }
}

class _PointMarker extends StatelessWidget {
  const _PointMarker({
    required this.label,
    required this.onTap,
    required this.isStart,
  });

  final String label;
  final VoidCallback onTap;
  final bool isStart;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: 'Wegpunkt $label bearbeiten',
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  constraints: const BoxConstraints(maxWidth: 136),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ),
                if (isStart)
                  Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: scheme.tertiary,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                  )
                else
                  Icon(
                    Icons.location_on_rounded,
                    color: scheme.primary,
                    size: 36,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MyLocationDot extends StatelessWidget {
  const _MyLocationDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.tertiary,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [BoxShadow(blurRadius: 4, color: Colors.black38)],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Material(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.wifi_off_rounded, color: scheme.onErrorContainer),
                  const SizedBox(width: SendItSpace.s),
                  Expanded(
                    child: Text(
                      message,
                      style: TextStyle(color: scheme.onErrorContainer),
                    ),
                  ),
                ],
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: onRetry,
                  child: const Text('Erneut versuchen'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RouteInfoCard extends StatelessWidget {
  const _RouteInfoCard({
    required this.route,
    required this.onSave,
    required this.onClose,
  });

  final RouteResult route;
  final VoidCallback? onSave;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: SendItSpace.l,
              runSpacing: SendItSpace.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(route.formattedDistance, style: text.displaySmall),
                Text('ca. ${route.formattedDuration}', style: text.titleMedium),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Route speichern',
            onPressed: onSave,
            icon: const Icon(Icons.bookmark_add_outlined),
          ),
          IconButton(
            tooltip: 'Route ausblenden',
            onPressed: onClose,
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text, style: Theme.of(context).textTheme.bodyMedium);
  }
}

class _WaypointSearch extends SearchDelegate<MapPoint?> {
  _WaypointSearch(this.points, this.addCenter)
    : super(searchFieldLabel: 'Wegpunkt suchen');

  final List<MapPoint> points;
  final VoidCallback addCenter;

  @override
  List<Widget> buildActions(BuildContext context) => [
    if (query.isNotEmpty)
      IconButton(
        tooltip: 'Suchtext löschen',
        onPressed: () => query = '',
        icon: const Icon(Icons.clear),
      ),
  ];

  @override
  Widget buildLeading(BuildContext context) =>
      BackButton(onPressed: () => close(context, null));

  @override
  Widget buildResults(BuildContext context) => _matches(context);

  @override
  Widget buildSuggestions(BuildContext context) => _matches(context);

  Widget _matches(BuildContext context) {
    final filter = query.trim().toLowerCase();
    final matches = points
        .where((point) => point.name.toLowerCase().contains(filter))
        .toList();
    if (matches.isEmpty) {
      return ListView(
        children: [
          const ListTile(title: Text('Kein gespeicherter Wegpunkt gefunden')),
          ListTile(
            leading: const Icon(Icons.add_location_alt_outlined),
            title: const Text('Punkt in der Kartenmitte setzen'),
            onTap: () {
              close(context, null);
              addCenter();
            },
          ),
        ],
      );
    }
    return ListView.builder(
      itemCount: matches.length,
      itemBuilder: (context, index) {
        final point = matches[index];
        return ListTile(
          leading: const Icon(Icons.location_on_outlined),
          title: Text(point.name),
          onTap: () => close(context, point),
        );
      },
    );
  }
}
