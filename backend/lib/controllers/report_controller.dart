import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../repositories/incident_repository.dart';
import '../repositories/report_repository.dart';
import '../models/report_submission.dart';
import '../services/media_storage.dart';
import 'controller_helpers.dart';

class ReportController {
  ReportController(this._repository, this._incidents);

  final ReportRepository _repository;
  final IncidentRepository _incidents;

  Future<Response> publicationOptions(Request request) async {
    final userId = userIdOf(request);
    return jsonResponse(200, {
      'destinations': await _repository.publicationOptions(userId),
    });
  }

  Future<Response> publish(Request request) async {
    final length = int.tryParse(request.headers['content-length'] ?? '');
    if (length != null && length > 1800000) {
      return jsonResponse(413, {'message': 'Fotografije su prevelike.'});
    }
    final submission = ReportSubmission.parse(await requestBody(request));
    if (submission == null) {
      return jsonResponse(422, {
        'message': 'Provjerite podatke o predmetu, lokaciju i fotografije.',
      });
    }
    final userId = userIdOf(request);
    final Map<String, Object?>? report;
    try {
      report = await _repository.publish(userId, submission);
    } on MediaStorageException {
      return jsonResponse(503, {
        'message':
            'Pohrana fotografija trenutno nije dostupna. Pokušajte ponovo.',
      });
    }
    if (report == null) {
      return jsonResponse(422, {
        'message': 'Kategorija ili odredište objave više nije dostupno.',
      });
    }
    return jsonResponse(201, {'report': report});
  }

  Future<Response> list(Request request) async {
    final query = request.url.queryParameters['query']?.trim();
    final status = request.url.queryParameters['status']?.toUpperCase();
    final category = request.url.queryParameters['category']?.trim();
    final rawDaysBack = request.url.queryParameters['days_back'];
    final daysBack = rawDaysBack == null ? null : int.tryParse(rawDaysBack);
    final group = request.url.queryParameters['group']?.trim();
    final communityId = request.url.queryParameters['community_id']?.trim();
    if (communityId != null && communityId.isNotEmpty && !isUuid(communityId)) {
      return jsonResponse(400, {'message': 'Nepoznata zajednica.'});
    }
    final rawRadiusKm = request.url.queryParameters['radius_km'];
    final radiusKm = rawRadiusKm == null ? null : double.tryParse(rawRadiusKm);
    final latitude = double.tryParse(
      request.url.queryParameters['latitude'] ?? '43.8563',
    );
    final longitude = double.tryParse(
      request.url.queryParameters['longitude'] ?? '18.4130',
    );
    if (status != null && !{'LOST', 'FOUND'}.contains(status)) {
      return jsonResponse(400, {'message': 'Nepoznata vrsta prijave.'});
    }
    if (rawDaysBack != null &&
        (daysBack == null || !{1, 7, 30}.contains(daysBack))) {
      return jsonResponse(400, {'message': 'Nepoznat vremenski period.'});
    }
    if (rawRadiusKm != null &&
        (radiusKm == null ||
            !radiusKm.isFinite ||
            radiusKm < 0.5 ||
            radiusKm > 50)) {
      return jsonResponse(400, {
        'message': 'Poluprečnik mora biti između 0.5 i 50 km.',
      });
    }
    if (latitude == null ||
        longitude == null ||
        !latitude.isFinite ||
        !longitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      return jsonResponse(400, {'message': 'Lokacija pretrage nije ispravna.'});
    }

    final params = request.url.queryParameters;
    final city = params['city']?.trim();
    final from = DateTime.tryParse(params['from'] ?? '');
    final until = DateTime.tryParse(params['until'] ?? '');
    if ((params.containsKey('from') || params.containsKey('until')) &&
        (from == null || until == null || !from.isBefore(until))) {
      return jsonResponse(400, {'message': 'Neispravan raspon datuma.'});
    }
    final reports = await _repository.searchReports(
      from: from,
      until: until,
      oldest: params['sort'] == 'oldest',
      myGroups: params['my_groups'] == 'true',
      userId: request.context['userId'] as String?,
      query: query == null || query.isEmpty ? null : query,
      status: status,
      category: category,
      daysBack: daysBack,
      group: group == null || group.isEmpty ? null : group,
      communityId: communityId == null || communityId.isEmpty
          ? null
          : communityId,
      city: city == null || city.isEmpty ? null : city,
      radiusKm: radiusKm,
      latitude: latitude,
      longitude: longitude,
    );
    return jsonResponse(200, {'reports': reports, 'count': reports.length});
  }

