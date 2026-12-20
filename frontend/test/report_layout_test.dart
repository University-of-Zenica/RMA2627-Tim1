import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lostly/app/language.dart';
import 'package:lostly/models/item_report.dart';
import 'package:lostly/models/lostly_user.dart';
import 'package:lostly/navigation/lostly_navigation.dart';
import 'package:lostly/screens/profile_screen.dart';
import 'package:lostly/services/lostly_api_service.dart';
import 'package:lostly/theme/theme.dart';

void main() {
  testWidgets(
    'narrow English navigation and closed timeline fit with large dark-mode text',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 780);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final api = LostlyApiService(
        client: MockClient(
          (request) async => http.Response(
            jsonEncode({'matches': [], 'count': 1}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ),
        ),
      );
      final report = ItemReport.fromJson({
        'id': 'report-id',
        'title': 'Wallet with a long description for the report detail',
        'createdAt': DateTime.now().toIso8601String(),
        'type': 'LOST',
        'status': 'CLOSED',
        'closedReason': 'RETURNED_THROUGH_LOSTLY',
        'category': 'Novčanici',
        'reporter': 'Test user',
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: LostlyTheme.dark,
          builder: (context, child) => LostlyLanguageScope(
            language: 'en',
            child: MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(1.45)),
              child: child!,
            ),
          ),
          home: Scaffold(
            body: MyReportScreen(report: report, apiService: api),
            bottomNavigationBar: LostlyNavigation(
              selectedIndex: 2,
              user: const LostlyUser(id: 'u', name: 'Test', email: 't@t.ba'),
              apiService: api,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final label in [
        'Home',
        'Map',
        'Communities',
        'Messages',
        'Profile',
      ]) {
        expect(
          tester.renderObject<RenderParagraph>(find.text(label)).maxLines,
          1,
        );
      }
      await tester.scrollUntilVisible(find.text('Report is closed'), 150);
      expect(find.text('Report is closed'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
