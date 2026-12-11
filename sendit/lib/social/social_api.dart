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

class Conversation {
  Conversation.fromJson(Json json)
    : driver = Driver.fromJson(json),
      unread = json['unread'] as int,
      latest = (json['latest'] as Json?)?['text'] as String?,
      lastSentAt = (json['latest'] as Json?)?['sentAt'] as int?;

  final Driver driver;
  final int unread;
  final String? latest;
  final int? lastSentAt;
}

class SocialOverview {
  SocialOverview.fromJson(Json json)
    : friends = (json['friends'] as List)
          .cast<Json>()
          .map(Conversation.fromJson)
          .toList(),
      incoming = (json['incoming'] as List)
          .cast<Json>()
          .map(Driver.fromJson)
          .toList(),
      outgoing = (json['outgoing'] as List)
          .cast<Json>()
          .map(Driver.fromJson)
          .toList();

  final List<Conversation> friends;
  final List<Driver> incoming;
  final List<Driver> outgoing;

  int get unread => friends.fold(0, (total, friend) => total + friend.unread);

  String relationship(String peer) {
    if (friends.any((friend) => friend.driver.id == peer)) return 'friends';
    if (incoming.any((driver) => driver.id == peer)) return 'incoming';
    if (outgoing.any((driver) => driver.id == peer)) return 'outgoing';
    return 'available';
  }
}

class ChatMessage {
  ChatMessage.fromJson(Json json)
    : id = json['id'] as int,
      sender = json['sender'] as String,
      text = json['text'] as String,
      sentAt = DateTime.fromMillisecondsSinceEpoch(json['sentAt'] as int);

  final int id;
  final String sender;
  final String text;
  final DateTime sentAt;
}

class SocialException implements Exception {
  const SocialException(this.code);

  final String code;

  String get message => switch (code) {
    'not_friends' => 'Dieser Chat ist nur für Freunde verfügbar.',
    'incoming_request' =>
      'Diese Person hat dir bereits eine Anfrage geschickt.',
    'request_unavailable' => 'Diese Anfrage ist nicht mehr verfügbar.',
    'driver_not_found' => 'Dieses Fahrerprofil ist nicht mehr verfügbar.',
    'profile_missing' => 'Dein Fahrerprofil wird noch eingerichtet. Bitte versuche es gleich erneut.',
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
  bool _closed = false;

  Future<http.Request> _request(
    String method,
    String path, {
    Map<String, String>? query,
    Json? body,
  }) async {
    final token = await _token().timeout(const Duration(seconds: 10));
    final prefix = _baseUrl.path.replaceFirst(RegExp(r'/+$'), '');
    final uri = _baseUrl.replace(path: '$prefix/$path', queryParameters: query);
    final request = http.Request(method, uri)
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
    final request = await _request(method, path, query: query, body: body);
    final response = await _client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 10));
    final value = jsonDecode(utf8.decode(response.bodyBytes));
    if (response.statusCode != 200) {
      throw SocialException((value as Json)['error'] as String);
    }
    return value;
  }

  Future<void> saveDriver(String name) async {
    await _json('PUT', 'driver', body: {'name': name});
  }

  Future<SocialOverview> overview() async =>
      SocialOverview.fromJson(await _json('GET', 'overview') as Json);

  Future<List<Driver>> search(String query) async =>
      (await _json('GET', 'drivers', query: {'q': query}) as List)
          .cast<Json>()
          .map(Driver.fromJson)
          .toList();

  Future<void> request(String peer) async {
    await _json('POST', 'friends/$peer');
  }

  Future<void> respond(String peer, {required bool accept}) async {
    await _json('PATCH', 'friends/$peer', body: {'accept': accept});
  }

  Future<void> remove(String peer) async {
    await _json('DELETE', 'friends/$peer');
  }

  Future<List<ChatMessage>> messages(String peer, {required int after}) async =>
      (await _json('GET', 'chat/$peer', query: {'after': '$after'}) as List)
          .cast<Json>()
          .map(ChatMessage.fromJson)
          .toList();

  Future<void> send(String peer, String text, String clientId) async {
    await _json(
      'POST',
      'chat/$peer',
      body: {'text': text, 'clientId': clientId},
    );
  }

  Future<void> markRead(String peer, int through) async {
    await _json('POST', 'chat/$peer/read', body: {'through': through});
  }

  Stream<bool> watch() async* {
    while (!_closed) {
      try {
        final request = await _request('GET', 'events');
        final response = await _client
            .send(request)
            .timeout(const Duration(seconds: 10));
        if (response.statusCode != 200) {
          await response.stream.drain<void>();
          throw const SocialException('unavailable');
        }
        await for (final line
            in response.stream
                .transform(utf8.decoder)
                .transform(const LineSplitter())
                .timeout(const Duration(seconds: 22))) {
          if (line.isNotEmpty) yield true;
        }
      } catch (_) {
        if (!_closed) yield false;
        await Future<void>.delayed(const Duration(seconds: 2));
      }
    }
  }

  void close() {
    _closed = true;
    _client.close();
  }
}
