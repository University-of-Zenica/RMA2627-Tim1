import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lostly/app/language.dart';
import 'package:lostly/components/pickup_request.dart';
import 'package:lostly/models/lostly_user.dart';
import 'package:lostly/screens/chat_list_screen.dart';
import 'package:lostly/screens/chat_screen.dart';
import 'package:lostly/screens/home_screen.dart';
import 'package:lostly/screens/matches_screen.dart';
import 'package:lostly/services/lostly_api_service.dart';
import 'package:lostly/theme/theme.dart';

import 'support/memory_local_state_storage.dart';

const _user = LostlyUser(id: 'finder', name: 'Finder', email: 'f@example.test');

Map<String, Object?> _match(String status) => {
  'id': 'match-1',
  'isFinder': true,
  'status': 'claimed',
  'similarityScore': 90,
  'requestStatus': status,
  'requestMessage': 'Scratch on the clasp',
  'lostItem': {
    'id': 'lost-1',
    'title': 'Missing wallet',
    'type': 'LOST',
    'description': 'Black leather wallet',
  },
  'foundItem': {'id': 'found-1', 'title': 'Found wallet', 'type': 'FOUND'},
};

Widget _app(Widget home) => MaterialApp(
  theme: LostlyTheme.light,
  builder: (_, child) => LostlyLanguageScope(language: 'en', child: child!),
  home: home,
);

void main() {
  for (final hasLostReport in [false, true]) {
    testWidgets(
      'home shows the matching lost report to a finder (own lost report: $hasLostReport)',
      (tester) async {
        final api = LostlyApiService(
          localStateStorage: MemoryLocalStateStorage(),
          client: MockClient((request) async {
            final data = switch (request.url.path) {
              '/api/reports' => {'reports': [], 'count': 0},
              '/api/matches/summary' => {
                'count': hasLostReport ? 2 : 1,
                'group': '',
              },
              '/api/matches' => {
                'lostItems': [
                  if (hasLostReport)
                    {
                      'id': 'lost-2',
                      'title': 'My missing keys',
                      'type': 'LOST',
                      'matchCount': 1,
                    },
                ],
                'foundItems': [
                  {
                    'id': 'found-1',
                    'title': 'Found wallet',
                    'type': 'FOUND',
                    'matchCount': 1,
                  },
                ],
                'matches': [
                  if (hasLostReport)
                    {
                      'id': 'match-2',
                      'similarityScore': 80,
                      'status': 'new',
                      'lostItem': {
                        'id': 'lost-2',
                        'title': 'My missing keys',
                        'type': 'LOST',
                      },
                      'foundItem': {
                        'id': 'found-2',
                        'title': 'Found keys',
                        'type': 'FOUND',
                      },
                    },
                  _match('PENDING'),
                ],
              },
              '/api/matches/match-1' => {'match': _match('PENDING')},
              _ => {'count': 0},
            };
            return http.Response(jsonEncode(data), 200);
          }),
        );
        await tester.pumpWidget(_app(HomeScreen(user: _user, apiService: api)));
        await tester.pumpAndSettle();
        final banner = find.text(
          hasLostReport ? '2 possible matches' : '1 possible match',
        );
        await tester.ensureVisible(banner);
        await tester.tap(banner);
        await tester.pumpAndSettle();
        expect(find.text('Missing wallet'), findsOneWidget);
        if (hasLostReport) {
          expect(find.text('Found keys'), findsOneWidget);
          await tester.tap(find.text('Found wallet'));
          await tester.pumpAndSettle();
          expect(find.text('Found keys'), findsNothing);
        }
        await tester.tap(find.text('Missing wallet'));
        await tester.pumpAndSettle();
        expect(find.byType(MatchDetailsScreen), findsOneWidget);
        expect(find.text('Black leather wallet'), findsOneWidget);
        expect(find.text('Accept'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  for (final accept in [false, true]) {
    testWidgets(
      'requests without a conversation can be ${accept ? 'accepted' : 'declined'}',
      (tester) async {
        var status = 'PENDING';
        Map<String, dynamic>? answer;
        final api = LostlyApiService(
          client: MockClient((request) async {
            final data = switch (request.url.path) {
              '/api/conversations' when request.method == 'POST' => {
                'conversation': {
                  'id': 'chat-1',
                  'name': 'Owner',
                  'itemTitle': 'Found wallet',
                  'isFound': true,
                  'unread': 0,
                },
              },
              '/api/conversations' => {'conversations': []},
              '/api/conversations/chat-1/messages' => {'messages': []},
              '/api/conversations/unread' => {'count': 0},
              '/api/matches' => {
                'matches': [if (status == 'PENDING') _match(status)],
              },
              '/api/matches/match-1' => {'match': _match(status)},
              '/api/reports/found-1/pickup/answer' => () {
                answer = jsonDecode(request.body) as Map<String, dynamic>;
                status = accept ? 'ACCEPTED' : 'REJECTED';
                return {'answered': true};
              }(),
              _ => throw StateError('Unexpected request: ${request.url}'),
            };
            return http.Response(jsonEncode(data), 200);
          }),
        );
        await tester.pumpWidget(
          _app(ChatListScreen(user: _user, apiService: api)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Zahtjevi'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Missing wallet'));
        await tester.pumpAndSettle();
        expect(find.text('Scratch on the clasp'), findsOneWidget);
        await tester.tap(find.text(accept ? 'Accept' : 'Decline'));
        await tester.pumpAndSettle();
        expect(answer, {'matchId': 'match-1', 'accept': accept});
        if (accept) {
          expect(find.byType(ChatScreen), findsOneWidget);
          await tester.pageBack();
          await tester.pumpAndSettle();
        }
        expect(find.text('Accept'), findsNothing);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('No requests.'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'pickup buttons have equal dimensions and stack at large text sizes',
    (tester) async {
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                child: PickupAnswerButtons(onAnswer: (_) {}),
              ),
            ),
          ),
        ),
      );
      expect(
        tester.getSize(find.byType(OutlinedButton)),
        tester.getSize(find.byType(FilledButton)),
      );
      final decline = tester.getRect(find.byType(OutlinedButton));
      final accept = tester.getRect(find.byType(FilledButton));
      expect(decline.top, accept.top);
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Center(
              child: SizedBox(
                width: 220,
                child: MediaQuery(
                  data: const MediaQueryData(textScaler: TextScaler.linear(2)),
                  child: PickupAnswerButtons(onAnswer: (_) {}),
                ),
              ),
            ),
          ),
        ),
      );
      expect(
        tester.getRect(find.byType(FilledButton)).bottom,
        lessThan(tester.getRect(find.byType(OutlinedButton)).top),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
