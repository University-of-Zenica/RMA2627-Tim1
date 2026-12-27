import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lostly/services/lostly_api_service.dart';

Map<String, dynamic> _report(String id, String type, String title) => {
  'id': id,
  'type': type,
  'title': title,
};

Map<String, dynamic> _match({String status = 'new'}) => {
  'requestStatus': 'PENDING',
  'id': 'match-1',
  'score': .87,
  'similarityScore': 87,
  'status': status,
  'lostItem': _report('lost-1', 'LOST', 'Novčanik'),
  'foundItem': _report('found-1', 'FOUND', 'Pronađeni novčanik'),
  'matchReasons': [
    {'criterion': 'category', 'matched': true, 'detail': 'Ista kategorija'},
  ],
};

void main() {
  test('match APIs parse results and use details and dismiss routes', () async {
    final requests = <String>[];
    final api = LostlyApiService(
      client: MockClient((request) async {
        requests.add(
          '${request.method} ${request.url.path}?${request.url.query}',
        );
        final data = switch ('${request.method} ${request.url.path}') {
          'GET /api/matches' => {
            'lostItems': [
              {'id': 'lost-1', 'title': 'Novčanik', 'matchCount': 1},
            ],
            'foundItems': [],
            'matches': [_match()],
          },
          'GET /api/matches/match-1' => {'match': _match()},
          'POST /api/matches/match-1/dismiss' => {'dismissed': true},
          _ => throw StateError('Unexpected request: ${request.url}'),
        };
        return http.Response(
          jsonEncode(data),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );

    final list = await api.getMatches(lostItemId: 'lost-1');
    final details = await api.getMatchDetails('match-1');
    await api.dismissMatch('match-1');

    expect(list.lostItems.single.matchCount, 1);
    expect(list.matches.single.similarityPercent, 87);
    expect(details.foundItem.title, 'Pronađeni novčanik');
    expect(details.requestStatus, 'PENDING');
    expect(requests, contains('GET /api/matches?lost_item_id=lost-1'));
    expect(requests, contains('GET /api/matches/match-1?'));
    expect(requests, contains('POST /api/matches/match-1/dismiss?'));
  });
}
