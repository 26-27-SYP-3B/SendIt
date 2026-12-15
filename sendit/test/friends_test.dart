import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sendit/profile/driver_profile.dart';
import 'package:sendit/profile/profile_card.dart';
import 'package:sendit/social/find_friends_page.dart';
import 'package:sendit/social/friends.dart';
import 'package:sendit/social/social_api.dart';
import 'package:sendit/social/social_controller.dart';

const _ben = {'id': 'user_ben', 'name': 'Ben'};
const _chris = {'id': 'user_chris', 'name': 'Chris'};
const _chrisRelationshipId = 'c0000000000000000000000000000000';
const _benRelationshipId = 'b0000000000000000000000000000000';

class _SocialClient extends http.BaseClient {
  final _events = StreamController<List<int>>();
  bool incoming = true;
  bool outgoing = false;
  bool friends = false;

  void signalChange() => _events.add(utf8.encode('{}\n'));

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.headers['Authorization'] != 'Bearer jwt') {
      throw StateError('Missing session token');
    }
    final Object result;
    switch ((request.method, request.url.path)) {
      case ('GET', '/events'):
        return http.StreamedResponse(_events.stream, 200);
      case ('PUT', '/driver'):
        result = {};
      case ('GET', '/overview'):
        result = {
          'incoming': [
            if (incoming) {..._chris, 'relationshipId': _chrisRelationshipId},
          ],
          'outgoing': [
            if (outgoing) {..._ben, 'relationshipId': _benRelationshipId},
          ],
          'friends': [
            if (friends) {..._chris, 'relationshipId': _chrisRelationshipId},
          ],
          'discoverable': [
            if (!outgoing) _ben,
            if (!incoming && !friends) _chris,
          ],
        };
      case ('GET', '/drivers'):
        result = switch (request.url.queryParameters['q']) {
          'Ben' => [_ben],
          'Chris' => [_chris],
          _ => [],
        };
      case ('POST', '/friends/user_ben'):
        outgoing = true;
        result = {};
      case ('PATCH', '/friends/user_chris/$_chrisRelationshipId'):
        incoming = false;
        final body = jsonDecode((request as http.Request).body) as Json;
        friends = body['accept'] as bool;
        result = {};
      case ('DELETE', '/friends/user_chris/$_chrisRelationshipId'):
        friends = false;
        result = {};
      default:
        throw StateError('Unexpected request ${request.method} ${request.url}');
    }

    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(result))),
      200,
    );
  }

  @override
  void close() {
    unawaited(_events.close());
    super.close();
  }
}

class _HangingSearchClient extends http.BaseClient {
  bool aborted = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    await (request as http.AbortableRequest).abortTrigger;
    aborted = true;
    throw http.RequestAbortedException(request.url);
  }
}

void main() {
  testWidgets('Eine hängende Suche wird nach dem Timeout abgebrochen', (
    tester,
  ) async {
    final client = _HangingSearchClient();
    final api = SocialApi(
      Uri.parse('https://sendit.example'),
      () async => 'jwt',
      client: client,
    );
    final timedOut = expectLater(
      api.findDrivers('Ben'),
      throwsA(isA<TimeoutException>()),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    await timedOut;
    expect(client.aborted, isTrue);
    api.close();
  });

  testWidgets('Sendet und beantwortet Anfragen aus dem Fahrerprofil', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final client = _SocialClient();
    final social = SocialController(
      SocialApi(
        Uri.parse('https://sendit.example'),
        () async => 'jwt',
        client: client,
      ),
      'user_anna',
      'Anna',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProfileCard(
            profile: const DriverProfile(name: 'Anna'),
            onSave: (_) async => true,
            friends: FriendsInProfile(social: social),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(social.error, isNull);
    expect(social.overview?.incoming.length, 1);
    final addFriends = find.bySemanticsLabel(
      'Freunde hinzufügen, eine eingegangene Anfrage',
    );
    expect(
      tester.getSemantics(addFriends).label,
      'Freunde hinzufügen, eine eingegangene Anfrage',
    );
    await tester.tap(find.text('Freunde hinzufügen'));
    await tester.pumpAndSettle();
    expect(find.text('Eingegangene Anfragen'), findsOneWidget);
    expect(find.text('Fahrer entdecken'), findsOneWidget);

    final search = find.byType(CupertinoSearchTextField);
    await tester.enterText(search, 'Chris');
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.text('Suchergebnisse'), findsOneWidget);
    expect(find.text('Eingegangene Anfragen'), findsNothing);

    await tester.tap(find.text('Ablehnen'));
    await tester.pumpAndSettle();
    expect(find.text('Hinzufügen'), findsOneWidget);
    await tester.tap(find.byIcon(CupertinoIcons.xmark_circle_fill));
    await tester.pumpAndSettle();
    expect(find.text('Eingegangene Anfragen'), findsNothing);
    expect(find.text('Fahrer entdecken'), findsOneWidget);
    expect(find.text('Chris'), findsOneWidget);

    await tester.enterText(search, 'Ben');
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    await tester.tap(find.text('Hinzufügen'));
    await tester.pumpAndSettle();
    expect(find.text('Anfrage gesendet'), findsOneWidget);
    await tester.tap(find.byIcon(CupertinoIcons.xmark_circle_fill));
    await tester.pumpAndSettle();
    expect(find.text('Gesendete Anfragen'), findsOneWidget);
    await expectLater(tester, meetsGuideline(textContrastGuideline));

    client.incoming = true;
    client.signalChange();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Annehmen'));
    await tester.pumpAndSettle();
    expect(find.text('Eingegangene Anfragen'), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Chris'), findsOneWidget);
    await tester.tap(find.byTooltip('Chris als Freund entfernen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Entfernen'));
    await tester.pumpAndSettle();
    expect(find.text('Chris'), findsNothing);
    expect(
      find.text('Du hast noch keine Freunde hinzugefügt.'),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    social.dispose();
    await tester.pump();
    semantics.dispose();
  });

  testWidgets('iOS-Suche bleibt mit großer Schrift bedienbar', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final semantics = tester.ensureSemantics();

    final client = _SocialClient();
    final social = SocialController(
      SocialApi(
        Uri.parse('https://sendit.example'),
        () async => 'jwt',
        client: client,
      ),
      'user_anna',
      'Anna',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          platform: TargetPlatform.iOS,
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.deepPurple,
            brightness: Brightness.dark,
          ),
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: FindFriendsPage(social: social),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel('Anfrage von Chris annehmen'), findsOneWidget);
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

    await tester.enterText(find.byType(CupertinoSearchTextField), 'Chris');
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.bySemanticsLabel('Suche löschen'), findsOneWidget);
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));

    await tester.enterText(find.byType(CupertinoSearchTextField), 'Zora');
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    final empty = find.text('Keine Fahrer für „Zora“ gefunden.');
    expect(empty, findsOneWidget);
    expect(
      DefaultTextStyle.of(tester.element(empty)).style.decoration,
      isNot(TextDecoration.underline),
    );
    await expectLater(tester, meetsGuideline(textContrastGuideline));

    await tester.pumpWidget(const SizedBox.shrink());
    social.dispose();
    await tester.pump();
    semantics.dispose();
  });
}
