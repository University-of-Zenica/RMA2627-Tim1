import 'dart:math';

import 'package:postgres/postgres.dart';

import '../services/media_storage.dart';
import 'match_repository.dart';

class CommunityRepository {
  CommunityRepository(this._database, [MediaStorage? storage])
    : _storage = storage ?? MediaStorage.fromEnvironment();

  final Connection _database;
  final MediaStorage _storage;
  static final _random = Random.secure();
  static const _codeCharacters = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static final _visibleMatches =
      '''
    FROM matches m
    JOIN item_reports lost ON lost.report_id = m.lost_report_id
    JOIN item_reports found ON found.report_id = m.found_report_id
    LEFT JOIN groups lost_group ON lost_group.group_id = lost.group_id
    LEFT JOIN groups found_group ON found_group.group_id = found.group_id
    LEFT JOIN communities lost_community ON lost_community.id = lost.community_id
    LEFT JOIN communities found_community ON found_community.id = found.community_id
    WHERE lost.user_id = \$1
      AND lost.status = 'OPEN' AND found.status = 'OPEN'
      AND lower(m.status) IN ('pending', 'new', 'viewed', 'claimed')
      ${MatchRepository.visibilityFilter}
  ''';

  /// Readable form of an invite code, e.g. ABC1234 -> abc-1234.
  static String _inviteSlug(String code) =>
      '${code.substring(0, 3)}-${code.substring(3)}'.toLowerCase();

  String _randomCode(int length) => List.generate(
    length,
    (_) => _codeCharacters[_random.nextInt(_codeCharacters.length)],
  ).join();

  Future<List<Map<String, Object?>>> myCommunities(String userId) async {
    final rows = await _database.execute(
      '''SELECT c.id, c.code, c.name, c.category, c.visibility,
        (SELECT COUNT(*) FROM community_members cm WHERE cm.community_id = c.id)::int,
        (SELECT COUNT(*) FROM item_reports r JOIN users owner USING(user_id) WHERE r.community_id = c.id AND r.status = 'OPEN' AND NOT owner.suspended)::int,
        (SELECT COUNT(*) $_visibleMatches
          AND c.id IN (lost.community_id, found.community_id))::int,
        active_event.id, active_event.title, active_event.starts_at, active_event.ends_at
      FROM communities c
      JOIN community_members mine ON mine.community_id = c.id AND mine.user_id = \$1
      LEFT JOIN LATERAL (
        SELECT id, title, starts_at, ends_at FROM community_events
        WHERE community_id = c.id AND starts_at <= NOW() AND ends_at >= NOW()
        ORDER BY starts_at DESC, id LIMIT 1
      ) active_event ON TRUE
      ORDER BY c.name''',
      parameters: [userId],
    );
    return [
      for (final row in rows)
        {
          'id': row[0].toString(),
          'code': row[1],
          'name': row[2],
          'category': row[3],
          'visibility': row[4],
          'memberCount': row[5],
          'activeItemCount': row[6],
          'matchCount': row[7],
          'activeEvent': row[8] == null
              ? null
              : {
                  'id': row[8].toString(),
                  'title': row[9],
                  'startsAt': (row[10] as DateTime).toIso8601String(),
                  'endsAt': (row[11] as DateTime).toIso8601String(),
                },
        },
    ];
  }

  Future<List<Map<String, Object?>>> discover(String userId) async {
    final rows = await _database.execute(
      '''SELECT c.id, c.code, c.name, c.category,
        (SELECT COUNT(*) FROM community_members cm WHERE cm.community_id = c.id)::int
      FROM communities c
      WHERE c.visibility = 'public'
        AND NOT EXISTS (
          SELECT 1 FROM community_members mine
          WHERE mine.community_id = c.id AND mine.user_id = \$1
        )
      ORDER BY c.name''',
      parameters: [userId],
    );
    return [
      for (final row in rows)
        {
          'id': row[0].toString(),
          'code': row[1],
          'name': row[2],
          'category': row[3],
          'memberCount': row[4],
        },
    ];
  }

