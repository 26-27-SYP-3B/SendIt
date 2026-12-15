import '../rides/fake_ride_draft_storage.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:sendit/map/map_page.dart';
import 'package:sendit/map/services/connectivity_service.dart';
import 'package:sendit/map/services/location_service.dart';
import 'package:sendit/map/services/point_storage.dart';
import 'package:sendit/map/services/route_storage.dart';
import 'package:sendit/map/services/routing_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeConnectivity implements ConnectivityService {
  _FakeConnectivity({this.online = true});

  bool online;
  final _changes = StreamController<bool>.broadcast(sync: true);

  @override
  Future<bool> isOnline() async => online;

  @override
  Stream<bool> get onlineChanges => _changes.stream;

  void setOnline(bool value) {
    online = value;
    _changes.add(value);
  }

  Future<void> close() => _changes.close();
}

class _FakeLocation implements LocationService {
  _FakeLocation(this.result);

  final LocationResult result;
  int appSettingsOpened = 0;
  int locationSettingsOpened = 0;

  @override
  Future<LocationResult> getCurrentLocation() async => result;

  @override
  Future<void> openAppSettings() async {
    appSettingsOpened++;
  }

  @override
  Future<void> openLocationSettings() async {
    locationSettingsOpened++;
  }
}

http.Response _successfulRoute() => http.Response(
  jsonEncode({
    'code': 'Ok',
    'routes': [
      {
        'distance': 1234.0,
        'duration': 300.0,
        'geometry': {
          'coordinates': [
            [14.28, 48.3],
            [14.29, 48.31],
          ],
        },
      },
    ],
  }),
  200,
);

RoutingService _routing({http.Client? client}) => RoutingService(
  client: client ?? MockClient((_) async => _successfulRoute()),
);

Future<void> _pump(
  WidgetTester tester, {
  ConnectivityService? connectivity,
  LocationService? location,
  RoutingService? routing,
}) async {
  final network = connectivity ?? _FakeConnectivity();
  if (network is _FakeConnectivity) addTearDown(network.close);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: MapPage(
          draftStorage: MemoryRideDraftStorage(),
          userId: 'test',
          connectivityService: network,
          locationService:
              location ??
              _FakeLocation(
                const LocationResult.failure(LocationFailure.denied),
              ),
          routingService: routing ?? _routing(),
        ),
      ),
    ),
  );
  await tester.pump();
}

