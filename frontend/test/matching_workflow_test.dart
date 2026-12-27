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

Map<String, Object?> _match(String? status) => {
  'id': 'match-1',
  'isFinder': true,
  'status': status == null ? 'new' : 'claimed',
  'similarityScore': 90,
  'requestStatus': status,
  if (status != null) 'requestMessage': 'Scratch on the clasp',
  'lostItem': {
    'id': 'lost-1',
    'title': 'Missing wallet',
    'type': 'LOST',
    'description': 'Black leather wallet',
  },
  'foundItem': {'id': 'found-1', 'title': 'Found wallet', 'type': 'FOUND'},
};

Map<String, Object?> _ownedFoundReport() => {
  'id': 'found-1',
  'title': 'Found wallet',
  'type': 'FOUND',
  'category': 'Wallets',
  'reporter': 'Finder',
  'createdAt': '2026-12-27T10:00:00Z',
  'status': 'OPEN',
  'matchCount': 1,
};

Map<String, Object?> _legacyReportMatch(String? status) => {
  'id': 'match-1',
  'title': 'Missing wallet',
  'reporter': 'Owner',
  'location': 'Museum',
  'score': .90,
  'status': status == null ? 'new' : 'claimed',
  'requestStatus': status,
  'requester': 'Owner',
  if (status != null) 'requestMessage': 'Scratch on the clasp',
};

Widget _app(Widget home) => MaterialApp(
  theme: LostlyTheme.light,
  builder: (_, child) => LostlyLanguageScope(language: 'en', child: child!),
  home: home,
);

void main() {
  for (final (hasLostReport, legacy) in [
    (false, false),
    (true, false),
    (false, true),
    (true, true),
  ]) {
    testWidgets(
      'home shows both report directions (own lost report: $hasLostReport, legacy API: $legacy)',
      (tester) async {
        final requestStatus = hasLostReport ? 'PENDING' : null;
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
                if (!legacy)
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
                  if (!legacy) _match(requestStatus),
                ],
              },
              '/api/users/me/reports' => {
                'reports': [_ownedFoundReport()],
              },
              '/api/reports/found-1/matches' => {
                'matches': [_legacyReportMatch(requestStatus)],
              },
              '/api/matches/match-1' => {'match': _match(requestStatus)},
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
        expect(
          find.text(legacy ? 'Museum' : 'Black leather wallet'),
          findsOneWidget,
        );
        expect(
          find.text(hasLostReport ? 'Accept' : 'Awaiting request'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  for (final (accept, legacy) in [
    (false, false),
    (true, false),
    (false, true),
    (true, true),
  ]) {
    testWidgets(
      'exact request can be ${accept ? 'accepted' : 'declined'} (legacy API with existing chat: $legacy)',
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
              '/api/conversations' => {
                'conversations': [
                  if (legacy)
                    {
                      'id': 'chat-1',
                      'name': 'Owner',
                      'itemTitle': 'Found wallet',
                      'isFound': true,
                      'unread': 0,
                      'pickupStatus': status,
                    },
                ],
              },
              '/api/conversations/chat-1/messages' => {'messages': []},
              '/api/conversations/unread' => {'count': 0},
              '/api/matches' => {
                if (legacy) 'lostItems': [],
                'matches': [if (!legacy && status == 'PENDING') _match(status)],
              },
              '/api/users/me/reports' => {
                'reports': [_ownedFoundReport()],
              },
              '/api/reports/found-1/matches' => {
                'matches': [_legacyReportMatch(status)],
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
        expect(find.text('Missing wallet'), findsOneWidget);
        if (legacy) expect(find.text('Owner'), findsNothing);
        await tester.tap(find.text('Missing wallet'));
        await tester.pumpAndSettle();
        expect(find.byType(MatchDetailsScreen), findsOneWidget);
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

  for (final (size, scale) in [
    (const Size(320, 1050), 1.45),
    (const Size(720, 900), 1.0),
  ]) {
    testWidgets('match cards have space between them at $size, text $scale', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final first = _match(null);
      final second = {
        ...first,
        'id': 'match-2',
        'lostItem': {
          'id': 'lost-2',
          'type': 'LOST',
          'title': 'A long lost item title that needs to wrap on a phone',
          'eventTitle':
              'A long community event name that should never overflow',
        },
        'matchReasons': [
          {'criterion': 'event', 'matched': true, 'detail': 'Same event'},
        ],
      };
      final api = LostlyApiService(
        client: MockClient(
          (request) async => http.Response(
            jsonEncode({
              'lostItems': [],
              'foundItems': [
                {
                  'id': 'found-1',
                  'title': 'Found wallet',
                  'type': 'FOUND',
                  'matchCount': 2,
                },
              ],
              'matches': [first, second],
            }),
            200,
          ),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: LostlyTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: LostlyLanguageScope(language: 'en', child: child!),
          ),
          home: MatchesScreen(api: api),
        ),
      );
      await tester.pumpAndSettle();
      final firstCard = find.byKey(const ValueKey('match-card-match-1'));
      final secondCard = find.byKey(const ValueKey('match-card-match-2'));
      await tester.ensureVisible(secondCard);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(secondCard).top - tester.getRect(firstCard).bottom,
        greaterThanOrEqualTo(15),
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final (size, scale, wide) in [
    (const Size(390, 820), 1.0, false),
    (const Size(720, 900), 1.0, true),
    (const Size(280, 460), 2.0, false),
  ]) {
    testWidgets(
      'match details separate cards and actions at $size, text $scale',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final api = LostlyApiService(
          client: MockClient(
            (request) async =>
                http.Response(jsonEncode({'match': _match('PENDING')}), 200),
          ),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: LostlyTheme.dark,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: LostlyLanguageScope(language: 'en', child: child!),
            ),
            home: MatchDetailsScreen(api: api, matchId: 'match-1'),
          ),
        );
        await tester.pumpAndSettle();
        final lost = tester.getRect(
          find.byKey(const ValueKey('match-lost-card')),
        );
        final found = tester.getRect(
          find.byKey(const ValueKey('match-found-card')),
        );
        expect(
          wide ? found.left - lost.right : found.top - lost.bottom,
          greaterThanOrEqualTo(12),
        );
        final proof = find.byKey(const ValueKey('match-proof-card'));
        final bannerFinder = find.byKey(const ValueKey('match-request-banner'));
        await tester.scrollUntilVisible(bannerFinder, 80);
        await tester.pumpAndSettle();
        final scrollPosition = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        final bannerBottom =
            tester.getRect(bannerFinder).bottom + scrollPosition.pixels;
        await tester.scrollUntilVisible(proof, 80);
        await tester.pumpAndSettle();
        expect(
          tester.getRect(proof).top + scrollPosition.pixels - bannerBottom,
          greaterThanOrEqualTo(15),
        );
        final message = find.ancestor(
          of: find.text('Message'),
          matching: find.byWidgetPredicate(
            (widget) => widget is OutlinedButton,
          ),
        );
        if (scale > 1.5) {
          await tester.scrollUntilVisible(message, 120);
          await tester.pumpAndSettle();
        }
        final accept = tester.getRect(
          find.widgetWithText(FilledButton, 'Accept'),
        );
        final decline = tester.getRect(
          find.widgetWithText(OutlinedButton, 'Decline'),
        );
        final messageRect = tester.getRect(message);
        expect(
          messageRect.top -
              (accept.bottom > decline.bottom ? accept.bottom : decline.bottom),
          greaterThanOrEqualTo(11),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
