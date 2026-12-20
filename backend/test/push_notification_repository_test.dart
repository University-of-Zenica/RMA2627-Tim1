import 'dart:io';

import 'package:lostly_api/repositories/notification_repository.dart';
import 'package:lostly_api/repositories/report_repository.dart';
import 'package:lostly_api/services/media_storage.dart';
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

void main() {
  final port = Platform.environment['LOSTLY_PUSH_TEST_PORT'];
  test(
    'pushes respect recipient settings and delivery claims',
    () async {
      final db = await Connection.open(
        Endpoint(
          host: '127.0.0.1',
          port: int.parse(port!),
          database: 'postgres',
          username: 'postgres',
        ),
        settings: const ConnectionSettings(sslMode: SslMode.disable),
      );
      addTearDown(db.close);
      final schema = 'push_test_${DateTime.now().microsecondsSinceEpoch}';
      await db.execute('CREATE SCHEMA $schema');
      addTearDown(() => db.execute('DROP SCHEMA $schema CASCADE'));
      await db.execute('SET search_path = $schema');
      final migrations =
          Directory('../database/migrations')
              .listSync()
              .whereType<File>()
              .toList()
            ..sort((a, b) => a.path.compareTo(b.path));
      for (final migration in migrations) {
        await db.execute(
          await migration.readAsString(),
          queryMode: QueryMode.simple,
        );
      }
      Future<String> id(String sql, [List<Object?> params = const []]) async =>
          (await db.execute(sql, parameters: params)).single.first.toString();
      final first = await id(
        "INSERT INTO users (name, email, password_hash) VALUES ('First', 'first@test.invalid', 'x') RETURNING user_id",
      );
      final second = await id(
        "INSERT INTO users (name, email, password_hash) VALUES ('Second', 'second@test.invalid', 'x') RETURNING user_id",
      );
      final conversation = await id(
        'INSERT INTO conversations DEFAULT VALUES RETURNING conversation_id',
      );
      await db.execute(
        'INSERT INTO conversation_members (user_id, conversation_id) VALUES (\$1, \$3), (\$2, \$3)',
        parameters: [first, second, conversation],
      );
      final repository = NotificationRepository(db);
      await repository.registerPushToken(first, 'first-token');
      await repository.registerPushToken(second, 'second-token');
      final message = await id(
        "INSERT INTO messages (sender_id, conversation_id, content) VALUES (\$1, \$2, 'Hello') RETURNING message_id",
        [first, conversation],
      );
      final key = 'message:$message';
      final pending = await repository.pendingPushes();
      expect(pending, hasLength(1));
      expect(pending.single[0], 'second-token');
      expect(pending.single[2], key);
      expect(pending.single[8].toString(), conversation);
      expect(await repository.claimPush('second-token', second, key), isTrue);
      expect(await repository.claimPush('second-token', second, key), isFalse);
      expect(await repository.pendingPushes(), isEmpty);
      await repository.retryPush('second-token', second, key);
      expect(await repository.pendingPushes(), hasLength(1));
      expect(await repository.claimPush('second-token', second, key), isTrue);
      await repository.completePush('second-token', second, key);
      expect(await repository.pendingPushes(), isEmpty);
      await db.execute(
        'INSERT INTO user_settings (user_id, notify_messages) VALUES (\$1, FALSE)',
        parameters: [second],
      );
      await db.execute(
        "INSERT INTO messages (sender_id, conversation_id, content) VALUES (\$1, \$2, 'Second')",
        parameters: [first, conversation],
      );
      expect(await repository.pendingPushes(), isEmpty);
      await db.execute(
        'UPDATE user_settings SET notify_messages = TRUE WHERE user_id = \$1',
        parameters: [second],
      );
      expect(await repository.pendingPushes(), hasLength(1));
      await repository.registerPushToken(first, 'second-token');
      expect(await repository.pendingPushes(), isEmpty);
      await repository.removePushToken(second, 'second-token');
      expect(
        await db.execute(
          "SELECT 1 FROM push_tokens WHERE token = 'second-token'",
        ),
        hasLength(1),
      );

      // The owner (second) asks the finder (first) for a found item.
      final category = await id(
        "INSERT INTO categories (name) VALUES ('Wallets') RETURNING category_id",
      );
      Future<String> report(String user, String type) => id(
        "INSERT INTO item_reports (title, user_id, category_id, type, status) "
        "VALUES ('Wallet', \$1, \$2, \$3, 'OPEN') RETURNING report_id",
        [user, category, type],
      );
      final found = await report(first, 'FOUND');
      final lost = await report(second, 'LOST');
      final match = await id(
        'INSERT INTO matches (lost_report_id, found_report_id) '
        'VALUES (\$1, \$2) RETURNING match_id',
        [lost, found],
      );
      final reports = ReportRepository(db, MediaStorage('', '', ''));
      expect(await reports.requestPickup(found, match, second, 'Red'), isTrue);
      expect(
        await reports.requestPickup(found, match, second, 'Again'),
        isFalse,
      );
      Map<String, Object?> latest(
        List<Map<String, Object?>> feed,
        String kind,
      ) => feed.firstWhere((item) => item['kind'] == kind);
      final request = latest(await repository.list(first), 'request');
      expect(request['reportId'], found);
      expect(request['matchId'], match);
      expect(request['body'], 'Second traži „Wallet“.');
      expect(
        (await repository.pendingPushes()).map((row) => row[9]),
        contains(match),
      );
      final ownerMatch = latest(await repository.list(second), 'match');
      expect(ownerMatch['reportId'], lost);
      expect(ownerMatch['matchId'], match);

      expect(
        await reports.answerPickup(found, match, first, accept: false),
        isTrue,
      );
      expect(
        (await repository.list(first))
            .where((item) => item['kind'] == 'request'),
        isEmpty,
      );
      final declined = latest(await repository.list(second), 'rejected');
      expect(declined['matchId'], match);
      expect(await reports.requestPickup(found, match, second, 'Red'), isFalse);

      // Only the finder deletes the found report, flags and photo included.
      await db.execute(
        "INSERT INTO report_flags (report_id, user_id, reason) VALUES (\$1, \$2, 'SPAM')",
        parameters: [found, second],
      );
      await db.execute(
        "INSERT INTO item_photos (report_id, photo_url) VALUES (\$1, 'items/x/a.jpg')",
        parameters: [found],
      );
      expect(
        await reports.deleteReport(reportId: found, userId: second),
        isFalse,
      );
      expect(
        await reports.deleteReport(reportId: found, userId: first),
        isTrue,
      );
      for (final sql in [
        'SELECT 1 FROM item_reports WHERE report_id = \$1',
        'SELECT 1 FROM matches WHERE found_report_id = \$1',
        'SELECT 1 FROM report_flags WHERE report_id = \$1',
      ]) {
        expect(await db.execute(sql, parameters: [found]), isEmpty);
      }
      expect(
        await reports.deleteReport(reportId: found, userId: first),
        isFalse,
      );
    },
    skip: port == null
        ? 'Set LOSTLY_PUSH_TEST_PORT for a temporary PostgreSQL server'
        : false,
  );
}