  Future<Map<String, Object?>?> create(
    String userId,
    Map<String, Object?> data,
  ) async {
    final name = data['name']! as String;
    final category = data['category']! as String;
    final visibility = data['visibility']! as String;
    final event = data['event'] as Map<String, Object?>?;
    final (id, invite) = await _database.runTx((tx) async {
      final inviteCode = _randomCode(7);
      final code = 'ZAJ-${_randomCode(6)}';
      final inserted = await tx.execute(
        '''INSERT INTO communities (code, name, category, visibility, created_by)
        VALUES (\$1, \$2, \$3, \$4, \$5) RETURNING id''',
        parameters: [code, name, category, visibility, userId],
      );
      final communityId = inserted.first[0].toString();
      await tx.execute(
        '''INSERT INTO community_members (community_id, user_id, role)
        VALUES (\$1, \$2, 'admin')''',
        parameters: [communityId, userId],
      );
      final insertedInvite = await tx.execute(
        '''INSERT INTO community_invites (community_id, invite_code, slug, created_by)
        VALUES (\$1, \$2, \$3, \$4) RETURNING expires_at''',
        parameters: [communityId, inviteCode, _inviteSlug(inviteCode), userId],
      );
      if (event != null) await _insertEvent(tx, communityId, userId, event);
      return (
        communityId,
        {
          'inviteCode': inviteCode,
          'slug': _inviteSlug(inviteCode),
          'expiresAt': (insertedInvite.first[0] as DateTime).toIso8601String(),
        },
      );
    });
    final result = await details(id, userId);
    return result == null ? null : {...result, 'invite': invite};
  }

  Future<void> _insertEvent(
    Session database,
    String communityId,
    String userId,
    Map<String, Object?> event,
  ) async {
    await database.execute(
      '''INSERT INTO community_events (
        community_id, title, location_text, latitude, longitude,
        radius_meters, starts_at, ends_at, created_by
      ) VALUES (\$1, \$2, \$3, \$4, \$5, \$6, \$7, \$8, \$9)''',
      parameters: [
        communityId,
        event['title'],
        event['locationText'],
        event['latitude'],
        event['longitude'],
        event['radiusMeters'] ?? 400,
        event['startsAt'],
        event['endsAt'],
        userId,
      ],
    );
  }

