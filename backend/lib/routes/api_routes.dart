import 'package:shelf_router/shelf_router.dart';
import 'package:shelf/shelf.dart';

import '../controllers/auth_controller.dart';
import '../controllers/admin_controller.dart';
import '../controllers/catalog_controller.dart';
import '../controllers/chat_controller.dart';
import '../controllers/community_controller.dart';
import '../controllers/health_controller.dart';
import '../controllers/match_controller.dart';
import '../controllers/notification_controller.dart';
import '../controllers/report_controller.dart';
import '../controllers/user_settings_controller.dart';
import '../middleware/auth_middleware.dart';
import '../services/jwt_service.dart';

/// Endpoints that work without signing in. Everything else needs a token.
final _publicPaths = RegExp(
  r'^api/(health|auth/[a-z-]+|categories|communities/invites/preview/[^/]+)$',
);

class ApiRoutes {
  ApiRoutes({
    required this.healthController,
    required this.adminController,
    required this.authController,
    required this.catalogController,
    required this.reportController,
    required this.matchController,
    required this.notificationController,
    required this.userSettingsController,
    required this.chatController,
    required this.communityController,
    required this.jwtService,
  });

  final HealthController healthController;
  final AdminController adminController;
  final AuthController authController;
  final CatalogController catalogController;
  final ReportController reportController;
  final MatchController matchController;
  final NotificationController notificationController;
  final UserSettingsController userSettingsController;
  final ChatController chatController;
  final CommunityController communityController;
  final JwtService jwtService;

  Handler get handler {
    final signedIn = authMiddleware(jwtService, authController.isActive);
    final routes = router.call;
    final protectedRoutes = signedIn(routes);
    return (request) {
      final path = request.url.path;
      final public =
          _publicPaths.hasMatch(path) ||
          // Anyone can browse reports; a token adds the viewer's own access.
          (path == 'api/reports' &&
              request.method == 'GET' &&
              !request.headers.containsKey('authorization'));
      return public ? routes(request) : protectedRoutes(request);
    };
  }

  Router get router {
    final router = Router();
    final admin = adminController;
    final auth = authController;
    final catalog = catalogController;
    final chat = chatController;
    final community = communityController;
    final match = matchController;
    final notifications = notificationController;
    final report = reportController;
    final settings = userSettingsController;

    router
      ..get('/api/health', healthController.health)
      ..get('/api/admin/moderation', admin.moderation)
      ..get('/api/admin/users', admin.users)
      ..get('/api/admin/incidents', admin.incidents)
      ..get('/api/admin/reports/<id>', admin.report)
      ..get('/api/admin/incidents/<id>', admin.incident)
      ..get('/api/admin/users/<id>/reports', admin.userReports)
      ..post('/api/admin/moderation/<id>', admin.moderate)
      ..post('/api/admin/users/<id>', admin.manageUser)
      ..post('/api/admin/incidents/<id>', admin.review)
      ..post('/api/reports/<id>/flag', admin.flag)
      ..post('/api/auth/register', auth.register)
      ..post('/api/auth/login', auth.login)
      ..post('/api/auth/forgot-password', auth.forgotPassword)
      ..get('/api/auth/reset-password', auth.resetPasswordPage)
      ..post('/api/auth/reset-password', auth.resetPassword)
      ..get('/api/categories', catalog.categories)
      ..get('/api/events', catalog.events)
      ..get('/api/communities/my', community.my)
      ..get('/api/communities/discover', community.discover)
      ..post('/api/communities', community.create)
      ..get('/api/communities/invites/preview/<code>', community.previewInvite)
      ..post('/api/communities/join', community.join)
      ..delete('/api/communities/<id>/membership', community.leave)
      ..get('/api/communities/events/<eventId>', community.eventDetails)
      ..post('/api/communities/<id>/events', community.createEvent)
      ..post(
        '/api/communities/<id>/invites/regenerate',
        community.regenerateInvite,
      )
      ..get('/api/communities/<id>', community.details)
      ..get('/api/reports', report.list)
      ..post('/api/reports', report.publish)
      ..get('/api/reports/publication-options', report.publicationOptions)
      ..patch('/api/users/me/nearby-location', settings.updateNearbyLocation)
      ..get('/api/matches/summary', match.summary)
      ..get('/api/matches', match.list)
      ..get('/api/matches/<id>', match.details)
      ..post('/api/matches/<id>/dismiss', match.dismiss)
      ..get('/api/users/me/reports', report.mine)
      ..get('/api/users/me/summary', report.summary)
      ..get('/api/users/me/notifications', notifications.list)
      ..patch('/api/users/me/notifications', notifications.markRead)
      ..post('/api/users/me/push-token', notifications.registerPushToken)
      ..delete('/api/users/me/push-token', notifications.removePushToken)
      ..get('/api/users/me/settings', settings.get)
      ..get('/api/reports/<reportId>/matches', report.matches)
      ..patch('/api/users/me', auth.updateProfile)
      ..delete('/api/users/me', auth.deleteAccount)
      ..patch('/api/users/me/password', auth.changePassword)
      ..patch('/api/users/me/settings', settings.update)
      ..patch('/api/reports/<reportId>', report.update)
      ..post('/api/reports/<reportId>/close', report.close)
      ..delete('/api/reports/<reportId>', report.delete)
      ..post('/api/reports/<reportId>/incident', report.flagPotentialTheft)
      ..post('/api/reports/<id>/incidents', report.createIncident)
      ..get('/api/incidents', report.incidents)
      ..post('/api/incidents/<id>/reply', report.replyToIncident)
      ..get(
        '/api/incidents/<id>',
        (Request request, String id) => report.incidents(request, id),
      )
      ..get('/api/conversations', chat.list)
      ..post('/api/conversations', chat.open)
      ..get('/api/conversations/<id>/messages', chat.messages)
      ..post('/api/conversations/<id>/messages', chat.send)
      ..get('/api/messages/<id>/image', chat.image)
      ..get('/api/conversations/unread', chat.unread)
      ..get('/api/reports/<reportId>', report.details)
      ..post('/api/reports/<id>/pickup', report.pickup)
      ..post('/api/reports/<id>/pickup/answer', report.answerPickup);
    return router;
  }
}