  Future<Response> mine(Request request) async {
    final userId = userIdOf(request);
    final reports = await _repository.userReports(userId);
    return jsonResponse(200, {'reports': reports});
  }

  Future<Response> summary(Request request) async {
    final userId = userIdOf(request);
    return jsonResponse(200, await _repository.userSummary(userId));
  }

  Future<Response> matches(Request request, String reportId) async {
    if (!isUuid(reportId)) {
      return jsonResponse(400, {'message': 'ID prijave nije ispravan.'});
    }
    final matches = await _repository.reportMatches(
      reportId: reportId,
      userId: userIdOf(request),
    );
    return jsonResponse(200, {'matches': matches});
  }

  Future<Response> delete(Request request, String reportId) async {
    if (!isUuid(reportId)) {
      return jsonResponse(400, {'message': 'ID prijave nije ispravan.'});
    }
    final deleted = await _repository.deleteReport(
      reportId: reportId,
      userId: userIdOf(request),
    );
    return deleted
        ? jsonResponse(200, {'deleted': true})
        : jsonResponse(404, {'message': 'Prijava nije pronađena.'});
  }

  Future<Response> close(Request request, String reportId) async {
    if (!isUuid(reportId)) {
      return jsonResponse(400, {'message': 'ID prijave nije ispravan.'});
    }
    final body = await requestBody(request);
    const reasons = {
      'RETURNED_THROUGH_LOSTLY',
      'FOUND_MYSELF',
      'NO_LONGER_LOOKING',
    };
    final reason = stringValue(body?['reason']);
    if (reason == null || !reasons.contains(reason)) {
      return jsonResponse(422, {'message': 'Odaberite razlog zatvaranja.'});
    }

    final userId = userIdOf(request);
    final closed = await _repository.closeReport(
      reportId: reportId,
      userId: userId,
      reason: reason,
    );
    if (!closed) {
      return jsonResponse(404, {'message': 'Otvorena prijava nije pronađena.'});
    }
    return jsonResponse(200, {'status': 'CLOSED', 'closedReason': reason});
  }

  Future<Response> update(Request request, String reportId) async {
    if (!isUuid(reportId)) {
      return jsonResponse(400, {'message': 'ID prijave nije ispravan.'});
    }
    final body = await requestBody(request);
    final title = stringValue(body?['title'])?.trim();
    final rawDescription = body?['description'];
    final rawLocation = body?['location'];
    final privateDetail = body?['privateDetail'];
    if (title == null ||
        title.isEmpty ||
        title.length > 180 ||
        (rawDescription != null &&
            (rawDescription is! String || rawDescription.length > 5000)) ||
        (rawLocation != null &&
            (rawLocation is! String || rawLocation.length > 180)) ||
        (privateDetail != null &&
            (privateDetail is! String || privateDetail.length > 500))) {
      return jsonResponse(422, {'message': 'Provjerite unesene podatke.'});
    }
    final description = rawDescription is String ? rawDescription : null;
    final location = rawLocation is String ? rawLocation : null;

    final userId = userIdOf(request);
    final updated = await _repository.updateReport(
      reportId: reportId,
      userId: userId,
      title: title,
      description: description,
      location: location,
      privateDetail: privateDetail as String?,
    );
    if (!updated) {
      return jsonResponse(404, {'message': 'Otvorena prijava nije pronađena.'});
    }
    return jsonResponse(200, {'updated': true});
  }

  Future<Response> createIncident(Request request, String reportId) async {
    final length = int.tryParse(request.headers['content-length'] ?? '');
    if (length != null && length > 1800000) return jsonResponse(413, {});
    final body = await requestBody(request);
    if (body == null) return jsonResponse(422, {});
    final id = body['id'];
    final description = body['description'];
    final location = body['location'];
    final occurred = body['occurredAt'];
    final occurredAt = occurred is String ? DateTime.tryParse(occurred) : null;
    final photos = body['photos'];
    final latitude = body['latitude'];
    final longitude = body['longitude'];
    if (!isUuid(reportId) ||
        id is! String ||
        !isUuid(id) ||
        !const {
          'POTENTIAL_THEFT',
          'ABUSE',
          'FAKE_LISTING',
          'OWNERSHIP_DISPUTE',
        }.contains(body['type']) ||
        description is! String ||
        description.trim().isEmpty ||
        description.runes.length > 2000 ||
        location is! String ||
        location.length > 250 ||
        occurredAt == null ||
        occurredAt.year < 1 ||
        occurredAt.year > 9999 ||
        (latitude == null) != (longitude == null) ||
        (latitude != null && (latitude is! num || latitude.abs() > 90)) ||
        (longitude != null && (longitude is! num || longitude.abs() > 180)) ||
        photos is! List ||
        photos.length > 3 ||
        !photos.every(_isIncidentPhoto)) {
      return jsonResponse(422, {});
    }
    body['occurredAt'] = occurredAt.toUtc().toIso8601String();
    final user = userIdOf(request);
    await _incidents.createIncident(reportId, user, body);
    final saved = await _incidents.incidents(user, id: id, reportId: reportId);
    return saved.isEmpty
        ? jsonResponse(404, {})
        : jsonResponse(201, saved.single);
  }

