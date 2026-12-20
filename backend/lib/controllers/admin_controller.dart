import 'package:shelf/shelf.dart';

import '../repositories/admin_repository.dart';
import 'controller_helpers.dart';

class AdminController {
  AdminController(this.repository);
  final AdminRepository repository;

  Future<Response> flag(Request request, String id) async {
    final body = await requestBody(request);
    final reason = body?['reason'];
    if (!isUuid(id) || !flagReasonLabels.containsKey(reason)) {
      return jsonResponse(422, {});
    }
    final saved = await repository.flag(
      id,
      userIdOf(request),
      reason as String,
    );
    return jsonResponse(saved ? 201 : 409, {'flagged': saved});
  }

  Future<Response> moderation(Request request) => _asAdmin(
    request,
    null,
    (_) async => jsonResponse(200, {'reports': await repository.moderation()}),
  );

  Future<Response> users(Request request) => _asAdmin(
    request,
    null,
    (_) async => jsonResponse(200, {'users': await repository.users()}),
  );

  Future<Response> userReports(Request request, String id) => _asAdmin(
    request,
    id,
    (_) async =>
        jsonResponse(200, {'reports': await repository.userReports(id)}),
  );

  Future<Response> report(Request request, String id) => _asAdmin(request, id, (
    _,
  ) async {
    final report = await repository.report(id);
    return report == null ? jsonResponse(404, {}) : jsonResponse(200, report);
  });

  Future<Response> incidents(Request request) => _asAdmin(
    request,
    null,
    (_) async => jsonResponse(200, {'incidents': await repository.incidents()}),
  );

  Future<Response> incident(Request request, String id) =>
      _asAdmin(request, id, (_) async {
        final incidents = await repository.incidents(id);
        return incidents.isEmpty
            ? jsonResponse(404, {})
            : jsonResponse(200, {'incident': incidents.single});
      });

  Future<Response> moderate(Request request, String id) => _act(
    request,
    id,
    const {'dismiss', 'remove'},
    (admin, action, note, body) =>
        repository.moderate(id, admin, action, body['warn'] == true),
  );

  Future<Response> manageUser(Request request, String id) => _act(
    request,
    id,
    const {'warn', 'suspend', 'restore'},
    noteRequiredFor: 'warn',
    (admin, action, note, _) => repository.manageUser(
      id,
      admin,
      action,
      note.isEmpty ? 'Upozorenje administratora' : note,
    ),
  );

  Future<Response> review(Request request, String id) => _act(
    request,
    id,
    const {'stolen', 'request_info', 'remove', 'dismiss'},
    noteRequiredFor: 'request_info',
    (admin, action, note, _) => repository.review(id, admin, action, note),
  );

  /// Runs [handle] for an administrator; [id], when given, must be a UUID.
  Future<Response> _asAdmin(
    Request request,
    String? id,
    Future<Response> Function(String admin) handle,
  ) async {
    final admin = userIdOf(request);
    if (!await repository.isAdmin(admin)) return jsonResponse(403, {});
    if (id != null && !isUuid(id)) return jsonResponse(404, {});
    return handle(admin);
  }

  /// Reads `{action, reason}` and runs one of the allowed [actions].
  Future<Response> _act(
    Request request,
    String id,
    Set<String> actions,
    Future<bool> Function(
      String admin,
      String action,
      String note,
      Map<String, dynamic> body,
    )
    save, {
    String? noteRequiredFor,
  }) => _asAdmin(request, id, (admin) async {
    final body = await requestBody(request);
    final action = body?['action'];
    final reason = body?['reason'];
    if (action is! String ||
        (reason != null && (reason is! String || reason.length > 2000))) {
      return jsonResponse(422, {});
    }
    final note = (reason as String?)?.trim() ?? '';
    if (note.isEmpty && action == noteRequiredFor) {
      return jsonResponse(422, {'message': 'Unesite poruku.'});
    }
    if (!actions.contains(action)) return jsonResponse(422, {});
    final saved = await save(admin, action, note, body!);
    return jsonResponse(saved ? 200 : 409, {
      'updated': saved,
      if (!saved)
        'message':
            'Ova stavka je već obrađena. Osvježite listu i pokušajte ponovo.',
    });
  });
}
