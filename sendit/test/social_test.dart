import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sendit/social/chat.dart';
import 'package:sendit/social/friends.dart';
import 'package:sendit/social/find_friends_page.dart';
import 'package:sendit/social/social_api.dart';
import 'package:sendit/social/social_controller.dart';

const _driver = {
  'id': 'user_ben',
  'name': 'Benjamin Beispiel',
  'relationshipId': 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
};
const _firstMessage = {
  'id': 1,
  'sender': 'user_ben',
  'text': 'Hallo, fährst du mit?',
  'sentAt': 1796283600000,
};

class _SocialClient extends http.BaseClient {
  final events = StreamController<List<int>>();
  final messages = <Map<String, Object>>[];
  bool pending = true;
  bool friends = false;
  bool outgoing = false;
  int readThrough = 0;

  void signalChange() => events.add(utf8.encode('{}\n'));

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    if (path == '/events') {
      signalChange();
      return http.StreamedResponse(events.stream, 200);
    }

    final Object result;
    if (path == '/overview') {
      result = {
        'incoming': pending ? [_driver] : [],
        'outgoing': outgoing ? [_driver] : [],
        'friends': friends
            ? [
                {
                  ..._driver,
                  'unread': messages.where((item) {
                    return item['sender'] == 'user_ben' &&
                        (item['id'] as int) > readThrough;
                  }).length,
                  'latest': messages.isEmpty ? null : messages.last,
                },
              ]
            : [],
      };
    } else if (path == '/friends/user_ben/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' &&
        request.method == 'PATCH') {
      pending = false;
      friends = true;
      result = {};
    } else if (path == '/friends/user_ben/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' &&
        request.method == 'DELETE') {
      outgoing = false;
      result = {};
    } else if (path == '/chat/user_ben/read') {
      final body = jsonDecode((request as http.Request).body) as Json;
      readThrough = body['through'] as int;
      signalChange();
      result = {};
    } else if (path == '/chat/user_ben' && request.method == 'GET') {
      final after = int.parse(request.url.queryParameters['after']!);
      result = messages.where((item) => (item['id'] as int) > after).toList();
    } else {
      result = {};
    }
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(result))),
      200,
    );
  }

  @override
  void close() {
    unawaited(events.close());
    super.close();
  }
}

SocialController _controller(_SocialClient client) => SocialController(
  SocialApi(
    Uri.parse('https://sendit.example'),
    () async => 'jwt',
    client: client,
  ),
  'user_anna',
  'Anna',
);

Widget _app(Widget body, {double textScale = 1}) => MaterialApp(
  theme: ThemeData(platform: TargetPlatform.iOS),
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  supportedLocales: const [Locale('de')],
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: body,
);

void main() {
  testWidgets('friend request can be accepted at 200% text size', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 650));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final client = _SocialClient();
    final social = _controller(client);
    await tester.pumpWidget(
      _app(FindFriendsPage(social: social), textScale: 2),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      find.bySemanticsLabel('Anfrage von Benjamin Beispiel annehmen'),
      findsOneWidget,
    );
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await tester.tap(find.text('Annehmen'));
    await tester.pumpAndSettle();

    expect(client.friends, isTrue);
    expect(find.text('Eingegangene Anfragen'), findsNothing);
    await tester.pumpWidget(
      _app(Scaffold(body: FriendsInProfile(social: social)), textScale: 2),
    );
    await tester.pumpAndSettle();
    expect(find.text('Benjamin Beispiel'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    social.dispose();
    await tester.pump();
  });

  testWidgets('sent friend request can be withdrawn', (tester) async {
    final client = _SocialClient()
      ..pending = false
      ..outgoing = true;
    final social = _controller(client);
    await tester.pumpWidget(_app(FindFriendsPage(social: social)));
    await tester.pumpAndSettle();

    expect(find.text('Gesendete Anfragen'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Anfrage an Benjamin Beispiel zurückziehen'),
      findsOneWidget,
    );
    await tester.tap(find.text('Zurückziehen'));
    await tester.pumpAndSettle();

    expect(client.outgoing, isFalse);
    expect(find.text('Gesendete Anfragen'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    social.dispose();
    await tester.pump();
  });

  testWidgets('chat marks messages read and updates while open', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 650));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final client = _SocialClient()
      ..pending = false
      ..friends = true
      ..messages.add(_firstMessage);
    final social = _controller(client);

    await tester.pumpWidget(
      _app(Scaffold(body: ChatList(social: social)), textScale: 2),
    );
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(RegExp('1 ungelesene Nachricht')),
      findsOneWidget,
    );
    expect(client.readThrough, 0);

    await tester.tap(find.text('Benjamin Beispiel'));
    await tester.pumpAndSettle();
    final firstText = find.text(_firstMessage['text'] as String);
    expect(firstText, findsOneWidget);
    expect(client.readThrough, 1);

    final localizations = MaterialLocalizations.of(tester.element(firstText));
    final firstDay = DateTime.fromMillisecondsSinceEpoch(
      _firstMessage['sentAt'] as int,
    );
    final firstHeading = find.text(localizations.formatFullDate(firstDay));
    expect(firstHeading, findsOneWidget);
    expect(
      tester.getTopLeft(firstHeading).dy,
      lessThan(tester.getTopLeft(firstText).dy),
    );

    client.messages.add({..._firstMessage, 'id': 2, 'text': 'Bis später!'});
    client.signalChange();
    await tester.pumpAndSettle();
    expect(find.text('Bis später!'), findsOneWidget);
    expect(firstHeading, findsOneWidget);
    expect(client.readThrough, 2);

    final nextDay = DateTime(
      firstDay.year,
      firstDay.month,
      firstDay.day + 1,
      10,
    );
    client.messages.add({
      ..._firstMessage,
      'id': 3,
      'text': 'Guten Morgen!',
      'sentAt': nextDay.millisecondsSinceEpoch,
    });
    client.signalChange();
    await tester.pumpAndSettle();
    final nextHeading = find.text(localizations.formatFullDate(nextDay));
    final nextText = find.text('Guten Morgen!');
    expect(nextHeading, findsOneWidget);
    expect(
      tester.getTopLeft(nextHeading).dy,
      lessThan(tester.getTopLeft(nextText).dy),
    );
    expect(client.readThrough, 3);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('ungelesene Nachricht')), findsNothing);
    expect(nextText, findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    social.dispose();
    await tester.pump();
  });
}
