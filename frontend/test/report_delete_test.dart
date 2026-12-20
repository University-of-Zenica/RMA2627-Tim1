import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lostly/app/language.dart';
import 'package:lostly/models/item_report.dart';
import 'package:lostly/screens/profile_screen.dart';
import 'package:lostly/services/lostly_api_service.dart';

void main() {
  testWidgets('the owner deletes their report after confirming', (
    tester,
  ) async {
    final requests = <String>[];
    final api = LostlyApiService(
      client: MockClient((request) async {
        requests.add('${request.method} ${request.url.path}');
        return http.Response(
          jsonEncode(
            request.method == 'DELETE' ? {'deleted': true} : {'matches': []},
          ),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final report = ItemReport.fromJson({
      'id': 'report-1',
      'title': 'Keys',
      'createdAt': DateTime.now().toIso8601String(),
      'type': 'LOST',
      'status': 'CLOSED',
      'category': 'Ključevi',
      'reporter': 'Me',
    });
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) =>
            LostlyLanguageScope(language: 'en', child: child!),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await Navigator.push<bool>(
              context,
              MaterialPageRoute(
                builder: (_) => MyReportScreen(report: report, apiService: api),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Delete report'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(requests, isNot(contains('DELETE /api/reports/report-1')));

    await tester.tap(find.byTooltip('Delete report'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(requests, contains('DELETE /api/reports/report-1'));
    expect(result, isTrue);
    expect(api.reportsChanged.value, 1);
  });
}
