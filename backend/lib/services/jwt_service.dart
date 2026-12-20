import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../controllers/controller_helpers.dart';
import '../models/user.dart';
import 'password_hasher.dart';

class JwtService {
  JwtService(
    String secret, {
    this.lifetime = const Duration(days: 30),
    DateTime Function()? clock,
  }) : _secret = utf8.encode(secret),
       _clock = clock ?? DateTime.now {
    if (_secret.length < 32) {
      throw ArgumentError('JWT_SECRET must contain at least 32 bytes.');
    }
  }

  static const _issuer = 'lostly';

  final Duration lifetime;
  final List<int> _secret;
  final DateTime Function() _clock;

  JwtService forPasswordReset(String passwordHash) => JwtService(
    utf8.decode(_secret) + passwordHash,
    lifetime: const Duration(minutes: 15),
    clock: _clock,
  );

  /// Issues a token. With [passwordHash] the token is tied to the current
  /// password and is only accepted until it changes.
  String issue(User user, {String? passwordHash}) {
    final issuedAt = _clock().millisecondsSinceEpoch ~/ 1000;
    final header = _encode({'alg': 'HS256', 'typ': 'JWT'});
    final payload = _encode({
      'iss': _issuer,
      'sub': user.id,
      'iat': issuedAt,
      'exp': issuedAt + lifetime.inSeconds,
      if (passwordHash != null) 'pwd': PasswordHasher.fingerprint(passwordHash),
    });
    final unsignedToken = '$header.$payload';
    final signature = Hmac(sha256, _secret).convert(utf8.encode(unsignedToken));
    return '$unsignedToken.${base64Url.encode(signature.bytes).replaceAll('=', '')}';
  }

  /// The user id of a valid token, or null.
  String? verify(String token) => claims(token)?.userId;

  /// The user id and password fingerprint of a valid token, or null.
  ({String userId, String? password})? claims(String token) {
    if (token.length > 4096) return null;
    final parts = token.split('.');
    if (parts.length != 3) return null;

    try {
      final header = _decode(parts[0]);
      final claims = _decode(parts[1]);
      if (header['alg'] != 'HS256' ||
          header['typ'] != 'JWT' ||
          claims['iss'] != _issuer) {
        return null;
      }

      final issuedAt = claims['iat'];
      final expiresAt = claims['exp'];
      final userId = claims['sub'];
      final now = _clock().millisecondsSinceEpoch ~/ 1000;
      if (issuedAt is! int ||
          expiresAt is! int ||
          userId is! String ||
          !isUuid(userId) ||
          issuedAt > now + 60 ||
          expiresAt <= now ||
          expiresAt - issuedAt > lifetime.inSeconds) {
        return null;
      }

      final expected = Hmac(
        sha256,
        _secret,
      ).convert(utf8.encode('${parts[0]}.${parts[1]}')).bytes;
      final supplied = base64Url.decode(base64Url.normalize(parts[2]));
      if (supplied.length != expected.length) return null;
      var difference = 0;
      for (var index = 0; index < expected.length; index++) {
        difference |= expected[index] ^ supplied[index];
      }
      final password = claims['pwd'];
      return difference == 0
          ? (userId: userId, password: password is String ? password : null)
          : null;
    } on FormatException {
      return null;
    }
  }

  static String _encode(Map<String, Object> value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');

  static Map<String, dynamic> _decode(String segment) {
    final decoded = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(segment))),
    );
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid JWT segment.');
    }
    return decoded;
  }
}