  bool _isIncidentPhoto(Object? photo) {
    if (photo is! String || photo.length > 550000) return false;
    try {
      final bytes = base64Decode(photo);
      if (bytes.length < 12) return false;
      final header = latin1.decode(bytes.sublist(0, 12));
      return header.startsWith('\x89PNG\r\n\x1a\n') ||
          header.startsWith('\xff\xd8\xff') ||
          header.startsWith('GIF87a') ||
          header.startsWith('GIF89a') ||
          header.startsWith('BM') ||
          (header.startsWith('RIFF') && header.endsWith('WEBP'));
    } on FormatException {
      return false;
    }
  }

  Future<Response> incidents(Request request, [String? id]) async {
    if (id != null && !isUuid(id)) return jsonResponse(404, {});
    final result = await _incidents.incidents(userIdOf(request), id: id);
    if (id == null) return jsonResponse(200, {'incidents': result});
    return result.isEmpty
        ? jsonResponse(404, {})
        : jsonResponse(200, result.single);
  }

  Future<Response> replyToIncident(Request request, String id) async {
    if (!isUuid(id)) return jsonResponse(404, {});
    final body = await requestBody(request);
    final message = body?['message'];
    if (message is! String ||
        message.trim().isEmpty ||
        message.trim().length > 2000) {
      return jsonResponse(422, {'message': 'Unesite odgovor.'});
    }
    final saved = await _incidents.replyToIncident(
      userIdOf(request),
      id,
      message.trim(),
    );
    if (!saved) {
      return jsonResponse(409, {
        'message': 'Za ovu prijavu se trenutno ne traže dodatni podaci.',
      });
    }
    return jsonResponse(200, {'replied': true});
  }

  Future<Response> flagPotentialTheft(Request request, String reportId) async {
    if (!isUuid(reportId)) {
      return jsonResponse(400, {'message': 'ID prijave nije ispravan.'});
    }
    final userId = userIdOf(request);
    final flagged = await _incidents.flagPotentialTheft(
      reportId: reportId,
      userId: userId,
    );
    if (!flagged) {
      return jsonResponse(404, {
        'message': 'Otvorena prijava nije pronađena ili je već označena.',
      });
    }
    return jsonResponse(201, {'flagged': true});
  }

  Future<Response> details(Request request, String id) async {
    if (!isUuid(id)) {
      return jsonResponse(400, {'message': 'Neispravan ID.'});
    }
    final result = await _repository.details(id, userIdOf(request));
    return result == null
        ? jsonResponse(404, {'message': 'Prijava nije dostupna.'})
        : jsonResponse(200, result);
  }

  Future<Response> pickup(Request request, String id) async {
    final body = await requestBody(request);
    final match = body?['matchId'];
    final message = body?['message'];
    if (!isUuid(id) ||
        !isUuid(match) ||
        message is! String ||
        message.trim().isEmpty ||
        message.length > 500) {
      return jsonResponse(422, {
        'message': 'Provjerite zahtjev za preuzimanje.',
      });
    }
    final ok = await _repository.requestPickup(
      id,
      match as String,
      userIdOf(request),
      message.trim(),
    );
    return ok
        ? jsonResponse(200, {'sent': true})
        : jsonResponse(409, {
            'message': 'Zahtjev je već poslan ili predmet više nije dostupan.',
          });
  }

  Future<Response> answerPickup(Request request, String id) async {
    final body = await requestBody(request);
    final match = body?['matchId'];
    final accept = body?['accept'];
    if (!isUuid(id) || !isUuid(match) || accept is! bool) {
      return jsonResponse(422, {'message': 'Provjerite odgovor na zahtjev.'});
    }
    final ok = await _repository.answerPickup(
      id,
      match as String,
      userIdOf(request),
      accept: accept,
    );
    return ok
        ? jsonResponse(200, {'answered': true})
        : jsonResponse(409, {
            'message': 'Zahtjev je već obrađen. Osvježite prijavu.',
          });
  }
}
