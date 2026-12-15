import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sendit/map/map_page.dart';
import 'package:sendit/map/models/map_point.dart';
import 'package:sendit/map/services/point_storage.dart';
import 'package:sendit/map/services/routing_service.dart';

class _TestTiles extends TileProvider {
  final _image = MemoryImage(
    base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNgYAAAAAMAASsJTYQAAAAASUVORK5CYII=',
    ),
  );

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      _image;
}

Future<void> _addPoint(
  WidgetTester tester,
  Offset position,
  String name,
) async {
  await tester.longPressAt(position);
  await tester.pumpAndSettle();
  expect(find.byType(TextField), findsOneWidget);
  await tester.enterText(find.byType(TextField), name);
  await tester.tap(find.text('Speichern'));
  await tester.pumpAndSettle();
}

Future<void> _showMap(
  WidgetTester tester,
  String userId, {
  RoutingService? routing,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: MapPage(
          userId: userId,
          routingService: routing,
          tileProvider: _TestTiles(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // Navigator cancels the active press when the name dialog opens. Deliver
  // that framework-generated event so the map can handle the next press.
  binding.shouldPropagateDevicePointerEvents = true;

  testWidgets('Zwei Kartenpunkte setzen und eine Route erstellen', (
    tester,
  ) async {
    // Keep the system keyboard from resizing the map between the two gestures.
    tester.testTextInput.register();
    addTearDown(tester.testTextInput.unregister);

    const userId = 'integration-map-route';
    final storage = PointStorage(userId: userId);
    await storage.save([]);
    addTearDown(() => storage.save([]));

    Uri? routeRequest;
    final client = MockClient((request) async {
      routeRequest = request.url;
      final coordinates = request.url.pathSegments.last
          .split(';')
          .map((pair) => pair.split(',').map(double.parse).toList())
          .toList();
      return http.Response(
        jsonEncode({
          'code': 'Ok',
          'routes': [
            {
              'distance': 1234,
              'duration': 300,
              'geometry': {'coordinates': coordinates},
            },
          ],
        }),
        200,
      );
    });
    addTearDown(client.close);
    await _showMap(tester, userId, routing: RoutingService(client: client));

    final map = tester.getRect(find.byType(FlutterMap));
    await _addPoint(
      tester,
      map.topLeft + Offset(map.width * 0.30, map.height * 0.30),
      'Lager',
    );
    await _addPoint(
      tester,
      map.topLeft + Offset(map.width * 0.65, map.height * 0.43),
      'Kunde',
    );
    expect(find.text('1. Lager'), findsOneWidget);
    expect(find.text('2. Kunde'), findsOneWidget);

    await tester.tap(find.byKey(const Key('create_route_button')));
    await tester.pumpAndSettle();

    final points = await storage.load();
    expect(points.map((point) => point.name), ['Lager', 'Kunde']);
    expect(
      routeRequest?.pathSegments.last,
      points.map((point) => '${point.longitude},${point.latitude}').join(';'),
    );
    expect(find.text('1,2 km'), findsOneWidget);
    expect(find.text('ca. 5 min'), findsOneWidget);
    final route = tester.widget<PolylineLayer>(find.byType(PolylineLayer));
    expect(route.polylines.single.points, hasLength(2));
  });

  testWidgets('Kartenpunkte bearbeiten und aus dem Gerätespeicher neu laden', (
    tester,
  ) async {
    tester.testTextInput.register();
    addTearDown(tester.testTextInput.unregister);

    const userId = 'integration-map-edits';
    final storage = PointStorage(userId: userId);
    await storage.save(const [
      MapPoint(id: 'warehouse', name: 'Lager', latitude: 47.9, longitude: 13.2),
      MapPoint(id: 'customer', name: 'Kunde', latitude: 48.2, longitude: 14.75),
    ]);
    addTearDown(() => storage.save([]));

    await _showMap(tester, userId);
    await tester.tap(find.text('1. Lager'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Umbenennen'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Depot');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(find.text('1. Depot'), findsOneWidget);

    await tester.tap(find.text('2. Kunde'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();
    final saved = await storage.load();
    expect(saved.single.id, 'warehouse');
    expect(saved.single.name, 'Depot');

    await tester.pumpWidget(const SizedBox.shrink());
    await _showMap(tester, userId);
    expect(find.text('1. Depot'), findsOneWidget);
    expect(find.text('1. Lager'), findsNothing);
    expect(find.text('2. Kunde'), findsNothing);
    final routeButton = find.byKey(const Key('create_route_button'));
    expect(tester.widget<ButtonStyleButton>(routeButton).onPressed, isNull);
  });
}
