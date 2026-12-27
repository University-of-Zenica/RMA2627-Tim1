import 'dart:convert';

import 'package:postgres/postgres.dart';

import '../services/media_storage.dart';

import 'visibility_sql.dart';

class MatchRepository {
  MatchRepository(this._database, [MediaStorage? storage])
    : _storage = storage ?? MediaStorage.fromEnvironment();

  final Connection _database;
  final MediaStorage _storage;

  static final visibilityFilter =
      '''
    AND NOT EXISTS (SELECT 1 FROM users owner WHERE owner.user_id IN (lost.user_id, found.user_id) AND owner.suspended)
    AND COALESCE(lost.closed_reason, '') NOT IN ('MODERATION_REMOVED', 'STOLEN')
    AND COALESCE(found.closed_reason, '') NOT IN ('MODERATION_REMOVED', 'STOLEN')
    AND ${groupVisible('lost_group', 'lost', '\$1')}
    AND ${groupVisible('found_group', 'found', '\$1')}
    AND ${communityVisible('lost_community', 'lost', '\$1')}
    AND ${communityVisible('found_community', 'found', '\$1')}
  ''';

  /// The match belongs to the user's open lost report and both reports
  /// are visible to them. Expects the user id as \$1 and the match as `m`.
  static final _ownLostReport =
      '''EXISTS (
    SELECT 1 FROM item_reports lost
    JOIN item_reports found ON found.report_id = m.found_report_id
    LEFT JOIN communities lost_community ON lost_community.id = lost.community_id
    LEFT JOIN communities found_community ON found_community.id = found.community_id
    LEFT JOIN groups lost_group ON lost_group.group_id = lost.group_id
    LEFT JOIN groups found_group ON found_group.group_id = found.group_id
    WHERE lost.report_id = m.lost_report_id AND lost.user_id = \$1
      AND lost.status = 'OPEN' AND found.status = 'OPEN'
      $visibilityFilter
  )''';

  static final _matchSelect = '''
    SELECT m.match_id::text, m.similarity_score::float8, m.status,
      m.match_reasons,
      (SELECT c.conversation_id::text FROM conversations c
        WHERE c.related_match_id = m.match_id LIMIT 1),
      lost.report_id::text, lost.title, lost.created_at,
      lost.location_name, lost_category.name, lost.description, lost.colors,
      lost.occurred_on::text, lost.occurred_time,
      lost.location_lat::float8, lost.location_lng::float8,
      lost.community_id::text, lost_community.name,
      lost.community_event_id::text, lost_event.title, lost_user.name,
      found.report_id::text, found.title, found.created_at,
      found.location_name, found_category.name, found.description, found.colors,
      found.occurred_on::text, found.occurred_time,
      found.location_lat::float8, found.location_lng::float8,
      found.community_id::text, found_community.name,
      found.community_event_id::text, found_event.title, found_user.name,
      (SELECT p.photo_url FROM item_photos p WHERE p.report_id = lost.report_id
       ORDER BY p.position, p.created_at, p.photo_id LIMIT 1),
      (SELECT p.photo_url FROM item_photos p WHERE p.report_id = found.report_id
       ORDER BY p.position, p.created_at, p.photo_id LIMIT 1),
      pickup.status,
      found.user_id = \$1,
      pickup.message
    FROM matches m
    JOIN item_reports lost ON lost.report_id = m.lost_report_id
    JOIN item_reports found ON found.report_id = m.found_report_id
    LEFT JOIN pickup_requests pickup ON pickup.match_id = m.match_id
    JOIN users lost_user ON lost_user.user_id = lost.user_id
    JOIN users found_user ON found_user.user_id = found.user_id
    JOIN categories lost_category ON lost_category.category_id = lost.category_id
    JOIN categories found_category ON found_category.category_id = found.category_id
    LEFT JOIN communities lost_community ON lost_community.id = lost.community_id
    LEFT JOIN communities found_community ON found_community.id = found.community_id
    LEFT JOIN community_events lost_event
      ON lost_event.id = lost.community_event_id
    LEFT JOIN community_events found_event
      ON found_event.id = found.community_event_id
    LEFT JOIN groups lost_group ON lost_group.group_id = lost.group_id
    LEFT JOIN groups found_group ON found_group.group_id = found.group_id
  ''';

