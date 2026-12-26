import 'package:shelf/shelf.dart';

import '../repositories/match_repository.dart';
import 'controller_helpers.dart';

class MatchController {
  MatchController(this._repository);

  final MatchRepository _repository;

  Future<Response> summary(Request request) async {
    final userId = userIdOf(request);
    return jsonResponse(200, await _repository.getPendingSummary(userId));
  }

  Future<Response> list(Request request) async {
    final userId = userIdOf(request);
    final lostItemId = request.url.queryParameters['lost_item_id'];
    if (lostItemId != null && !isUuid(lostItemId)) {
      return jsonResponse(422, {'message': 'Prijava nije ispravna.'});
    }
    return jsonResponse(
      200,
      await _repository.listForUser(
        userId,
        lostItemId: lostItemId,
        requestsOnly: request.url.queryParameters['requests_only'] == 'true',
      ),
    );
  }

  Future<Response> details(Request request, String id) async {
    if (!isUuid(id)) return _notFound();
    final match = await _repository.details(id, userIdOf(request));
    return match == null ? _notFound() : jsonResponse(200, {'match': match});
  }

  Future<Response> dismiss(Request request, String id) async {
    if (!isUuid(id) || !await _repository.dismiss(id, userIdOf(request))) {
      return _notFound();
    }
    return jsonResponse(200, {'dismissed': true});
  }

  Response _notFound() =>
      jsonResponse(404, {'message': 'Poklapanje nije pronađeno.'});
}