Future<void> _addPoint(WidgetTester tester, String name) async {
  await tester.longPress(find.byType(FlutterMap));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), name);
  await tester.tap(find.text('Speichern'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Punkte setzen und Route erstellen', (tester) async {
    await _pump(tester);
    expect(find.textContaining('Lange auf die Karte drücken'), findsOneWidget);

    final button = find.byKey(const Key('create_route_button'));
    ButtonStyleButton routeButton() => tester.widget<ButtonStyleButton>(button);

    await _addPoint(tester, 'Lager');
    expect(find.text('1. Lager'), findsOneWidget);
    expect(routeButton().onPressed, isNull);

    await _addPoint(tester, 'Kunde');
    expect(find.text('2. Kunde'), findsOneWidget);
    expect(routeButton().onPressed, isNotNull);

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('1,2 km'), findsOneWidget);
    expect(find.text('ca. 5 min'), findsOneWidget);
    expect(find.byType(PolylineLayer), findsOneWidget);

    await tester.tap(find.byTooltip('Route speichern'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Meine Runde');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    final saved = (await RouteStorage(userId: 'test').load()).single;
    expect(saved.name, 'Meine Runde');
    expect(saved.result.distanceMeters, 1234);
  });

  testWidgets('Punkt umbenennen und löschen', (tester) async {
    await _pump(tester);
    await _addPoint(tester, 'Alt');

    await tester.tap(find.text('1. Alt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Umbenennen'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Neu');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(find.text('1. Neu'), findsOneWidget);

    await tester.tap(find.text('1. Neu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();
    expect(find.text('1. Neu'), findsNothing);
  });

  testWidgets('zeigt Hinweis ohne Internetverbindung', (tester) async {
    await _pump(tester, connectivity: _FakeConnectivity(online: false));
    await tester.pump();
    expect(find.textContaining('Keine Internetverbindung'), findsOneWidget);
  });

  testWidgets('Standort abgelehnt zeigt Meldung, Karte bleibt nutzbar', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('Mein Standort'));
    await tester.pump();
    expect(find.textContaining('Ohne Standortberechtigung'), findsOneWidget);
  });

  testWidgets('Standort gefunden zeigt Positionspunkt', (tester) async {
    await _pump(
      tester,
      location: _FakeLocation(
        const LocationResult.success(LatLng(48.3, 14.28)),
      ),
    );
    final markersBefore = tester
        .widget<MarkerLayer>(find.byType(MarkerLayer))
        .markers
        .length;
    await tester.tap(find.byTooltip('Mein Standort'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<MarkerLayer>(find.byType(MarkerLayer)).markers.length,
      markersBefore + 1,
    );
  });

  testWidgets('Abbrechen und leere Namen speichern keinen Kartenpunkt', (
    tester,
  ) async {
    await _pump(tester);
    await tester.longPress(find.byType(FlutterMap));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '   ');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(find.text('Punkt hinzufügen'), findsOneWidget);

    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();
    expect(find.text('Punkt hinzufügen'), findsNothing);
    expect(await PointStorage(userId: 'test').load(), isEmpty);
  });

  testWidgets('Karte reagiert auf Verbindungsverlust und Wiederverbindung', (
    tester,
  ) async {
    final connectivity = _FakeConnectivity();
    await _pump(tester, connectivity: connectivity);

    connectivity.setOnline(false);
    await tester.pump();
    final offline = find.textContaining('Keine Internetverbindung');
    expect(offline, findsOneWidget);

    connectivity.setOnline(true);
    await tester.pump();
    expect(offline, findsNothing);
  });

  testWidgets('Offline wird keine Routenanfrage gesendet', (tester) async {
    var calls = 0;
    final routing = _routing(
      client: MockClient((_) async {
        calls++;
        return _successfulRoute();
      }),
    );
    await _pump(
      tester,
      connectivity: _FakeConnectivity(online: false),
      routing: routing,
    );
    await _addPoint(tester, 'Lager');
    await _addPoint(tester, 'Kunde');
    await tester.tap(find.byKey(const Key('create_route_button')));
    await tester.pumpAndSettle();
    expect(
      find.text('Für die Routenberechnung wird Internet benötigt.'),
      findsOneWidget,
    );
    expect(find.byType(PolylineLayer), findsNothing);
    expect(calls, 0);
  });

  testWidgets('Nach einem Serverfehler lässt sich die Route erneut anfragen', (
    tester,
  ) async {
    var calls = 0;
    final response = Completer<http.Response>();
    final client = MockClient((_) async {
      calls++;
      if (calls == 1) return response.future;
      return _successfulRoute();
    });
    await _pump(tester, routing: _routing(client: client));
    await _addPoint(tester, 'Lager');
    await _addPoint(tester, 'Kunde');

    final routeButton = find.byKey(const Key('create_route_button'));
    await tester.tap(routeButton);
    await tester.pump();
    expect(tester.widget<ButtonStyleButton>(routeButton).onPressed, isNull);
    expect(calls, 1);

    response.complete(http.Response('{"code":"NoRoute"}', 200));
    await tester.pumpAndSettle();
    expect(
      find.text('Zwischen diesen Punkten wurde keine Route gefunden.'),
      findsOneWidget,
    );
    expect(find.byType(PolylineLayer), findsNothing);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(routeButton);
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.byType(PolylineLayer), findsOneWidget);
  });

  for (final failure in [
    LocationFailure.serviceDisabled,
    LocationFailure.deniedForever,
  ]) {
    testWidgets(
      'Standortfehler ${failure.name} öffnet passende Einstellungen',
      (tester) async {
        final location = _FakeLocation(LocationResult.failure(failure));
        await _pump(tester, location: location);
        await tester.tap(find.byTooltip('Mein Standort'));
        await tester.pumpAndSettle();
        final locationDisabled = failure == LocationFailure.serviceDisabled;
        await tester.tap(
          find.text(locationDisabled ? 'Aktivieren' : 'Einstellungen'),
        );
        await tester.pump();

        expect(location.locationSettingsOpened, locationDisabled ? 1 : 0);
        expect(location.appSettingsOpened, locationDisabled ? 0 : 1);
      },
    );
  }
}
