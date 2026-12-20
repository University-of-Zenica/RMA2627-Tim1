import 'dart:convert';
import 'dart:math';

import 'package:postgres/postgres.dart';

import '../models/report_submission.dart';
import '../services/matching_service.dart';
import '../services/media_storage.dart';

import 'visibility_sql.dart';

class ReportRepository {
  ReportRepository(this._database, this._storage);

  final Connection _database;
  final MediaStorage _storage;
  final _matching = const MatchingService();

  Future<List<Map<String, Object?>>> publicationOptions(String userId) async {
    final rows = await _database.execute(
      '''SELECT c.id::text, c.name
      FROM community_members cm JOIN communities c ON c.id = cm.community_id
      WHERE cm.user_id = \$1
      ORDER BY c.name, c.id''',
      parameters: [userId],
    );
    return [
      for (final row in rows) {'communityId': row[0], 'name': row[1]},
    ];
  }

  Future<Map<String, Object?>?> publish(
    String userId,
    ReportSubmission submission,
  ) async {
    final id = submission.data['id'] as String;
    final uploaded = <String>[];
    final bool inserted;
    try {
      inserted = await _database.runTx((tx) async {
        final result = await tx.execute(
          '''WITH input AS (SELECT \$2::jsonb AS d)
        INSERT INTO item_reports (
          report_id, user_id, category_id, title, description, type,
          private_detail, location_name, location_lat, location_lng, location_radius_m,
          occurred_on, occurred_time, colors, group_id, event_id,
          community_id, community_event_id
        )
        SELECT (d->>'id')::uuid, \$1, c.category_id, d->>'title',
          NULLIF(d->>'description', ''), d->>'type', NULLIF(d->>'privateDetail', ''),
          d->>'location', ROUND((d->>'latitude')::numeric, 3),
          ROUND((d->>'longitude')::numeric, 3), (d->>'radius')::int,
          (d->>'occurredOn')::date, d->>'occurredTime',
          ARRAY(SELECT jsonb_array_elements_text(d->'colors')), g.group_id, e.event_id,
          COALESCE(membership.community_id, zone.community_id),
          COALESCE(selected_event.id, zone.id)
        FROM input JOIN categories c ON c.name = d->>'category'
        LEFT JOIN groups g ON g.group_id = (d->>'groupId')::uuid
        LEFT JOIN events e ON e.event_id = (d->>'eventId')::uuid AND e.group_id = g.group_id
        LEFT JOIN community_members membership
          ON membership.community_id = (d->>'communityId')::uuid
          AND membership.user_id = \$1
        LEFT JOIN community_events selected_event
          ON selected_event.id = (d->>'communityEventId')::uuid
          AND selected_event.community_id = membership.community_id
        LEFT JOIN LATERAL (
          SELECT ce.id, ce.community_id
          FROM community_events ce
          JOIN community_members cm ON cm.community_id = ce.community_id
            AND cm.user_id = \$1
          WHERE NOT (d ? 'communityId')
            AND ce.starts_at <= NOW() AND ce.ends_at >= NOW()
            AND ce.latitude IS NOT NULL AND ce.longitude IS NOT NULL
            AND 6371000 * 2 * ASIN(SQRT(
              POWER(SIN(RADIANS(
                ce.latitude::double precision - (d->>'latitude')::double precision
              ) / 2), 2) +
              COS(RADIANS((d->>'latitude')::double precision)) *
              COS(RADIANS(ce.latitude::double precision)) *
              POWER(SIN(RADIANS(
                ce.longitude::double precision - (d->>'longitude')::double precision
              ) / 2), 2)
            )) <= ce.radius_meters
          ORDER BY ce.starts_at DESC, ce.id
          LIMIT 1
        ) zone ON TRUE
        WHERE (d->>'eventId' IS NULL OR e.event_id IS NOT NULL)
          AND (d->>'communityId' IS NULL OR membership.community_id IS NOT NULL)
          AND (d->>'communityEventId' IS NULL OR selected_event.id IS NOT NULL)
          AND (d->>'groupId' IS NULL OR (g.group_id IS NOT NULL AND (
            NOT g.is_private OR EXISTS (
              SELECT 1 FROM group_members WHERE group_id = g.group_id AND user_id = \$1
            ))))
          AND EXISTS (SELECT 1 FROM users WHERE user_id = \$1 AND is_active)
        ON CONFLICT (report_id) DO NOTHING RETURNING report_id''',
          parameters: [
            userId,
            jsonEncode(Map.of(submission.data)..remove('photos')),
          ],
        );
        if (result.isEmpty) return false;
        final random = Random.secure();
        for (final (index, photo)
            in (submission.data['photos'] as List).indexed) {
          final suffix = List.generate(
            16,
            (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
          ).join();
          final path = 'items/$id/$suffix.png';
          uploaded.add(path);
          final bytes = base64Decode(photo as String);
          await _storage.upload(path, bytes, contentType: 'image/png');
          await tx.execute(
            'INSERT INTO item_photos (report_id, photo_url, position, match_fingerprint) '
            'VALUES (\$1, \$2, \$3, \$4)',
            parameters: [id, path, index, photoMatchFingerprint(bytes)],
          );
        }
        await _createMatches(tx, id, apply: true);
        return true;
      });
    } catch (_) {
      if (uploaded.isNotEmpty) {
        try {
          final saved = await _database.execute(
            'SELECT 1 FROM item_photos WHERE photo_url = \$1',
            parameters: [uploaded.first],
          );
          if (saved.isEmpty) await _storage.remove(uploaded);
        } catch (_) {
          // Keep objects if we cannot confirm whether the transaction committed.
        }
      }
      rethrow;
    }
    // A retry with the same report ID returns the existing publication.
    if (!inserted) {
      final existing = await _database.execute(
        'SELECT 1 FROM item_reports WHERE report_id = \$1 AND user_id = \$2',
        parameters: [id, userId],
      );
      if (existing.isEmpty) return null;
    }
    return (await userReports(userId, reportId: id)).firstOrNull;
  }

  static final _matchEvidenceColumns = '''
    r.report_id, r.type, r.title, r.description, r.location_name,
    r.location_lat::float8, r.location_lng::float8, r.location_radius_m,
    COALESCE(r.occurred_on, (r.created_at AT TIME ZONE 'UTC')::date)::text,
    r.occurred_time,
    ARRAY(SELECT match_fingerprint FROM item_photos p
          WHERE p.report_id = r.report_id AND p.match_fingerprint IS NOT NULL
          ORDER BY p.position, p.photo_id LIMIT 5),
    r.category_id::text, COALESCE(r.colors, ARRAY[]::text[]),
    r.community_id::text, r.community_event_id::text
  ''';

  static final _eligibleMatchReports = '''
    FROM item_reports r JOIN users owner ON owner.user_id = r.user_id
    LEFT JOIN groups visibility ON visibility.group_id = r.group_id
    LEFT JOIN communities community_visibility ON community_visibility.id = r.community_id
  ''';

  static final _matchEligibility =
      '''
    r.status = 'OPEN' AND owner.is_active AND NOT owner.suspended AND NOT COALESCE(visibility.is_private, FALSE)
    AND ${communityVisible('community_visibility', 'r', 'r.user_id')}
  ''';

  ReportMatchEvidence _matchEvidence(ResultRow row) => ReportMatchEvidence(
    title: row[2] as String,
    description: row[3] as String?,
    location: row[4] as String?,
    latitude: row[5] as double?,
    longitude: row[6] as double?,
    radius: row[7] as int?,
    date: DateTime.parse('${row[8]}T00:00:00Z'),
    time: row[9] as String?,
    photos: (row[10] as List)
        .cast<String>()
        .map(decodeMatchFingerprint)
        .nonNulls
        .toList(),
    category: row[11] as String?,
    colors: (row[12] as List).cast<String>(),
    communityId: row[13] as String?,
    eventId: row[14] as String?,
  );

  Future<int> _createMatches(
    Session tx,
    String reportId, {
    required bool apply,
    bool refreshExisting = false,
  }) async {
    // Serialize publication matching so concurrent opposite reports see each other.
    if (apply) await tx.execute('SELECT pg_advisory_xact_lock(57201920)');
    final source = await tx.execute(
      '''SELECT $_matchEvidenceColumns
        $_eligibleMatchReports WHERE r.report_id = \$1 AND $_matchEligibility''',
      parameters: [reportId],
    );
    if (source.isEmpty) return 0;
    final isLost = source.first[1] == 'LOST';
    final evidence = _matchEvidence(source.first);
    final candidates = await tx.execute(
      '''SELECT $_matchEvidenceColumns,
          (
            SELECT m.status FROM matches m
            WHERE m.lost_report_id = CASE WHEN r.type = 'LOST' THEN r.report_id ELSE source.report_id END
              AND m.found_report_id = CASE WHEN r.type = 'FOUND' THEN r.report_id ELSE source.report_id END
            LIMIT 1
          ),
          COALESCE(r.community_event_id = source.community_event_id, FALSE),
          COALESCE(r.community_id = source.community_id, FALSE),
          EXISTS (
            SELECT 1 FROM community_members candidate_member
            JOIN community_members source_member USING (community_id)
            JOIN communities shared ON shared.id = source_member.community_id
            WHERE candidate_member.user_id = r.user_id
              AND source_member.user_id = source.user_id
              AND shared.visibility = 'public'
          )
        $_eligibleMatchReports JOIN item_reports source ON source.report_id = \$1
        LEFT JOIN communities source_community ON source_community.id = source.community_id
        WHERE $_matchEligibility
          AND ${communityVisible('source_community', 'source', 'r.user_id')}
          AND ${communityVisible('community_visibility', 'r', 'source.user_id')}
          AND r.type <> source.type
          AND r.user_id <> source.user_id
          AND COALESCE(r.occurred_on, (r.created_at AT TIME ZONE 'UTC')::date)
            BETWEEN \$2::date - 30 AND \$2::date + 30
          AND (r.location_lat IS NULL OR source.location_lat IS NULL
            OR ABS(r.location_lat - source.location_lat) <= .10)''',
      parameters: [reportId, source.first[8]],
    );
    final ranked =
        [
          for (final candidate in candidates)
            (
              id: candidate[0].toString(),
              evaluation: _matching.compare(
                evidence,
                _matchEvidence(candidate),
                sharedCommunity: candidate[18] as bool,
              ),
              existingStatus: candidate[15] as String?,
              sameEvent: candidate[16] as bool,
              sameCommunity: candidate[17] as bool,
            ),
        ]..sort((left, right) {
          final eventOrder = (right.sameEvent ? 1 : 0).compareTo(
            left.sameEvent ? 1 : 0,
          );
          if (eventOrder != 0) return eventOrder;
          final communityOrder = (right.sameCommunity ? 1 : 0).compareTo(
            left.sameCommunity ? 1 : 0,
          );
          if (communityOrder != 0) return communityOrder;
          final scoreOrder = right.evaluation.score.compareTo(
            left.evaluation.score,
          );
          return scoreOrder == 0 ? left.id.compareTo(right.id) : scoreOrder;
        });
    final selected = [
      for (final match
          in ranked
              .where(
                (match) =>
                    match.evaluation.score >= matchScoreThreshold &&
                    (match.existingStatus == null ||
                        (refreshExisting &&
                            !{
                              'claimed',
                              'dismissed',
                            }.contains(match.existingStatus!.toLowerCase()))),
              )
              .take(20))
        {
          'lost': isLost ? reportId : match.id,
          'found': isLost ? match.id : reportId,
          'score': match.evaluation.score,
          'reasons': match.evaluation.reasons,
        },
    ];
    if (!apply || selected.isEmpty) return selected.length;
    final result = await tx.execute(
      '''INSERT INTO matches (
          lost_report_id, found_report_id, similarity_score, match_reasons, status
        )
        SELECT lost, found, score, reasons, 'new'
        FROM jsonb_to_recordset(\$1::jsonb) AS scored(
          lost uuid, found uuid, score numeric, reasons jsonb
        )
        ON CONFLICT (lost_report_id, found_report_id) DO UPDATE SET
          similarity_score = EXCLUDED.similarity_score,
          match_reasons = EXCLUDED.match_reasons
        WHERE lower(matches.status) NOT IN ('claimed', 'dismissed')''',
      parameters: [jsonEncode(selected)],
    );
    return result.affectedRows;
  }

  Future<int> backfillMatches({required bool apply}) async {
    final reports = await _database.execute(
      '''SELECT r.report_id $_eligibleMatchReports
        WHERE $_matchEligibility AND r.type = 'LOST'
        ORDER BY r.created_at DESC, r.report_id''',
    );
    var total = 0;
    for (final report in reports) {
      final id = report[0].toString();
      total += apply
          ? await _database.runTx((tx) => _createMatches(tx, id, apply: true))
          : await _createMatches(_database, id, apply: false);
    }
    return total;
  }

  Future<List<Map<String, Object?>>> searchReports({
    String? userId,
    required String? query,
    String? city,
    required String? status,
    required String? category,
    required int? daysBack,
    DateTime? from,
    DateTime? until,
    bool oldest = false,
    bool myGroups = false,
    required String? group,
    String? communityId,
    required double? radiusKm,
    required double latitude,
    required double longitude,
  }) async {
    final result = await _database.execute(
      'SELECT r.report_id, r.title, r.description, r.type, r.created_at, '
      'r.location_name, c.name AS category, g.name AS group_name, '
      'u.name AS reporter_name, '
      '(SELECT p.photo_url FROM item_photos p '
      'WHERE p.report_id = r.report_id ORDER BY p.position, p.created_at LIMIT 1) AS photo_url, r.location_lat::float8,r.location_lng::float8, '
      'r.community_id::text, r.community_event_id::text '
      'FROM item_reports r '
      'JOIN categories c ON c.category_id = r.category_id '
      'JOIN users u ON u.user_id = r.user_id '
      'LEFT JOIN groups g ON g.group_id = r.group_id '
      'LEFT JOIN communities community_visibility ON community_visibility.id = r.community_id '
      'WHERE r.status = \'OPEN\' AND NOT u.suspended AND (NOT COALESCE(g.is_private, FALSE) OR EXISTS '
      '(SELECT 1 FROM group_members gm WHERE gm.group_id = r.group_id AND gm.user_id = \$9::uuid)) '
      'AND (community_visibility.visibility IS DISTINCT FROM \'private\' OR EXISTS '
      '(SELECT 1 FROM community_members cm WHERE cm.community_id = r.community_id AND cm.user_id = \$9::uuid)) '
      '''AND NOT EXISTS (SELECT 1 FROM regexp_split_to_table(trim(COALESCE(\$1::text,'')), '[[:space:]]+') term
        WHERE strpos(lower(concat_ws(' ',r.title,r.description,r.location_name,c.name)),lower(term)) = 0) '''
      'AND (\$2::text IS NULL OR r.type = \$2) '
      'AND (\$3::text IS NULL OR c.name = \$3) '
      'AND (\$4::int IS NULL OR r.created_at >= NOW() - '
      '(\$4 * INTERVAL \'1 day\')) '
      'AND (\$5::text IS NULL OR g.name = \$5) '
      'AND (\$6::double precision IS NULL OR ('
      'r.location_lat IS NOT NULL AND r.location_lng IS NOT NULL AND '
      '6371 * 2 * ASIN(SQRT('
      'POWER(SIN(RADIANS(r.location_lat::double precision - '
      '\$7::double precision) / 2), 2) + '
      'COS(RADIANS(\$7::double precision)) * '
      'COS(RADIANS(r.location_lat::double precision)) * '
      'POWER(SIN(RADIANS(r.location_lng::double precision - '
      '\$8::double precision) / 2), 2)'
      ')) <= \$6)) '
      'AND (\$10::timestamptz IS NULL OR r.created_at >= \$10) '
      'AND (\$11::timestamptz IS NULL OR r.created_at < \$11) '
      'AND (NOT \$12::boolean OR EXISTS(SELECT 1 FROM community_members membership '
      'WHERE membership.community_id=r.community_id AND membership.user_id=\$9::uuid) '
      'OR EXISTS(SELECT 1 FROM group_members membership WHERE membership.group_id=r.group_id AND membership.user_id=\$9::uuid)) '
      'AND (\$14::uuid IS NULL OR (r.community_id = \$14::uuid AND EXISTS('
      'SELECT 1 FROM community_members selected_membership '
      'WHERE selected_membership.community_id = \$14::uuid AND selected_membership.user_id = \$9::uuid))) '
      'AND (\$13::text IS NULL OR EXISTS ('
      "SELECT 1 FROM string_to_table(r.location_name, ',') AS place "
      'WHERE lower(btrim(place)) = lower(\$13))) '
      'ORDER BY r.created_at ${oldest ? "ASC" : "DESC"}, r.report_id LIMIT 100',
      parameters: [
        query,
        status,
        category,
        daysBack,
        group,
        radiusKm,
        latitude,
        longitude,
        userId,
        from,
        until,
        myGroups,
        city,
        communityId,
      ],
    );

    final reports = result.map<Map<String, Object?>>((row) {
      final createdAt = row[4]! as DateTime;
      return {
        'id': row[0].toString(),
        'title': row[1],
        'description': row[2],
        'type': row[3],
        'createdAt': createdAt.toIso8601String(),
        'location': row[5],
        'category': row[6],
        'group': row[7],
        'reporter': row[8],
        'photoUrl': row[9],
        'latitude': row[10],
        'longitude': row[11],
        'communityId': row[12],
        'eventId': row[13],
        'communityEventId': row[13],
      };
    }).toList();
    await _storage.resolveReportPhotos(reports);
    return reports;
  }

  Future<List<Map<String, Object?>>> userReports(
    String userId, {
    String? reportId,
  }) async {
    final result = await _database.execute(
      'SELECT r.report_id, r.title, r.description, r.type, r.created_at, '
      'r.location_name, c.name AS category, g.name AS group_name, '
      'u.name AS reporter_name, '
      '(SELECT p.photo_url FROM item_photos p '
      'WHERE p.report_id = r.report_id ORDER BY p.position, p.created_at LIMIT 1) AS photo_url, '
      'r.status, r.closed_reason, '
      '(SELECT COUNT(*) FROM matches m WHERE r.report_id IN '
      '(m.lost_report_id, m.found_report_id)), '
      '(SELECT p.status FROM matches m JOIN pickup_requests p USING (match_id) '
      'WHERE r.report_id IN (m.lost_report_id, m.found_report_id) '
      'ORDER BY p.created_at DESC LIMIT 1), r.private_detail, r.occurred_on::text, r.occurred_time, '
      'r.community_id::text, r.community_event_id::text '
      'FROM item_reports r '
      'JOIN categories c ON c.category_id = r.category_id '
      'JOIN users u ON u.user_id = r.user_id '
      'LEFT JOIN groups g ON g.group_id = r.group_id '
      'LEFT JOIN communities community_visibility ON community_visibility.id = r.community_id '
      'WHERE r.user_id = \$1 AND (\$2::uuid IS NULL OR r.report_id = \$2) '
      'AND (community_visibility.visibility IS DISTINCT FROM \'private\' OR EXISTS '
      '(SELECT 1 FROM community_members cm WHERE cm.community_id = r.community_id AND cm.user_id = \$1)) '
      'ORDER BY r.created_at DESC',
      parameters: [userId, reportId],
    );
    final reports = result.map<Map<String, Object?>>((row) {
      final createdAt = row[4]! as DateTime;
      return {
        'id': row[0].toString(),
        'title': row[1],
        'description': row[2],
        'type': row[3],
        'createdAt': createdAt.toIso8601String(),
        'location': row[5],
        'category': row[6],
        'group': row[7],
        'reporter': row[8],
        'photoUrl': row[9],
        'status': row[10],
        'closedReason': row[11],
        'matchCount': row[12],
        'requestStatus': row[13],
        'privateDetail': row[14],
        'occurredOn': row[15],
        'occurredTime': row[16],
        'communityId': row[17],
        'eventId': row[18],
        'communityEventId': row[18],
      };
    }).toList();
    await _storage.resolveReportPhotos(reports);
    return reports;
  }

  Future<List<Map<String, Object?>>> reportMatches({
    required String reportId,
    required String userId,
  }) async {
    final result = await _database.execute(
      'SELECT m.match_id, m.similarity_score::double precision, candidate.title, '
      'candidate.location_name, candidate_user.name, m.status, '
      'pickup.status, requester.name, pickup.message '
      'FROM matches m '
      'JOIN item_reports owned ON owned.report_id IN '
      '(m.lost_report_id, m.found_report_id) '
      'JOIN item_reports candidate ON candidate.report_id = CASE '
      'WHEN owned.report_id = m.lost_report_id THEN m.found_report_id '
      'ELSE m.lost_report_id END '
      'JOIN users candidate_user ON candidate_user.user_id = candidate.user_id '
      'LEFT JOIN pickup_requests pickup ON pickup.match_id = m.match_id '
      'LEFT JOIN users requester ON requester.user_id = pickup.user_id '
      'LEFT JOIN communities owned_community ON owned_community.id = owned.community_id '
      'LEFT JOIN communities candidate_community ON candidate_community.id = candidate.community_id '
      'WHERE owned.report_id = \$1 AND owned.user_id = \$2 '
      'AND (owned_community.visibility IS DISTINCT FROM \'private\' OR EXISTS '
      '(SELECT 1 FROM community_members cm WHERE cm.community_id = owned.community_id AND cm.user_id = \$2)) '
      'AND (candidate_community.visibility IS DISTINCT FROM \'private\' OR EXISTS '
      '(SELECT 1 FROM community_members cm WHERE cm.community_id = candidate.community_id AND cm.user_id = \$2)) '
      'ORDER BY (owned.community_event_id IS NOT NULL AND '
      'candidate.community_event_id = owned.community_event_id) DESC NULLS LAST, '
      '(owned.community_id IS NOT NULL AND candidate.community_id = owned.community_id) DESC NULLS LAST, '
      'm.similarity_score DESC NULLS LAST, m.created_at DESC',
      parameters: [reportId, userId],
    );
    return result.map((row) {
      final score = row[1] as num?;
      return {
        'id': row[0].toString(),
        'score': score?.toDouble(),
        'title': row[2],
        'location': row[3],
        'reporter': row[4],
        'status': row[5],
        'requestStatus': row[6],
        'requester': row[7],
        'requestMessage': row[8],
      };
    }).toList();
  }

  /// Deletes the owner's report. Its photos, matches, pickup requests and
  /// moderation flags go with it; chats and safety reports stay. Returns
  /// whether the report was deleted.
  Future<bool> deleteReport({
    required String reportId,
    required String userId,
  }) async {
    final rows = await _database.execute(
      '''WITH flags AS (
        DELETE FROM report_flags f USING item_reports r
        WHERE f.report_id = r.report_id AND r.report_id = \$1 AND r.user_id = \$2
      )
      DELETE FROM item_reports r WHERE r.report_id = \$1 AND r.user_id = \$2
      RETURNING ARRAY(SELECT photo_url FROM item_photos p
        WHERE p.report_id = r.report_id)''',
      parameters: [reportId, userId],
    );
    if (rows.isEmpty) return false;
    try {
      await _storage.remove((rows.first[0]! as List).cast<String>());
    } catch (_) {
      // The report is gone; a stored photo file can be cleaned up later.
    }
    return true;
  }

  Future<bool> closeReport({
    required String reportId,
    required String userId,
    required String reason,
  }) async {
    final result = await _database.execute(
      '''WITH closed AS (
        UPDATE item_reports SET status = 'CLOSED', closed_reason = \$3
        WHERE report_id = \$1 AND user_id = \$2 AND status = 'OPEN'
        RETURNING report_id, closed_reason
      ), confirmation AS (
        INSERT INTO return_confirmations (request_id)
        SELECT p.request_id FROM closed c
        JOIN matches m ON c.report_id IN (m.lost_report_id, m.found_report_id)
        JOIN pickup_requests p USING (match_id)
        JOIN item_reports lost ON lost.report_id = m.lost_report_id
        WHERE c.closed_reason = 'RETURNED_THROUGH_LOSTLY'
          AND p.user_id = lost.user_id AND p.status IN ('PENDING', 'ACCEPTED')
        ORDER BY m.similarity_score DESC NULLS LAST, p.created_at DESC
        LIMIT 1
        ON CONFLICT (request_id) DO NOTHING
      )
      SELECT report_id FROM closed''',
      parameters: [reportId, userId, reason],
    );
    return result.isNotEmpty;
  }

  Future<bool> updateReport({
    required String reportId,
    required String userId,
    required String title,
    required String? description,
    required String? location,
    String? privateDetail,
  }) async {
    return _database.runTx((tx) async {
      final result = await tx.execute(
        'UPDATE item_reports SET title = \$3, description = \$4, '
        'location_name = \$5, private_detail = NULLIF(COALESCE(\$6, private_detail), \'\') '
        'WHERE report_id = \$1 AND user_id = \$2 '
        'AND status = \'OPEN\' RETURNING report_id',
        parameters: [
          reportId,
          userId,
          title,
          description,
          location,
          privateDetail,
        ],
      );
      if (result.isEmpty) return false;
      await _createMatches(tx, reportId, apply: true, refreshExisting: true);
      return true;
    });
  }

  Future<Map<String, Object>> userSummary(String userId) async {
    final result = await _database.execute(
      'SELECT '
      '''ARRAY(SELECT g.name FROM group_members gm JOIN groups g USING (group_id)
        WHERE gm.user_id = \$1 ORDER BY g.name),
      ARRAY(SELECT i.title FROM incidents i WHERE i.user_id = \$1
        AND i.status = 'OPEN' ORDER BY i.created_at DESC),
      (SELECT COUNT(*) FROM item_reports r WHERE r.user_id = \$1 AND r.type = 'FOUND'
        AND (r.closed_reason = 'RETURNED_THROUGH_LOSTLY' OR EXISTS (
          SELECT 1 FROM matches m JOIN pickup_requests p USING (match_id)
          JOIN return_confirmations c USING (request_id)
          WHERE m.found_report_id = r.report_id
        ))),
      (SELECT COUNT(*) FROM notification_feed n
        LEFT JOIN notification_reads r USING (user_id, notification_key)
        WHERE n.user_id = \$1 AND n.kind = 'message' AND r.notification_key IS NULL)''',
      parameters: [userId],
    );
    final row = result.first;
    final communities = (row[0]! as List).cast<String>();
    final incidents = (row[1]! as List).cast<String>();
    return {
      'communities': communities.length,
      'incidents': incidents.length,
      'returned': row[2]! as int,
      'communityNames': communities,
      'incidentTitles': incidents,
      'unreadMessages': row[3]! as int,
    };
  }

  Future<Map<String, Object?>?> details(String id, String userId) async {
    final rows = await _database.execute(
      '''SELECT r.colors, r.private_detail IS NOT NULL, u.created_at, r.user_id = \$2,
        ARRAY(SELECT photo_url FROM item_photos WHERE report_id = r.report_id ORDER BY position, created_at),
        (SELECT m.match_id FROM matches m JOIN item_reports other
         ON other.report_id = CASE WHEN m.lost_report_id = r.report_id THEN m.found_report_id ELSE m.lost_report_id END
         WHERE r.report_id IN (m.lost_report_id,m.found_report_id) AND other.user_id = \$2 AND other.status = 'OPEN'
         ORDER BY m.created_at DESC LIMIT 1),
        (SELECT COUNT(*) FROM item_reports f WHERE f.user_id = r.user_id AND f.type = 'FOUND'
         AND (f.closed_reason = 'RETURNED_THROUGH_LOSTLY' OR EXISTS (
           SELECT 1 FROM matches m JOIN pickup_requests p USING(match_id)
           JOIN return_confirmations c USING(request_id) WHERE m.found_report_id = f.report_id))),
        (SELECT p.status FROM matches m JOIN pickup_requests p USING(match_id)
         WHERE m.found_report_id = r.report_id AND p.user_id = \$2
         ORDER BY p.created_at DESC LIMIT 1)
      FROM item_reports r JOIN users u USING(user_id) LEFT JOIN groups g ON g.group_id=r.group_id
      LEFT JOIN communities community_visibility ON community_visibility.id = r.community_id
      WHERE r.report_id = \$1 AND NOT u.suspended
        AND ${communityVisible('community_visibility', 'r', '\$2')}
        AND (r.user_id = \$2 OR (r.status = 'OPEN' AND (NOT COALESCE(g.is_private,false)
        OR EXISTS(SELECT 1 FROM group_members gm WHERE gm.group_id = r.group_id AND gm.user_id = \$2))))''',
      parameters: [id, userId],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final photos = [
      for (final path in row[4] as List) <String, Object?>{'photoUrl': path},
    ];
    await _storage.resolveReportPhotos(photos);
    return {
      'colors': row[0],
      'hasPrivateDetail': row[1],
      'memberSince': (row[2] as DateTime).year,
      'isMine': row[3],
      'photos': [
        for (final p in photos)
          if (p['photoUrl'] != null) p['photoUrl'],
      ],
      'matchId': row[5]?.toString(),
      'returned': row[6],
      'requestStatus': row[7],
    };
  }

  Future<bool> requestPickup(
    String id,
    String matchId,
    String userId,
    String message,
  ) async {
    // One request per match. It is refused once the finder has accepted
    // someone else's request for the item.
    final rows = await _database.execute(
      '''WITH sent AS (
      INSERT INTO pickup_requests (match_id, user_id, message)
      SELECT m.match_id, mine.user_id, \$4 FROM matches m
      JOIN item_reports found ON found.report_id = m.found_report_id
      JOIN item_reports mine ON mine.report_id = m.lost_report_id
      LEFT JOIN groups g ON g.group_id = found.group_id
      LEFT JOIN communities found_community ON found_community.id = found.community_id
      LEFT JOIN communities mine_community ON mine_community.id = mine.community_id
      WHERE found.report_id = \$1 AND m.match_id = \$2 AND mine.user_id = \$3
        AND found.user_id <> mine.user_id AND mine.status = 'OPEN' AND found.status = 'OPEN'
        AND (NOT COALESCE(g.is_private,false) OR EXISTS (
          SELECT 1 FROM group_members gm WHERE gm.group_id = g.group_id AND gm.user_id = mine.user_id))
        AND ${communityVisible('found_community', 'found', 'mine.user_id')}
        AND ${communityVisible('mine_community', 'mine', 'mine.user_id')}
        AND NOT EXISTS (SELECT 1 FROM matches other
          JOIN pickup_requests p USING (match_id)
          WHERE other.found_report_id = found.report_id AND p.status = 'ACCEPTED')
      ON CONFLICT (match_id) DO NOTHING
      RETURNING match_id
      )
      UPDATE matches SET status = 'claimed', updated_at = NOW()
      FROM sent WHERE matches.match_id = sent.match_id
      RETURNING matches.match_id''',
      parameters: [id, matchId, userId, message],
    );
    return rows.isNotEmpty;
  }

  /// The finder accepts or declines a pending request for their found item.
  /// Accepting one request declines the other pending ones for that item.
  Future<bool> answerPickup(
    String id,
    String matchId,
    String userId, {
    required bool accept,
  }) async {
    final rows = await _database.execute(
      '''WITH answered AS (
        UPDATE pickup_requests p
        SET status = CASE WHEN \$4::boolean THEN 'ACCEPTED' ELSE 'REJECTED' END
        FROM matches m JOIN item_reports found ON found.report_id = m.found_report_id
        WHERE p.match_id = m.match_id AND m.match_id = \$2
          AND found.report_id = \$1 AND found.user_id = \$3
          AND found.status = 'OPEN' AND p.status = 'PENDING'
        RETURNING p.request_id
      ), others AS (
        UPDATE pickup_requests p SET status = 'REJECTED'
        FROM matches m
        WHERE \$4::boolean AND EXISTS (SELECT 1 FROM answered)
          AND p.match_id = m.match_id AND m.found_report_id = \$1
          AND m.match_id <> \$2 AND p.status = 'PENDING'
      )
      SELECT request_id FROM answered''',
      parameters: [id, matchId, userId, accept],
    );
    return rows.isNotEmpty;
  }
}
