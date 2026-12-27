import 'dart:io';

import 'package:lostly_api/backend.dart';
import 'package:lostly_api/models/report_submission.dart';
import 'package:lostly_api/repositories/community_repository.dart';
import 'package:lostly_api/repositories/match_repository.dart';
import 'package:lostly_api/repositories/report_repository.dart';
import 'package:lostly_api/services/media_storage.dart';
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

void main() {
  test(
    'publication and backfill match public opposite reports, preserving existing matches',
    () async {
      final localPort = Platform.environment['LOSTLY_MATCH_TEST_PORT'];
      final database = localPort == null
          ? await openDatabase()
          : await Connection.open(
              Endpoint(
                host: '127.0.0.1',
                port: int.parse(localPort),
                database: 'postgres',
                username: 'postgres',
              ),
              settings: const ConnectionSettings(sslMode: SslMode.disable),
            );
      addTearDown(database.close);
      await database.execute('SET search_path = pg_temp');
      const versions = {
        1,
        2,
        3,
        4,
        5,
        6,
        7,
        9,
        11,
        12,
        13,
        14,
        19,
        20,
        22,
        23,
        24,
        25,
        26,
        27,
      };
      final migrations =
          Directory('../database/migrations')
              .listSync()
              .whereType<File>()
              .where(
                (file) => versions.contains(
                  int.tryParse(file.uri.pathSegments.last.split('_').first),
                ),
              )
              .toList()
            ..sort((left, right) => left.path.compareTo(right.path));
      for (final migration in migrations) {
        final sql = (await migration.readAsString()).replaceAll(
          'CREATE TABLE ',
          'CREATE TEMP TABLE ',
        );
        await database.execute(sql, queryMode: QueryMode.simple);
      }
      final repository = ReportRepository(database, MediaStorage('', '', ''));
      Future<String> id(
        String sql, [
        List<Object?> parameters = const [],
      ]) async => (await database.execute(
        sql,
        parameters: parameters,
      )).single.first.toString();

      final lostOwner = await id(
        "INSERT INTO users (name, email, password_hash) VALUES ('Lost user', 'lost@example.test', 'fixture') RETURNING user_id",
      );
      final foundOwner = await id(
        "INSERT INTO users (name, email, password_hash) VALUES ('Found user', 'found@example.test', 'fixture') RETURNING user_id",
      );
      final inactiveOwner = await id(
        "INSERT INTO users (name, email, password_hash, is_active) VALUES ('Inactive user', 'inactive@example.test', 'fixture', false) RETURNING user_id",
      );
      final outsider = await id(
        "INSERT INTO users (name, email, password_hash) VALUES ('Outsider', 'outsider@example.test', 'fixture') RETURNING user_id",
      );
      final publicGroup = await id(
        '''
        INSERT INTO groups (name, created_by, is_private) VALUES ('Public', \$1, false) RETURNING group_id
        ''',
        [foundOwner],
      );
      final privateGroup = await id(
        '''
        INSERT INTO groups (name, created_by, is_private) VALUES ('Private', \$1, true) RETURNING group_id
        ''',
        [foundOwner],
      );
      final category = await id(
        "INSERT INTO categories (name) VALUES ('Wallets') RETURNING category_id",
      );
      final community = await id(
        '''
        INSERT INTO communities (code, name, category, visibility, created_by)
        VALUES ('ZAJ-TEST01', 'Private test', 'university', 'private', \$1)
        RETURNING id
        ''',
        [lostOwner],
      );
      final event = await id(
        '''
        INSERT INTO community_events (
          community_id, title, latitude, longitude, starts_at, ends_at, created_by
        ) VALUES (\$1, 'Active test', 43.856, 18.410,
          NOW() - INTERVAL '1 day', NOW() + INTERVAL '1 day', \$2)
        RETURNING id
        ''',
        [community, lostOwner],
      );
      await database.execute(
        "INSERT INTO community_members (community_id, user_id, role) "
        "VALUES (\$1, \$2, 'admin'), (\$1, \$3, 'member')",
        parameters: [community, lostOwner, foundOwner],
      );

      Future<String> existing({
        String? group,
        String? owner,
        String type = 'FOUND',
        String status = 'OPEN',
      }) => id(
        '''
        INSERT INTO item_reports (title, user_id, category_id, type, status,
          group_id, location_lat, location_lng, occurred_on, location_name)
        VALUES ('Black Wallet', \$1, \$2, \$3, \$4, \$5, 43.856, 18.410, '2026-12-10', 'Museum')
        RETURNING report_id
        ''',
        [owner ?? foundOwner, category, type, status, group],
      );

      final publicReport = await existing(group: publicGroup);
      await existing();
      await database.execute(
        'UPDATE item_reports SET community_id = \$1, community_event_id = \$2 '
        'WHERE report_id = \$3',
        parameters: [community, event, publicReport],
      );
      await existing(group: privateGroup);
      await existing(owner: lostOwner);
      await existing(owner: inactiveOwner);
      await existing(status: 'CLOSED');
      await existing(type: 'LOST');

      final lostId = await id('SELECT gen_random_uuid()');
      final publication = await repository.publish(
        lostOwner,
        ReportSubmission({
          'id': lostId,
          'title': 'Black Wallet',
          'type': 'LOST',
          'category': 'Wallets',
          'occurredOn': '2026-12-10',
          'latitude': 43.856,
          'longitude': 18.410,
          'radius': 200,
          'location': 'Museum',
          'colors': [],
          'photos': [],
        }),
      );
      expect(publication?['matchCount'], 2);
      final assigned = await database.execute(
        'SELECT community_id::text, community_event_id::text '
        'FROM item_reports WHERE report_id = \$1',
        parameters: [lostId],
      );
      expect(assigned.single[0], community);
      expect(assigned.single[1], event);
      final match = await database.execute(
        'SELECT found_report_id, similarity_score, match_reasons, status FROM matches '
        'WHERE lost_report_id = \$1 AND found_report_id = \$2',
        parameters: [lostId, publicReport],
      );
      expect(match.single.first.toString(), publicReport);
      expect(match.single[1], '1.0000');
      expect(match.single[2], isA<List>());
      expect(match.single[3], 'new');
      final orderedMatches = await repository.reportMatches(
        reportId: lostId,
        userId: lostOwner,
      );
      expect(
        orderedMatches.first['id'],
        await id(
          'SELECT match_id FROM matches WHERE lost_report_id = \$1 AND found_report_id = \$2',
          [lostId, publicReport],
        ),
      );
      final memberReports = await repository.searchReports(
        userId: lostOwner,
        query: null,
        status: null,
        category: null,
        daysBack: null,
        group: null,
        radiusKm: null,
        latitude: 43.856,
        longitude: 18.410,
      );
      final outsiderReports = await repository.searchReports(
        userId: outsider,
        query: null,
        status: null,
        category: null,
        daysBack: null,
        group: null,
        radiusKm: null,
        latitude: 43.856,
        longitude: 18.410,
      );
      expect(memberReports.any((report) => report['id'] == lostId), isTrue);
      expect(outsiderReports.any((report) => report['id'] == lostId), isFalse);

      final unprocessed = await existing();
      final previous = await existing();
      await database.execute(
        "INSERT INTO matches (lost_report_id, found_report_id, similarity_score, status) "
        "VALUES (\$1, \$2, .77, 'ACCEPTED')",
        parameters: [lostId, previous],
      );
      final countBefore = await id('SELECT COUNT(*) FROM matches');
      expect(await repository.backfillMatches(apply: false), greaterThan(0));
      expect(await id('SELECT COUNT(*) FROM matches'), countBefore);
      expect(await repository.backfillMatches(apply: true), greaterThan(0));
      expect(await repository.backfillMatches(apply: true), 0);
      expect(
        await id(
          'SELECT found_report_id FROM matches WHERE lost_report_id = \$1 AND found_report_id = \$2',
          [lostId, unprocessed],
        ),
        unprocessed,
      );
      expect(
        await id(
          'SELECT similarity_score::text FROM matches WHERE lost_report_id = \$1 AND found_report_id = \$2',
          [lostId, previous],
        ),
        '0.7700',
      );

      final communities = CommunityRepository(database, _DemoPhotoSigner());
      final matchRepository = MatchRepository(database);
      final communityMatchId = orderedMatches.first['id'] as String;
      final finderMatches = await matchRepository.listForUser(foundOwner);
      final foundItems = finderMatches['foundItems'] as List;
      expect(
        foundItems.singleWhere(
          (item) => item['id'] == publicReport,
        )['matchCount'],
        greaterThan(0),
      );
      final finderMatch = (finderMatches['matches'] as List).singleWhere(
        (match) => match['id'] == communityMatchId,
      );
      expect(finderMatch['isFinder'], isTrue);
      expect(finderMatch['ownedReportId'], publicReport);
      expect(finderMatch['candidateId'], lostId);
      final filtered = await matchRepository.listForUser(
        foundOwner,
        lostItemId: publicReport,
      );
      expect(
        (filtered['matches'] as List).every(
          (match) => match['ownedReportId'] == publicReport,
        ),
        isTrue,
      );
      expect(await matchRepository.details(communityMatchId, outsider), isNull);
      expect(
        await repository.requestPickup(
          publicReport,
          communityMatchId,
          lostOwner,
          'Small scratch on the clasp',
        ),
        isTrue,
      );
      final request = await matchRepository.details(
        communityMatchId,
        foundOwner,
      );
      expect(request?['requestStatus'], 'PENDING');
      expect(request?['requestMessage'], 'Small scratch on the clasp');
      // The lost owner can hide a match after sending proof. The finder
      // must still be able to review and answer that pending request.
      expect(
        await matchRepository.dismiss(communityMatchId, lostOwner),
        isTrue,
      );
      expect(
        (await matchRepository.listForUser(foundOwner))['matches'] as List,
        isNot(
          contains(
            predicate((match) => (match as Map)['id'] == communityMatchId),
          ),
        ),
      );
      final pending = await matchRepository.listForUser(
        foundOwner,
        requestsOnly: true,
      );
      expect((pending['matches'] as List).single['id'], communityMatchId);
      expect(
        await repository.answerPickup(
          publicReport,
          communityMatchId,
          foundOwner,
          accept: false,
        ),
        isTrue,
      );
      expect(
        (await matchRepository.details(
          communityMatchId,
          foundOwner,
        ))?['requestStatus'],
        'REJECTED',
      );
      await database.execute(
        "UPDATE matches SET status = 'claimed' WHERE match_id = \$1",
        parameters: [communityMatchId],
      );
      expect(await communities.details(community, outsider), isNull);
      expect(await communities.join(outsider, communityId: community), isNull);
      expect(await repository.publicationOptions(outsider), isEmpty);
      final invite = (await communities.regenerateInvite(
        community,
        lostOwner,
      ))!;
      final code = invite['inviteCode'] as String;
      expect(await communities.previewInvite(code.toLowerCase()), isNotNull);
      expect(await communities.join(outsider, inviteCode: code), {
        'communityId': community,
      });
      expect(await repository.publicationOptions(outsider), [
        {'communityId': community, 'name': 'Private test'},
      ]);
      expect(await communities.join(outsider, inviteCode: code), {
        'communityId': community,
      });
      expect(
        (await communities.details(community, outsider))?['invite'],
        isNull,
      );
      expect(
        (await communities.myCommunities(outsider)).single['matchCount'],
        0,
      );

      expect(
        (await communities.myCommunities(foundOwner)).single['matchCount'],
        0,
      );
      expect(
        (await communities.myCommunities(lostOwner)).single['matchCount'],
        greaterThan(0),
      );

      final explicitId = await id('SELECT gen_random_uuid()');
      final explicitReport = ReportSubmission({
        'id': explicitId,
        'title': 'Blue umbrella',
        'type': 'FOUND',
        'category': 'Wallets',
        'occurredOn': '2026-12-10',
        'latitude': 44.123,
        'longitude': 18.567,
        'radius': 200,
        'location': 'Station',
        'colors': [],
        'photos': [],
        'communityId': community,
        'communityEventId': event,
      });
      expect(
        (await repository.publish(
          outsider,
          explicitReport,
        ))?['communityEventId'],
        event,
      );
      expect(
        (await communities.eventDetails(event, outsider))?['foundCount'],
        2,
      );
      await database.execute(
        "INSERT INTO item_photos (report_id, photo_url) VALUES (\$1, 'items/demo/fixture.jpg')",
        parameters: [explicitId],
      );
      final communityItems =
          (await communities.details(community, outsider))!['items'] as List;
      expect(
        communityItems.singleWhere(
          (item) => item['id'] == explicitId,
        )['photoUrl'],
        'https://photos.example.test/items/demo/fixture.jpg',
      );
      final publicInEventZone = ReportSubmission({
        ...explicitReport.data,
        'id': await id('SELECT gen_random_uuid()'),
        'latitude': 43.856,
        'longitude': 18.410,
        'communityId': null,
        'communityEventId': null,
      });
      final publishedPublic = await repository.publish(
        outsider,
        publicInEventZone,
      );
      expect(publishedPublic, isNotNull);
      expect(publishedPublic?['communityId'], isNull);
      await communities.leave(community, outsider);
      await communities.leave(community, outsider);
      expect(await communities.details(community, outsider), isNull);
      expect(await repository.publicationOptions(outsider), isEmpty);
      expect(await communities.eventDetails(event, outsider), isNull);
      expect(
        await repository.userReports(outsider, reportId: explicitId),
        isEmpty,
      );
      final unauthorized = ReportSubmission({
        ...explicitReport.data,
        'id': await id('SELECT gen_random_uuid()'),
      });
      expect(await repository.publish(outsider, unauthorized), isNull);
      expect(
        await matchRepository.details(communityMatchId, lostOwner),
        isNotNull,
      );
      await communities.leave(community, lostOwner);
      expect(
        await matchRepository.details(communityMatchId, lostOwner),
        isNull,
      );
      final successor = (await communities.details(community, foundOwner))!;
      expect((successor['community'] as Map)['membershipRole'], 'admin');
    },
    skip: Platform.environment['LOSTLY_TEST_DATABASE'] == '1'
        ? false
        : 'Set LOSTLY_TEST_DATABASE=1 to run PostgreSQL tests',
  );
}

class _DemoPhotoSigner extends MediaStorage {
  _DemoPhotoSigner() : super('', '', '');

  @override
  Future<Map<String, String>> signedUrls(Iterable<String> paths) async => {
    for (final path in paths) path: 'https://photos.example.test/$path',
  };
}