  static final _personalPendingMatches =
      '''
    SELECT m.match_id, m.similarity_score,
      CASE WHEN lost.user_id = \$1 THEN lost.report_id ELSE found.report_id END,
      CASE WHEN lost.user_id = \$1 THEN lost.title ELSE found.title END,
      CASE WHEN lost.user_id = \$1 THEN found.report_id ELSE lost.report_id END,
      CASE WHEN lost.user_id = \$1 THEN found.title ELSE lost.title END,
      CASE WHEN lost.user_id = \$1 THEN 'FOUND' ELSE 'LOST' END,
      CASE WHEN lost.user_id = \$1 THEN found.location_name ELSE lost.location_name END,
      CASE WHEN lost.user_id = \$1 THEN found_user.name ELSE lost_user.name END
    FROM matches m
    JOIN item_reports lost ON lost.report_id = m.lost_report_id
    JOIN item_reports found ON found.report_id = m.found_report_id
    JOIN users lost_user ON lost_user.user_id = lost.user_id
    JOIN users found_user ON found_user.user_id = found.user_id
    LEFT JOIN groups lost_group ON lost_group.group_id = lost.group_id
    LEFT JOIN groups found_group ON found_group.group_id = found.group_id
    LEFT JOIN communities lost_community ON lost_community.id = lost.community_id
    LEFT JOIN communities found_community ON found_community.id = found.community_id
    WHERE (lost.user_id = \$1 OR found.user_id = \$1)
      AND lost.status = 'OPEN' AND found.status = 'OPEN'
      AND NOT lost_user.suspended AND NOT found_user.suspended
      AND lower(m.status) IN ('pending', 'new', 'viewed', 'claimed')
      AND ${groupVisible('lost_group', 'lost', '\$1')}
      AND ${groupVisible('found_group', 'found', '\$1')}
      AND ${communityVisible('lost_community', 'lost', '\$1')}
      AND ${communityVisible('found_community', 'found', '\$1')}
  ''';

  Future<Map<String, Object?>> listForUser(
    String userId, {
    String? lostItemId,
    bool requestsOnly = false,
  }) async {
    if (requestsOnly) {
      return {'matches': await _readMatches(userId, requestsOnly: true)};
    }
    final reports = await _database.execute(
      '''SELECT report.report_id::text, report.title, report.type
        FROM item_reports report
        LEFT JOIN communities community ON community.id = report.community_id
        LEFT JOIN groups report_group ON report_group.group_id = report.group_id
        WHERE report.user_id = \$1 AND report.status = 'OPEN'
          AND ${communityVisible('community', 'report', '\$1')}
          AND ${groupVisible('report_group', 'report', '\$1')}
        ORDER BY report.created_at DESC, report.report_id''',
      parameters: [userId],
    );
    final matches = await _readMatches(userId);
    final counts = <Object?, int>{};
    for (final match in matches) {
      counts.update(
        match['ownedReportId'],
        (count) => count + 1,
        ifAbsent: () => 1,
      );
    }
    final items = [
      for (final row in reports)
        {
          'id': row[0],
          'title': row[1],
          'type': row[2],
          'matchCount': counts[row[0]] ?? 0,
        },
    ];
    return {
      'lostItems': items.where((item) => item['type'] == 'LOST').toList(),
      'foundItems': items.where((item) => item['type'] == 'FOUND').toList(),
      'matches': matches
          .where(
            (match) =>
                lostItemId == null || match['ownedReportId'] == lostItemId,
          )
          .toList(),
    };
  }

  Future<Map<String, Object?>?> details(String matchId, String userId) async {
    await _database.execute(
      '''UPDATE matches m SET status = 'viewed', updated_at = NOW()
        WHERE m.match_id = \$2 AND lower(m.status) IN ('new', 'pending')
          AND $_ownLostReport''',
      parameters: [userId, matchId],
    );
    final matches = await _readMatches(userId, matchId: matchId);
    return matches.isEmpty ? null : matches.first;
  }

  Future<bool> dismiss(String matchId, String userId) async {
    final result = await _database.execute(
      '''UPDATE matches m SET status = 'dismissed', updated_at = NOW()
        WHERE m.match_id = \$2 AND lower(m.status) <> 'dismissed'
          AND $_ownLostReport
        RETURNING m.match_id''',
      parameters: [userId, matchId],
    );
    return result.isNotEmpty;
  }

