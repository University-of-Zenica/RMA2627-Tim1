import 'dart:convert';
import 'dart:ui' show Size;

import 'package:flutter/widgets.dart' show ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lostly/app/app.dart';
import 'package:lostly/screens/home_screen.dart';
import 'package:lostly/screens/welcome_screen.dart';
import 'package:lostly/services/lostly_api_service.dart';

import 'helpers/memory_auth_storage.dart';
import 'support/memory_local_state_storage.dart';

void main() {
  testWidgets('Lostly shows splash before its welcome screen', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(393, 832);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      LostlyApp(apiService: LostlyApiService(authStorage: MemoryAuthStorage())),
    );

    final loader = find.byKey(const ValueKey('splash-loader-fill'));
    expect(tester.getSize(loader).width, 0);
    expect(find.text('Lostly'), findsOneWidget);
    expect(find.text('Nešto ste izgubili?\nNešto ste pronašli?'), findsNothing);

    await tester.pump(const Duration(milliseconds: 1250));
    expect(tester.getSize(loader).width, closeTo(40, 1));

    await tester.pump(const Duration(milliseconds: 1249));
    expect(tester.getSize(loader).width, closeTo(80, 1));
    expect(find.text('Nešto ste izgubili?\nNešto ste pronašli?'), findsNothing);

    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();

    expect(
      find.text('Nešto ste izgubili?\nNešto ste pronašli?'),
      findsOneWidget,
    );
    expect(find.text('Kreiraj račun'), findsOneWidget);
  });

  testWidgets('Lostly welcome screen fits narrow browser widths', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(240, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      LostlyApp(apiService: LostlyApiService(authStorage: MemoryAuthStorage())),
    );
    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('splash restores a saved login to the home screen', (
    WidgetTester tester,
  ) async {
    final storage = MemoryAuthStorage()
      ..value =
          '{"token":"saved.jwt.token","user":{"id":"user-id","name":"Alden Camdzic","email":"alden@example.test"}}';
    final api = LostlyApiService(
      authStorage: storage,
      localStateStorage: MemoryLocalStateStorage(),
      client: MockClient((request) async {
        if (request.url.path == '/api/reports') {
          return _jsonResponse({'reports': [], 'count': 0});
        }
        if (request.url.path == '/api/matches/summary') {
          return _jsonResponse({'count': 0, 'group': ''});
        }
        return _jsonResponse({'message': 'Not found'}, statusCode: 404);
      }),
    );

    await tester.pumpWidget(LostlyApp(apiService: api));
    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pumpAndSettle();

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Nešto ste izgubili?\nNešto ste pronašli?'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('splash sends an expired login to the welcome screen', (
    WidgetTester tester,
  ) async {
    final storage = MemoryAuthStorage()
      ..value = _savedSession(
        _token(DateTime.now().subtract(const Duration(minutes: 1))),
      );
    final requests = <http.Request>[];
    final api = LostlyApiService(
      authStorage: storage,
      localStateStorage: MemoryLocalStateStorage(),
      client: MockClient((request) async {
        requests.add(request);
        return _jsonResponse({'reports': [], 'count': 0});
      }),
    );

    await tester.pumpWidget(LostlyApp(apiService: api));
    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pumpAndSettle();

    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    expect(storage.value, isNull);
    expect(api.signedIn.value, isFalse);
    expect(requests, isEmpty);
  });

  testWidgets('a session the server rejects returns to the welcome screen', (
    WidgetTester tester,
  ) async {
    final storage = MemoryAuthStorage()
      ..value = _savedSession('saved.jwt.token');
    final api = LostlyApiService(
      authStorage: storage,
      localStateStorage: MemoryLocalStateStorage(),
      client: MockClient((request) async {
        if (request.url.path == '/api/reports') {
          return _jsonResponse({
            'message': 'Potrebna je prijava.',
          }, statusCode: 401);
        }
        if (request.url.path == '/api/matches/summary') {
          return _jsonResponse({'count': 0, 'group': ''});
        }
        return _jsonResponse({'message': 'Not found'}, statusCode: 404);
      }),
    );

    await tester.pumpWidget(LostlyApp(apiService: api));
    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pumpAndSettle();

    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    expect(
      find.text('Sesija je istekla. Prijavite se ponovo.'),
      findsOneWidget,
    );
    expect(storage.value, isNull);
  });

  testWidgets('an open session ends when its token expires', (
    WidgetTester tester,
  ) async {
    final storage = MemoryAuthStorage()
      ..value = _savedSession(
        _token(DateTime.now().add(const Duration(minutes: 10))),
      );
    final api = LostlyApiService(
      authStorage: storage,
      localStateStorage: MemoryLocalStateStorage(),
      client: MockClient((request) async {
        if (request.url.path == '/api/reports') {
          return _jsonResponse({'reports': [], 'count': 0});
        }
        if (request.url.path == '/api/matches/summary') {
          return _jsonResponse({'count': 0, 'group': ''});
        }
        return _jsonResponse({'message': 'Not found'}, statusCode: 404);
      }),
    );

    await tester.pumpWidget(LostlyApp(apiService: api));
    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);

    await tester.pump(const Duration(minutes: 10));
    await tester.pumpAndSettle();

    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    expect(storage.value, isNull);
  });
}

/// An unsigned token with the given expiry; the app only reads its claims.
String _token(DateTime expiry) {
  String encode(Map<String, Object> value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${encode({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${encode({'exp': expiry.millisecondsSinceEpoch ~/ 1000})}.signature';
}

String _savedSession(String token) => jsonEncode({
  'token': token,
  'user': {
    'id': 'user-id',
    'name': 'Alden Camdzic',
    'email': 'alden@example.test',
  },
});

http.Response _jsonResponse(
  Map<String, Object?> body, {
  int statusCode = 200,
}) => http.Response(
  jsonEncode(body),
  statusCode,
  headers: {'content-type': 'application/json'},
);
