import 'package:lostly_api/models/user.dart';
import 'package:lostly_api/services/jwt_service.dart';
import 'package:test/test.dart';

void main() {
  test('issues and verifies signed tokens until their expiry', () {
    var now = DateTime.utc(2026, 12, 4);
    final jwt = JwtService(
      'a sufficiently long test secret with 32 bytes',
      clock: () => now,
    );
    final user = User(
      id: '00000000-0000-4000-8000-000000000001',
      name: 'Test User',
      email: 'test@example.test',
      createdAt: DateTime.utc(2026, 12, 4),
    );
    final token = jwt.issue(user);

    expect(jwt.verify(token), user.id);
    expect(jwt.verify('${token}invalid'), isNull);

    now = now.add(const Duration(days: 29));
    expect(jwt.verify(token), user.id);

    now = now.add(const Duration(days: 1, seconds: 1));
    expect(jwt.verify(token), isNull);
  });

  test('rejects weak signing secrets', () {
    expect(() => JwtService('too short'), throwsArgumentError);
  });
}