  Future<List<Map<String, Object?>>> _readMatches(
    String userId, {
    String? matchId,
    bool requestsOnly = false,
  }) async {
    final rows = await _database.execute(
      '''$_matchSelect
        WHERE (lost.user_id = \$1 OR found.user_id = \$1)
          AND found.status = 'OPEN'
          AND (
            (lost.status = 'OPEN' AND lower(m.status) <> 'dismissed')
            OR ((\$3::boolean OR \$2::uuid IS NOT NULL)
              AND found.user_id = \$1 AND pickup.status IS NOT NULL)
          )
          AND (\$2::uuid IS NULL OR m.match_id = \$2)
          AND (NOT \$3::boolean OR pickup.status = 'PENDING')
          $visibilityFilter
        ORDER BY
          (lost.community_event_id IS NOT NULL
            AND lost.community_event_id = found.community_event_id) DESC NULLS LAST,
          (lost.community_id IS NOT NULL
            AND lost.community_id = found.community_id) DESC NULLS LAST,
          m.similarity_score DESC, m.created_at DESC''',
      parameters: [userId, matchId, requestsOnly],
    );
    final matches = [for (final row in rows) _matchMap(row)];
    await _storage.resolveReportPhotos([
      for (final match in matches) ...[
        match['lostItem'] as Map<String, Object?>,
        match['foundItem'] as Map<String, Object?>,
      ],
    ]);
    return matches;
  }

  Map<String, Object?> _matchMap(ResultRow row) {
    final score = (row[1] as num?)?.toDouble();
    final isFinder = row[40] == true;
    final owned = isFinder ? 21 : 5;
    final candidate = isFinder ? 5 : 21;
    return {
      'id': row[0],
      'score': score,
      'similarityScore': score == null ? null : (score * 100).round(),
      'status': row[2],
      'matchReasons': _decodeReasons(row[3]),
      'conversationId': row[4],
      'lostItemId': row[5],
      'foundItemId': row[21],
      'lostItem': _itemMap(row, 5, 'LOST', row[37]),
      'foundItem': _itemMap(row, 21, 'FOUND', row[38]),
      'ownedReportId': row[owned],
      'ownedReportTitle': row[owned + 1],
      'candidateId': row[candidate],
      'candidateTitle': row[candidate + 1],
      'candidateType': isFinder ? 'LOST' : 'FOUND',
      'location': row[candidate + 3],
      'reporter': row[candidate + 15],
      'requestStatus': row[39],
      'isFinder': isFinder,
      'requestMessage': row[41],
    };
  }

  Map<String, Object?> _itemMap(
    ResultRow row,
    int offset,
    String type,
    Object? photoUrl,
  ) => {
    'id': row[offset],
    'type': type,
    'title': row[offset + 1],
    'createdAt': row[offset + 2]?.toString(),
    'location': row[offset + 3],
    'category': row[offset + 4],
    'description': row[offset + 5],
    'colors': row[offset + 6],
    'occurredOn': row[offset + 7],
    'occurredTime': row[offset + 8]?.toString(),
    'latitude': row[offset + 9],
    'longitude': row[offset + 10],
    'communityId': row[offset + 11],
    'communityName': row[offset + 12],
    'eventId': row[offset + 13],
    'eventTitle': row[offset + 14],
    'reporter': row[offset + 15],
    'photoUrl': photoUrl,
  };

  List<Map<String, Object?>> _decodeReasons(Object? value) {
    if (value == null) return const [];
    final decoded = value is String ? jsonDecode(value) : value;
    if (decoded is! List) {
      throw const FormatException('Match reasons must be a JSON array.');
    }
    return [
      for (final reason in decoded) Map<String, Object?>.from(reason as Map),
    ];
  }

  Future<Map<String, Object?>> getPendingSummary(String userId) async {
    final rows = await _database.execute(
      '''SELECT COUNT(DISTINCT m.match_id)::int
        FROM matches m
        JOIN item_reports lost ON lost.report_id = m.lost_report_id
        JOIN item_reports found ON found.report_id = m.found_report_id
        LEFT JOIN communities lost_community
          ON lost_community.id = lost.community_id
        LEFT JOIN communities found_community
          ON found_community.id = found.community_id
        LEFT JOIN groups lost_group ON lost_group.group_id = lost.group_id
        LEFT JOIN groups found_group ON found_group.group_id = found.group_id
        WHERE (lost.user_id = \$1 OR found.user_id = \$1)
          AND lost.status = 'OPEN' AND found.status = 'OPEN'
          AND lower(m.status) <> 'dismissed'
          $visibilityFilter''',
      parameters: [userId],
    );
    return {'count': rows.first[0], 'group': ''};
  }

  Future<List<Map<String, Object?>>> listPending(String userId) async {
    final rows = await _database.execute(
      '''$_personalPendingMatches
        ORDER BY m.similarity_score DESC, m.created_at DESC''',
      parameters: [userId],
    );
    return [
      for (final row in rows)
        {
          'id': row[0],
          'score': row[1],
          'ownedReportId': row[2],
          'ownedReportTitle': row[3],
          'candidateId': row[4],
          'candidateTitle': row[5],
          'candidateType': row[6],
          'location': row[7],
          'reporter': row[8],
        },
    ];
  }
}
