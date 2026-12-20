import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lostly/app/language.dart';
import 'package:lostly/models/item_report.dart';
import 'package:lostly/screens/incident_screen.dart';
import 'package:lostly/services/lostly_api_service.dart';
import 'package:lostly/theme/theme.dart';

void main() {
  for (final language in ['bs', 'en']) {
    for (final dark in [false, true]) {
      testWidgets('incident submission and PDF in $language, dark=$dark', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final report = ItemReport.fromJson({
          'id': 'a61cb8cf-8c24-4819-a4de-799a79fe9a2c',
          'title': 'Crni kožni novčanik',
          'createdAt': '2026-11-30T13:10:00Z',
          'type': 'FOUND',
          'category': 'Novčanici i torbe',
          'reporter': 'Amra Hodžić',
          'location': 'Ferhadija, Sarajevo',
        });
        Map<String, dynamic>? submission;
        late Map<String, dynamic> receipt;
        final submitted = Completer<void>();
        final api = LostlyApiService(
          client: MockClient((request) async {
            if (request.method == 'GET') {
              final history = request.url.path.endsWith('/incidents');
              return http.Response(
                jsonEncode(
                  history
                      ? {
                          'incidents': [receipt],
                        }
                      : receipt,
                ),
                200,
                headers: {'content-type': 'application/json; charset=utf-8'},
              );
            }
            expect(
              request.url.path,
              endsWith('/reports/${report.id}/incidents'),
            );
            submission = jsonDecode(request.body) as Map<String, dynamic>;
            await submitted.future;
            receipt = {
              ...submission!,
              'title': report.title,
              'reportId': report.id,
              'reportType': report.type,
              'category': report.category,
              'reporter': 'Amra Hodžić',
              'city': 'Sarajevo',
              'createdAt': DateTime.now().toUtc().toIso8601String(),
              'status': 'OPEN',
            };
            return http.Response(
              jsonEncode(receipt),
              201,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? LostlyTheme.dark : LostlyTheme.light,
            builder: (_, child) =>
                LostlyLanguageScope(language: language, child: child!),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => reportProblem(context, api, report),
                  child: const Text('Start'),
                ),
              ),
            ),
          ),
        );
        String label(String bs, String en) => language == 'bs' ? bs : en;
        final home = label('Nazad na početnu', 'Back to home');
        void expectNoHome() {
          expect(find.text(home), findsNothing);
          expect(find.text(label('Početna', 'Home')), findsNothing);
        }

        Future<void> tap(String value) async {
          await tester.tap(find.text(value));
          await tester.pumpAndSettle();
        }

        await tap('Start');
        expect(
          find.text(label('Prijavi problem', 'Report a problem')),
          findsOneWidget,
        );
        expectNoHome();
        await tap(label('Odustani', 'Cancel'));
        expect(find.text('Start'), findsOneWidget);
        await tap('Start');
        await tap(label('Sumnja na krađu', 'Suspected theft'));
        expectNoHome();
        final send = find.text(label('Pošalji prijavu', 'Send report'));
        expect(
          tester
              .widget<ElevatedButton>(
                find.ancestor(of: send, matching: find.byType(ElevatedButton)),
              )
              .onPressed,
          isNull,
        );
        await tester.enterText(
          find.byType(TextField),
          'Tražila je novac unaprijed.',
        );
        await tester.pump();
        await tester.tap(send);
        await tester.pump();
        expectNoHome();
        submitted.complete();
        await tester.pumpAndSettle();
        expect(submission?['type'], 'POTENTIAL_THEFT');
        expect(submission?['description'], 'Tražila je novac unaprijed.');
        expect(submission?['location'], 'Ferhadija, Sarajevo');
        expect(
          find.text(label('Prijava je poslana', 'Report submitted')),
          findsOneWidget,
        );
        expect(find.widgetWithText(TextButton, home), findsOneWidget);
        expect(find.byIcon(Icons.home_outlined), findsNothing);
        await tap(label('Preuzmi PDF izvještaj', 'Download PDF report'));
        expectNoHome();
        expect(
          find.text(label('Izvještaj o incidentu', 'Incident report')),
          findsNWidgets(2),
        );

        Uint8List? exported;
        const sharing = MethodChannel('dev.fluttercommunity.plus/share');
        const paths = MethodChannel('plugins.flutter.io/path_provider');
        final messenger = tester.binding.defaultBinaryMessenger;
        final folder = Directory.systemTemp.createTempSync('lostly-share-');
        messenger.setMockMethodCallHandler(paths, (_) async => folder.path);
        messenger.setMockMethodCallHandler(sharing, (call) async {
          expect(call.method, 'share');
          final args = call.arguments as Map;
          expect(args['mimeTypes'], ['application/pdf']);
          final path = (args['paths'] as List).single as String;
          expect(path, endsWith('.pdf'));
          exported = File(path).readAsBytesSync();
          return '';
        });
        addTearDown(() {
          messenger.setMockMethodCallHandler(sharing, null);
          messenger.setMockMethodCallHandler(paths, null);
          folder.deleteSync(recursive: true);
        });
        await tester.runAsync(() async {
          await tester.tap(find.text(label('Podijeli', 'Share')));
          for (var attempt = 0; attempt < 100 && exported == null; attempt++) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
        });
        await tester.pumpAndSettle();
        expect(exported?.take(5), ascii.encode('%PDF-'));
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        await tap(label('Moje sigurnosne prijave', 'My safety reports'));
        expectNoHome();
        await tap(label('Sumnja na krađu', 'Suspected theft'));
        expectNoHome();
        expect(
          find.text(label('Preuzmi PDF izvještaj', 'Download PDF report')),
          findsOneWidget,
        );
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        await tap(home);
        expect(find.text('Start'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
