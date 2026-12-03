import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:sendit/map/services/connectivity_service.dart';
import 'package:sendit/map/services/location_service.dart';

class _Connectivity extends Fake implements Connectivity {
  _Connectivity(this.results);

  final List<List<ConnectivityResult>> results;

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => results.single;

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      Stream.fromIterable(results);
}

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('flutter.baseflow.com/geolocator');

  group('ConnectivityService', () {
    test('Nur eine vorhandene Verbindung gilt als online', () async {
      for (final (results, online) in [
        (<ConnectivityResult>[], false),
        ([ConnectivityResult.none], false),
        ([ConnectivityResult.wifi], true),
        ([ConnectivityResult.none, ConnectivityResult.mobile], true),
      ]) {
        expect(
          await ConnectivityService(_Connectivity([results])).isOnline(),
          online,
        );
      }
    });

    test('Verbindungswechsel werden in Reihenfolge gemeldet', () {
      final connectivity = _Connectivity([
        [ConnectivityResult.wifi],
        [ConnectivityResult.none],
        [ConnectivityResult.mobile],
      ]);
      return expectLater(
        ConnectivityService(connectivity).onlineChanges,
        emitsInOrder([true, false, true, emitsDone]),
      );
    });

    test(
      'Bei einem Plugin-Fehler bleibt ein Verbindungsversuch möglich',
      () async {
        const connectivityChannel = MethodChannel(
          'dev.fluttercommunity.plus/connectivity',
        );
        messenger.setMockMethodCallHandler(
          connectivityChannel,
          (_) async => throw PlatformException(code: 'offline-api'),
        );
        addTearDown(
          () => messenger.setMockMethodCallHandler(connectivityChannel, null),
        );
        expect(await ConnectivityService().isOnline(), isTrue);
      },
    );
  });

  group('LocationService', () {
    const service = LocationService();
    late List<MethodCall> calls;

    setUp(() => calls = []);
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    void respondWith(Map<String, Object?> responses) {
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (!responses.containsKey(call.method)) {
          throw StateError('Unexpected platform call: ${call.method}');
        }
        final response = responses[call.method];
        if (response is Exception) throw response;
        return response;
      });
    }

    test('Deaktivierte Ortung fragt keine Berechtigung ab', () async {
      respondWith({'isLocationServiceEnabled': false});
      final result = await service.getCurrentLocation();
      expect(result.failure, LocationFailure.serviceDisabled);
      expect(calls.map((call) => call.method), ['isLocationServiceEnabled']);
    });

    test('Abgelehnte Berechtigung wird einmal nachgefragt', () async {
      respondWith({
        'isLocationServiceEnabled': true,
        'checkPermission': LocationPermission.denied.index,
        'requestPermission': LocationPermission.denied.index,
      });
      final result = await service.getCurrentLocation();
      expect(result.failure, LocationFailure.denied);
      expect(calls.map((call) => call.method), [
        'isLocationServiceEnabled',
        'checkPermission',
        'requestPermission',
      ]);
    });

    test('Dauerhafte Ablehnung löst keine weitere Anfrage aus', () async {
      respondWith({
        'isLocationServiceEnabled': true,
        'checkPermission': LocationPermission.deniedForever.index,
      });
      expect(
        (await service.getCurrentLocation()).failure,
        LocationFailure.deniedForever,
      );
      expect(calls.map((call) => call.method), [
        'isLocationServiceEnabled',
        'checkPermission',
      ]);
    });

    test('Neu erteilte Berechtigung liefert Standortkoordinaten', () async {
      respondWith({
        'isLocationServiceEnabled': true,
        'checkPermission': LocationPermission.denied.index,
        'requestPermission': LocationPermission.whileInUse.index,
        'getCurrentPosition': {'latitude': 48.3, 'longitude': 14.28},
      });
      final result = await service.getCurrentLocation();
      expect(result.position, const LatLng(48.3, 14.28));
      expect(result.failure, isNull);
      expect(calls.last.method, 'getCurrentPosition');
      expect(
        calls.last.arguments,
        containsPair('accuracy', LocationAccuracy.high.index),
      );
    });

    test('Positionsfehler wird als nicht verfügbar gemeldet', () async {
      respondWith({
        'isLocationServiceEnabled': true,
        'checkPermission': LocationPermission.whileInUse.index,
        'getCurrentPosition': PlatformException(code: 'gps-error'),
      });
      final result = await service.getCurrentLocation();
      expect(result.failure, LocationFailure.unavailable);
      expect(result.position, isNull);
    });

    test('Öffnet die passenden nativen Einstellungen', () async {
      respondWith({'openAppSettings': true, 'openLocationSettings': true});
      await service.openAppSettings();
      await service.openLocationSettings();
      expect(calls.map((call) => call.method), [
        'openAppSettings',
        'openLocationSettings',
      ]);
    });
  });
}