  Future<Map<String, Object?>?> details(String id, String userId) async {
    final rows = await _database.execute(
      '''SELECT c.id, c.code, c.name, c.category, c.visibility, c.created_at,
        admin.name, active.id, active.title, active.location_text, active.latitude::float8,
        active.longitude::float8, active.radius_meters, active.starts_at, active.ends_at,
        (SELECT COUNT(*) FROM community_members cm WHERE cm.community_id = c.id)::int,
        (SELECT COUNT(*) FROM item_reports r JOIN users owner USING(user_id) WHERE r.community_id = c.id AND r.status = 'OPEN' AND NOT owner.suspended)::int,
        (SELECT COUNT(*) $_visibleMatches
          AND c.id IN (lost.community_id, found.community_id))::int,
        current_invite.invite_code, current_invite.slug, current_invite.expires_at,
        viewer.role
      FROM communities c
      LEFT JOIN community_members viewer
        ON viewer.community_id = c.id AND viewer.user_id = \$1
      LEFT JOIN LATERAL (
        SELECT u.name FROM community_members cm
        JOIN users u ON u.user_id = cm.user_id
        WHERE cm.community_id = c.id AND cm.role = 'admin'
        ORDER BY cm.joined_at, cm.id LIMIT 1
      ) admin ON TRUE
      LEFT JOIN LATERAL (
        SELECT id, title, location_text, latitude, longitude, radius_meters, starts_at, ends_at
        FROM community_events
        WHERE community_id = c.id AND starts_at <= NOW() AND ends_at >= NOW()
        ORDER BY starts_at DESC, id LIMIT 1
      ) active ON TRUE
      LEFT JOIN LATERAL (
        SELECT i.invite_code, i.slug, i.expires_at
        FROM community_invites i
        WHERE i.community_id = c.id AND i.revoked_at IS NULL
          AND i.expires_at > NOW()
          AND EXISTS (
            SELECT 1 FROM community_members admin_member
            WHERE admin_member.community_id = c.id
              AND admin_member.user_id = \$1 AND admin_member.role = 'admin'
          )
        ORDER BY i.created_at DESC, i.id LIMIT 1
      ) current_invite ON TRUE
      WHERE c.id = \$2 AND (
        c.visibility = 'public' OR viewer.role IS NOT NULL
      )''',
      parameters: [userId, id],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final members = row[21] == null
        ? <ResultRow>[]
        : await _database.execute(
            '''SELECT u.user_id, u.name, u.avatar_url, cm.role, cm.joined_at
      FROM community_members cm JOIN users u ON u.user_id = cm.user_id
      WHERE cm.community_id = \$1 ORDER BY cm.role DESC, cm.joined_at, u.name''',
            parameters: [id],
          );
    final items = await _database.execute(
      '''SELECT r.report_id, r.title, r.type, r.status, r.created_at, c.name,
        r.location_name, r.community_event_id::text,
        (SELECT p.photo_url FROM item_photos p WHERE p.report_id = r.report_id
         ORDER BY p.position, p.created_at, p.photo_id LIMIT 1)
      FROM item_reports r JOIN categories c ON c.category_id = r.category_id
      LEFT JOIN groups legacy ON legacy.group_id = r.group_id
      WHERE r.community_id = \$1 AND r.status = 'OPEN'
        AND NOT EXISTS (SELECT 1 FROM users owner WHERE owner.user_id = r.user_id AND owner.suspended)
        AND (NOT COALESCE(legacy.is_private, false) OR r.user_id = \$2 OR EXISTS (
          SELECT 1 FROM group_members gm WHERE gm.group_id = r.group_id AND gm.user_id = \$2
        ))
      ORDER BY r.created_at DESC LIMIT 100''',
      parameters: [id, userId],
    );
    final reports = [
      for (final item in items)
        <String, Object?>{
          'id': item[0].toString(),
          'title': item[1],
          'type': item[2],
          'status': item[3],
          'createdAt': (item[4] as DateTime).toIso8601String(),
          'category': item[5],
          'location': item[6],
          'communityEventId': item[7],
          'photoUrl': item[8],
        },
    ];
    await _storage.resolveReportPhotos(reports);
    final matches = await _database.execute(
      '''SELECT m.match_id, m.similarity_score::double precision,
        lost.title, found.title, m.created_at
      $_visibleMatches
        AND \$2 IN (lost.community_id, found.community_id)
      ORDER BY m.created_at DESC LIMIT 100''',
      parameters: [userId, id],
    );
    return {
      'community': {
        'id': row[0].toString(),
        'code': row[1],
        'name': row[2],
        'category': row[3],
        'visibility': row[4],
        'createdAt': (row[5] as DateTime).toIso8601String(),
        'adminName': row[6],
        'activeEvent': row[7] == null ? null : _eventMap(row, 7),
        'memberCount': row[15],
        'activeItemCount': row[16],
        'matchCount': row[17],
        'membershipRole': row[21],
      },
      'invite': row[18] == null
          ? null
          : {
              'inviteCode': row[18],
              'slug': row[19],
              'expiresAt': (row[20] as DateTime).toIso8601String(),
            },
      'members': [
        for (final member in members)
          {
            'id': member[0].toString(),
            'name': member[1],
            'avatarUrl': member[2],
            'role': member[3],
            'joinedAt': (member[4] as DateTime).toIso8601String(),
          },
      ],
      'items': reports,
      'matches': [
        for (final match in matches)
          {
            'id': match[0].toString(),
            'score': match[1],
            'lostTitle': match[2],
            'foundTitle': match[3],
            'createdAt': (match[4] as DateTime).toIso8601String(),
          },
      ],
    };
  }

  Map<String, Object?> _eventMap(ResultRow row, int start) => {
    'id': row[start].toString(),
    'title': row[start + 1],
    'locationText': row[start + 2],
    'latitude': row[start + 3],
    'longitude': row[start + 4],
    'radiusMeters': row[start + 5],
    'startsAt': (row[start + 6] as DateTime).toIso8601String(),
    'endsAt': (row[start + 7] as DateTime).toIso8601String(),
  };

  Future<Map<String, Object?>?> createEvent(
    String communityId,
    String userId,
    Map<String, Object?> event,
  ) async {
    final created = await _database.execute(
      '''INSERT INTO community_events (
        community_id, title, location_text, latitude, longitude,
        radius_meters, starts_at, ends_at, created_by
      )
      SELECT c.id, \$3, \$4, \$5, \$6, \$7, \$8, \$9, \$2
      FROM communities c
      JOIN community_members cm ON cm.community_id = c.id
        AND cm.user_id = \$2 AND cm.role = 'admin'
      WHERE c.id = \$1
      RETURNING id, title, location_text, latitude::float8, longitude::float8,
        radius_meters, starts_at, ends_at''',
      parameters: [
        communityId,
        userId,
        event['title'],
        event['locationText'],
        event['latitude'],
        event['longitude'],
        event['radiusMeters'] ?? 400,
        event['startsAt'],
        event['endsAt'],
      ],
    );
    if (created.isEmpty) return null;
    return _eventMap(created.first, 0)..['communityId'] = communityId;
  }

  Future<Map<String, Object?>?> eventDetails(
    String eventId,
    String userId,
  ) async {
    final rows = await _database.execute(
      '''SELECT e.id, e.title, e.location_text, e.latitude::float8,
        e.longitude::float8, e.radius_meters, e.starts_at, e.ends_at,
        e.community_id, c.name, viewer.role
      FROM community_events e JOIN communities c ON c.id = e.community_id
      LEFT JOIN community_members viewer
        ON viewer.community_id = c.id AND viewer.user_id = \$2
      WHERE e.id = \$1 AND (c.visibility = 'public' OR viewer.role IS NOT NULL)''',
      parameters: [eventId, userId],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final counts = await _database.execute(
      '''SELECT
        COUNT(*) FILTER (WHERE r.type = 'LOST')::int,
        COUNT(*) FILTER (WHERE r.type = 'FOUND')::int
      FROM item_reports r
      WHERE r.community_event_id = \$1 AND r.status = 'OPEN'
        AND NOT EXISTS (SELECT 1 FROM users owner WHERE owner.user_id = r.user_id AND owner.suspended) ''',
      parameters: [eventId],
    );
    final matchRows = await _database.execute(
      '''SELECT COUNT(*)::int $_visibleMatches
      AND \$2 IN (lost.community_event_id, found.community_event_id)''',
      parameters: [userId, eventId],
    );
    final items = await _database.execute(
      '''SELECT report_id, title, type, location_name,
        location_lat::float8, location_lng::float8
      FROM item_reports
      WHERE community_event_id = \$1 AND status = 'OPEN'
        AND NOT EXISTS (SELECT 1 FROM users owner WHERE owner.user_id = item_reports.user_id AND owner.suspended)
        AND location_lat IS NOT NULL AND location_lng IS NOT NULL
      ORDER BY created_at DESC LIMIT 100''',
      parameters: [eventId],
    );
    return {
      ..._eventMap(row, 0),
      'communityId': row[8].toString(),
      'communityName': row[9],
      'membershipRole': row[10],
      'lostCount': counts.first[0],
      'foundCount': counts.first[1],
      'matchCount': matchRows.first[0],
      'items': [
        for (final item in items)
          {
            'id': item[0].toString(),
            'title': item[1],
            'type': item[2],
            'location': item[3],
            'latitude': item[4],
            'longitude': item[5],
          },
      ],
    };
  }

  Future<Map<String, Object?>?> previewInvite(String code) async {
    final rows = await _database.execute(
      '''SELECT i.invite_code, i.slug, i.expires_at, c.id, c.name,
        c.code, c.category, c.visibility,
        (SELECT COUNT(*) FROM community_members cm WHERE cm.community_id = c.id)::int
      FROM community_invites i JOIN communities c ON c.id = i.community_id
      WHERE UPPER(i.invite_code) = UPPER(\$1) AND i.revoked_at IS NULL
        AND i.expires_at > NOW()''',
      parameters: [code],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    return {
      'inviteCode': row[0],
      'slug': row[1],
      'expiresAt': (row[2] as DateTime).toIso8601String(),
      'community': {
        'id': row[3].toString(),
        'name': row[4],
        'code': row[5],
        'category': row[6],
        'visibility': row[7],
        'memberCount': row[8],
      },
    };
  }

  Future<Map<String, Object?>?> join(
    String userId, {
    String? inviteCode,
    String? communityId,
  }) async => _database.runTx((tx) async {
    final rows = inviteCode != null
        ? await tx.execute(
            '''SELECT c.id FROM community_invites i
            JOIN communities c ON c.id = i.community_id
            WHERE UPPER(i.invite_code) = UPPER(\$1)
              AND i.revoked_at IS NULL AND i.expires_at > NOW()
            ''',
            parameters: [inviteCode],
          )
        : await tx.execute(
            '''SELECT id FROM communities
            WHERE id = \$1 AND visibility = 'public' FOR UPDATE''',
            parameters: [communityId],
          );
    if (rows.isEmpty) return null;
    final id = rows.first[0].toString();
    if (inviteCode != null) {
      await _lockCommunity(tx, id);
      final invite = await tx.execute(
        '''SELECT 1 FROM community_invites
        WHERE UPPER(invite_code) = UPPER(\$1) AND community_id = \$2
          AND revoked_at IS NULL AND expires_at > NOW()''',
        parameters: [inviteCode, id],
      );
      if (invite.isEmpty) return null;
    }
    await tx.execute(
      '''INSERT INTO community_members (community_id, user_id, role)
      SELECT \$1, \$2, CASE WHEN EXISTS (
        SELECT 1 FROM community_members WHERE community_id = \$1 AND role = 'admin'
      ) THEN 'member' ELSE 'admin' END
      ON CONFLICT (community_id, user_id) DO NOTHING''',
      parameters: [id, userId],
    );
    return {'communityId': id};
  });

  Future<void> _lockCommunity(Session tx, String id) async {
    await tx.execute(
      'SELECT id FROM communities WHERE id = \$1 FOR UPDATE',
      parameters: [id],
    );
  }

  Future<void> leave(String id, String userId) async {
    await _database.runTx((tx) async {
      await _lockCommunity(tx, id);
      final removed = await tx.execute(
        '''DELETE FROM community_members
        WHERE community_id = \$1 AND user_id = \$2 RETURNING role''',
        parameters: [id, userId],
      );
      if (removed.firstOrNull?[0] != 'admin') return;
      await tx.execute(
        '''UPDATE community_members SET role = 'admin'
        WHERE id = (
          SELECT id FROM community_members
          WHERE community_id = \$1
          ORDER BY joined_at, id LIMIT 1
        ) AND NOT EXISTS (
          SELECT 1 FROM community_members WHERE community_id = \$1 AND role = 'admin'
        )''',
        parameters: [id],
      );
    });
  }

  Future<Map<String, Object?>?> regenerateInvite(
    String communityId,
    String userId,
  ) async => _database.runTx((tx) async {
    await _lockCommunity(tx, communityId);
    final admin = await tx.execute(
      '''SELECT 1 FROM community_members
      WHERE community_id = \$1 AND user_id = \$2 AND role = 'admin' FOR UPDATE''',
      parameters: [communityId, userId],
    );
    if (admin.isEmpty) return null;
    await tx.execute(
      '''UPDATE community_invites SET revoked_at = NOW()
      WHERE community_id = \$1 AND revoked_at IS NULL''',
      parameters: [communityId],
    );
    final code = _randomCode(7);
    final slug = _inviteSlug(code);
    final inserted = await tx.execute(
      '''INSERT INTO community_invites (community_id, invite_code, slug, created_by)
      VALUES (\$1, \$2, \$3, \$4)
      RETURNING invite_code, slug, expires_at''',
      parameters: [communityId, code, slug, userId],
    );
    final row = inserted.first;
    return {
      'inviteCode': row[0],
      'slug': row[1],
      'expiresAt': (row[2] as DateTime).toIso8601String(),
    };
  });
}
