import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lostly/app/language.dart';
import 'package:lostly/models/lostly_user.dart';
import 'package:lostly/screens/chat_screen.dart';
import 'package:lostly/screens/home_screen.dart';
import 'package:lostly/services/lostly_api_service.dart';
import 'package:lostly/theme/theme.dart';

import 'support/memory_local_state_storage.dart';

Map<String, dynamic> _report({
  required String id,
  required String type,
  required String title,
}) => {
  'id': id,
  'type': type,
  'title': title,
  'category': 'Ključevi',
  'createdAt': '2026-12-13T10:00:00Z',
  'location': 'FER',
  'colors': ['black'],
  'reporter': 'Amra',
};

Map<String, dynamic> _match() => {
  'id': 'match-1',
  'score': .87,
  'similarityScore': 87,
  'status': 'new',
  'conversationId': null,
  'lostItemId': 'lost-1',
  'foundItemId': 'found-1',
  'lostItem': _report(id: 'lost-1', type: 'LOST', title: 'Moji ključevi'),
  'foundItem': _report(
    id: 'found-1',
    type: 'FOUND',
    title: 'Ključevi pronađeni u biblioteci',
  ),
  'matchReasons': [
    {'criterion': 'category', 'matched': true, 'detail': 'Ista kategorija'},
    {'criterion': 'color', 'matched': true, 'detail': 'Poklapa se boja'},
    {'criterion': 'date', 'matched': true, 'detail': 'Isti dan'},
    {
      'criterion': 'location',
      'matched': true,
      'detail': '350 m udaljenosti',
      'distanceMeters': 350,
    },
    {
      'criterion': 'description',
      'matched': true,
      'detail': '4 zajedničkih riječi',
      'words': ['metal', 'crni', 'privjesak', 'ključ'],
      'wordCount': 4,
    },
    {'criterion': 'community', 'matched': true, 'detail': 'Ista zajednica'},
  ],
};

void main() {
  testWidgets('Home opens match list, details and finder chat', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 920);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    var matchRequests = 0;
    final conversations = <Object?>[];
    final api = LostlyApiService(
      localStateStorage: MemoryLocalStateStorage(),
      client: MockClient((request) async {
        if (request.url.path == '/api/matches' && ++matchRequests == 1) {
          return http.Response('{"error":"Unavailable"}', 503);
        }
        final data = switch (request.url.path) {
          '/api/reports' => {'reports': []},
          '/api/conversations/unread' => {'count': 0},
          '/api/matches/summary' => {'count': 1, 'group': ''},
          '/api/matches' => {
            'lostItems': [
              {'id': 'lost-1', 'title': 'Moji ključevi', 'matchCount': 1},
            ],
            'matches': [_match()],
          },
          '/api/users/me/reports' => {
            'reports': [
              _report(id: 'lost-1', type: 'LOST', title: 'Moji ključevi'),
            ],
          },
          '/api/matches/match-1' => {'match': _match()},
          '/api/conversations' => () {
            expect(request.method, 'POST');
            conversations.add(jsonDecode(request.body));
            return {
              'conversation': {
                'id': 'conversation-1',
                'name': 'Amra',
                'itemTitle': 'Ključevi pronađeni u biblioteci',
                'isFound': true,
                'unread': 0,
              },
            };
          }(),
          '/api/conversations/conversation-1/messages' => {'messages': []},
          _ => throw StateError('Unexpected request: ${request.url}'),
        };
        return http.Response(
          jsonEncode(data),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: LostlyTheme.dark,
        builder: (_, child) =>
            LostlyLanguageScope(language: 'en', child: child!),
        home: HomeScreen(
          user: const LostlyUser(
            id: 'me',
            name: 'Me',
            email: 'me@example.test',
          ),
          apiService: api,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 possible match'));
    await tester.pumpAndSettle();

    expect(find.text('Matches are unavailable right now.'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Matches'), findsOneWidget);
    expect(find.text('Ključevi pronađeni u biblioteci'), findsOneWidget);
    expect(find.text('8'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('Same group, community'), findsOneWidget);

    await tester.tap(find.text('Ključevi pronađeni u biblioteci'));
    await tester.pumpAndSettle();
    expect(find.text('Possible match'), findsOneWidget);
    expect(find.text('350 m away'), findsOneWidget);
    await tester.tap(find.text('Message'));
    await tester.pumpAndSettle();

    expect(conversations, [
      {'matchId': 'match-1'},
    ]);
    expect(find.byType(ChatScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
