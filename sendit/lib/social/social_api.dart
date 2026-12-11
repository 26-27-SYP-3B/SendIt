import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

typedef Json = Map<String, dynamic>;

class Driver {
  const Driver({required this.id, required this.name});

  factory Driver.fromJson(Json json) =>
      Driver(id: json['id'] as String, name: json['name'] as String);

  final String id;
  final String name;
}

enum FriendshipStatus { available, incoming, outgoing, friends }

class Friendship {
  Friendship.fromJson(Json json)
    : driver = Driver.fromJson(json),
      id = json['relationshipId'] as String;

  final Driver driver;
  final String id;
}

class SocialOverview {
  SocialOverview.fromJson(Json json)
    : friends = _friendships(json['friends'] as List),
      incoming = _friendships(json['incoming'] as List),
      outgoing = _friendships(json['outgoing'] as List),
      discoverable =
          (json['discoverable'] as List?)
              ?.cast<Json>()
              .map(Driver.fromJson)
              .toList() ??
          const [];

  final Map<String, Friendship> friends;
  final Map<String, Friendship> incoming;
  final Map<String, Friendship> outgoing;
  final List<Driver> discoverable;

  static Map<String, Friendship> _friendships(List entries) => {
    for (final friendship in entries.cast<Json>().map(Friendship.fromJson))
      friendship.driver.id: friendship,
  };

  FriendshipStatus relationship(String peer) {
    if (friends.containsKey(peer)) return FriendshipStatus.friends;
    if (incoming.containsKey(peer)) return FriendshipStatus.incoming;
    if (outgoing.containsKey(peer)) return FriendshipStatus.outgoing;
    return FriendshipStatus.available;
  }
}

class SocialException implements Exception {
  const SocialException(this.code);

  final String code;

  String get message => switch (code) {
    'incoming_request' =>
      'Diese Person hat dir bereits eine Anfrage geschickt.',
    'request_unavailable' => 'Diese Anfrage ist nicht mehr verfügbar.',
    'friendship_unavailable' => 'Diese Freundschaft hat sich geändert.',
    'driver_not_found' => 'Dieses Fahrerprofil ist nicht mehr verfügbar.',
    'driver_not_registered' => 'Dein Fahrerprofil wird noch eingerichtet.',
    'unauthenticated' => 'Deine Sitzung konnte nicht bestätigt werden.',
    _ => 'Der Dienst ist gerade nicht erreichbar.',
  };
}

String socialError(Object error) => error is SocialException
    ? error.message
    : 'Der Dienst ist gerade nicht erreichbar.';

class SocialApi {
  SocialApi(this._baseUrl, this._token, {http.Client? client})
    : _client = client ?? http.Client();

  final Uri _baseUrl;
  final Future<String> Function() _token;
  final http.Client _client;
  static const _requestTimeout = Duration(seconds: 10);
  bool _closed = false;

  Future<http.Request> _request(
    String method,
    String path, {
    required Future<void> abortTrigger,
    Map<String, String>? query,
    Json? body,
  }) async {
    final token = await _token().timeout(_requestTimeout);
    final prefix = _baseUrl.path.replaceFirst(RegExp(r'/+$'), '');
    final uri = _baseUrl.replace(path: '$prefix/$path', queryParameters: query);
    final request =
        http.AbortableRequest(method, uri, abortTrigger: abortTrigger)
          ..followRedirects = false
          ..headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    return request;
  }

  Future<dynamic> _json(
    String method,
    String path, {
    Map<String, String>? query,
    Json? body,
  }) async {
    final abort = Completer<void>();
    try {
      final request = await _request(
        method,
        path,
        abortTrigger: abort.future,
        query: query,
        body: body,
      );
      final response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(_requestTimeout);
      final value = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode != 200) {
        throw SocialException((value as Json)['error'] as String);
      }
      return value;
    } finally {
      abort.complete();
    }
  }

  Future<void> saveDriver(String name) async {
    await _json('PUT', 'driver', body: {'name': name});
  }

  Future<SocialOverview> overview() async =>
      SocialOverview.fromJson(await _json('GET', 'overview') as Json);

  Future<List<Driver>> findDrivers(String name) async =>
      (await _json('GET', 'drivers', query: {'q': name}) as List)
          .cast<Json>()
          .map(Driver.fromJson)
          .toList();

  Future<void> request(String peer) async {
    await _json('POST', 'friends/$peer');
  }

  Future<void> respond(Friendship friendship, {required bool accept}) async {
    await _json(
      'PATCH',
      'friends/${friendship.driver.id}/${friendship.id}',
      body: {'accept': accept},
    );
  }

  Future<void> remove(Friendship friendship) async {
    await _json('DELETE', 'friends/${friendship.driver.id}/${friendship.id}');
  }

  Stream<void> watch() async* {
    while (!_closed) {
      final abort = Completer<void>();
      try {
        final request = await _request(
          'GET',
          'events',
          abortTrigger: abort.future,
        );
        final response = await _client.send(request).timeout(_requestTimeout);
        if (response.statusCode != 200) {
          await response.stream.drain<void>().timeout(_requestTimeout);
          throw const SocialException('unavailable');
        }
        await for (final line
            in response.stream
                .transform(utf8.decoder)
                .transform(const LineSplitter())
                .timeout(const Duration(seconds: 22))) {
          if (line.isNotEmpty) yield null;
        }
      } catch (_) {
        // A new connection refreshes the overview even if an event was missed.
      } finally {
        abort.complete();
      }
      if (!_closed) await Future<void>.delayed(const Duration(seconds: 2));
    }
  }

  void close() {
    _closed = true;
    _client.close();
  }
}
