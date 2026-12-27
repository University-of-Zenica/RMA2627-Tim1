import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../config/config.dart';
import '../models/chat_message.dart';
import '../models/chat_preview.dart';
import '../models/community.dart';
import '../models/item_report.dart';
import '../models/lostly_notification.dart';
import '../models/lostly_settings.dart';
import '../models/lostly_user.dart';
import '../models/event_zone.dart';
import 'device_location.dart';

class LostlyApiException implements Exception {
  const LostlyApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class LostlyNetworkException extends LostlyApiException {
  const LostlyNetworkException(super.message);
}

class MatchSummary {
  const MatchSummary({required this.count, required this.group});

  final int count;
  final String group;
}

class MatchLostItem {
  const MatchLostItem({
    required this.id,
    required this.title,
    required this.matchCount,
    this.isFound = false,
  });

  final String id;
  final String title;
  final int matchCount;
  final bool isFound;

  factory MatchLostItem.fromJson(Map<String, dynamic> json) => MatchLostItem(
    id: json['id'] as String,
    title: json['title'] as String,
    matchCount: json['matchCount'] as int? ?? 0,
    isFound: json['type'] == 'FOUND',
  );
}

class MatchReport {
  const MatchReport({
    required this.id,
    required this.type,
    required this.title,
    this.createdAt,
    this.location,
    this.category,
    this.description,
    this.colors = const [],
    this.occurredOn,
    this.occurredTime,
    this.latitude,
    this.longitude,
    this.communityId,
    this.communityName,
    this.eventId,
    this.eventTitle,
    this.reporter,
    this.photoUrl,
  });

  final String? id;
  final String type;
  final String title;
  final String? createdAt;
  final String? location;
  final String? category;
  final String? description;
  final List<String> colors;
  final String? occurredOn;
  final String? occurredTime;
  final double? latitude;
  final double? longitude;
  final String? communityId;
  final String? communityName;
  final String? eventId;
  final String? eventTitle;
  final String? reporter;
  final String? photoUrl;

  factory MatchReport.fromItemReport(ItemReport report) =>
      MatchReport.fromJson(report.toJson());

  factory MatchReport.fromJson(Map<String, dynamic> json) => MatchReport(
    id: json['id'] as String,
    type: json['type'] as String? ?? '',
    title: json['title'] as String? ?? '',
    createdAt: json['createdAt'] as String?,
    location: json['location'] as String?,
    category: json['category'] as String?,
    description: json['description'] as String?,
    colors: (json['colors'] as List?)?.whereType<String>().toList() ?? const [],
    occurredOn: json['occurredOn'] as String?,
    occurredTime: json['occurredTime'] as String?,
    latitude: (json['latitude'] as num?)?.toDouble(),
    longitude: (json['longitude'] as num?)?.toDouble(),
    communityId: json['communityId'] as String?,
    communityName: json['communityName'] as String?,
    eventId: json['eventId'] as String?,
    eventTitle: json['eventTitle'] as String?,
    reporter: json['reporter'] as String?,
    photoUrl: json['photoUrl'] as String?,
  );
}

class MatchReason {
  const MatchReason({
    required this.criterion,
    required this.detail,
    this.matched,
    this.words = const [],
    this.wordCount,
    this.distanceMeters,
  });

  final String criterion;
  final String detail;
  final bool? matched;
  final List<String> words;
  final int? wordCount;
  final int? distanceMeters;

  factory MatchReason.fromJson(Map<String, dynamic> json) => MatchReason(
    criterion: json['criterion'] as String? ?? '',
    detail: json['detail'] as String? ?? '',
    matched: json['matched'] as bool?,
    words: (json['words'] as List?)?.whereType<String>().toList() ?? const [],
    wordCount: json['wordCount'] as int?,
    distanceMeters: json['distanceMeters'] as int?,
  );
}

class MatchDetails {
  const MatchDetails({
    required this.id,
    required this.status,
    required this.lostItem,
    required this.foundItem,
    this.score,
    this.similarityPercent,
    this.conversationId,
    this.requestStatus,
    this.isFinder = false,
    this.requestMessage,
    this.isReportMatchSummary = false,
    this.reasons = const [],
  });

  final String id;
  final String status;
  final MatchReport lostItem;
  final MatchReport foundItem;
  final double? score;
  final int? similarityPercent;
  final String? conversationId;

  /// PENDING, ACCEPTED or REJECTED once the owner asked for the item.
  final String? requestStatus;
  final List<MatchReason> reasons;
  final bool isFinder;
  final String? requestMessage;
  final bool isReportMatchSummary;

  MatchReport get ownedReport => isFinder ? foundItem : lostItem;
  MatchReport get candidate => isFinder ? lostItem : foundItem;

  factory MatchDetails.fromJson(Map<String, dynamic> json) => MatchDetails(
    id: json['id'] as String,
    status: json['status'] as String? ?? 'new',
    lostItem: MatchReport.fromJson(
      (json['lostItem'] as Map).cast<String, dynamic>(),
    ),
    foundItem: MatchReport.fromJson(
      (json['foundItem'] as Map).cast<String, dynamic>(),
    ),
    score: (json['score'] as num?)?.toDouble(),
    similarityPercent: _matchPercent(json),
    conversationId: json['conversationId'] as String?,
    requestStatus: json['requestStatus'] as String?,
    isFinder: json['isFinder'] == true,
    requestMessage: json['requestMessage'] as String?,
    reasons: [
      for (final reason in json['matchReasons'] as List? ?? const [])
        MatchReason.fromJson((reason as Map).cast<String, dynamic>()),
    ],
  );

  factory MatchDetails.fromResponse(Map<String, dynamic> json) =>
      MatchDetails.fromJson((json['match'] as Map).cast<String, dynamic>());

  /// The per-report endpoint also works with servers which only return
  /// lost-owner matches from /matches. It provides the real match ID and
  /// request status, even when the candidate's full details are unavailable.
  factory MatchDetails.fromFoundReport(
    MatchReport foundItem,
    ReportMatch match,
  ) => MatchDetails(
    id: match.id,
    status: match.status,
    lostItem: MatchReport(
      id: null,
      type: 'LOST',
      title: match.title,
      location: match.location,
      reporter: match.reporter,
    ),
    foundItem: foundItem,
    score: match.score,
    similarityPercent: match.score == null
        ? null
        : (match.score! * 100).round(),
    requestStatus: match.requestStatus,
    requestMessage: match.requestMessage,
    isFinder: true,
    isReportMatchSummary: true,
  );
}

int? _matchPercent(Map<String, dynamic> json) {
  final percent = json['similarityScore'];
  if (percent is num) return percent.round();
  final score = json['score'];
  return score is num ? (score * 100).round() : null;
}

class MatchList {
  const MatchList({
    required this.lostItems,
    required this.matches,
    this.foundItems = const [],
  });

  final List<MatchLostItem> lostItems;
  final List<MatchLostItem> foundItems;
  List<MatchLostItem> get reports => [...lostItems, ...foundItems];
  final List<MatchDetails> matches;

  factory MatchList.fromJson(Map<String, dynamic> json) => MatchList(
    lostItems: [
      for (final item in json['lostItems'] as List? ?? const [])
        MatchLostItem.fromJson((item as Map).cast<String, dynamic>()),
    ],
    foundItems: [
      for (final item in json['foundItems'] as List? ?? const [])
        MatchLostItem.fromJson((item as Map).cast<String, dynamic>()),
    ],
    matches: [
      for (final match in json['matches'] as List? ?? const [])
        MatchDetails.fromJson((match as Map).cast<String, dynamic>()),
    ],
  );
}

class ProfileSummary {
  const ProfileSummary({
    required this.communities,
    required this.incidents,
    required this.returned,
    this.communityNames = const [],
    this.incidentTitles = const [],
    this.unreadMessages = 0,
  });

  final int communities;
  final int incidents;
  final int returned;
  final List<String> communityNames;
  final List<String> incidentTitles;
  final int unreadMessages;
}

class ReportMatch {
  const ReportMatch({
    required this.id,
    required this.score,
    required this.title,
    required this.location,
    required this.reporter,
    required this.status,
    required this.requestStatus,
    required this.requester,
    this.requestMessage,
  });

  final String id;
  final double? score;
  final String title;
  final String? location;
  final String reporter;
  final String status;
  final String? requestStatus;
  final String? requester;
  final String? requestMessage;

  factory ReportMatch.fromJson(Map<String, dynamic> json) => ReportMatch(
    id: json['id'] as String,
    score: (json['score'] as num?)?.toDouble(),
    title: json['title'] as String,
    location: json['location'] as String?,
    reporter: json['reporter'] as String,
    status: json['status'] as String,
    requestStatus: json['requestStatus'] as String?,
    requester: json['requester'] as String?,
    requestMessage: json['requestMessage'] as String?,
  );
}

abstract interface class AuthStorage {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> clear();
}

abstract interface class LocalStateStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class _SecureAuthStorage implements AuthStorage {
  static const _key = 'lostly_session';

  final _storage = const FlutterSecureStorage();

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String value) => _storage.write(key: _key, value: value);

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

class _SecureLocalStateStorage implements LocalStateStorage {
  final _storage = const FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class LostlyApiService {
  static const _reportDraftKey = 'lostly_report_draft';

  static final shared = LostlyApiService();

  LostlyApiService({
    http.Client? client,
    AuthStorage? authStorage,
    LocalStateStorage? localStateStorage,
    this.deviceLocation = foregroundLocation,
  }) : _client = client ?? http.Client(),
       _baseUri = Uri.parse(AppConfig.apiBaseUrl),
       _authStorage = authStorage ?? _SecureAuthStorage(),
       _localStateStorage = localStateStorage ?? _SecureLocalStateStorage();

  final http.Client _client;
  final Uri _baseUri;
  final AuthStorage _authStorage;
  final LocalStateStorage _localStateStorage;
  final DeviceLocationReader deviceLocation;

  /// Changes when the user publishes or deletes a report.
  final reportsChanged = ValueNotifier<int>(0);
  final offlineStatus = ValueNotifier(false);
  final cachedReportsSyncedAt = ValueNotifier<DateTime?>(null);
  String? _accessToken;
  (LatLng, DateTime)? _recentLocation;
  (LatLng, DateTime)? _manualLocation;

  /// The user allowed location for this session (for example "Allow this
  /// time" in the browser) without turning it on in the settings.
  bool _locationAllowedThisSession = false;
  final preferences = ValueNotifier(const LostlySettings());
  final signedIn = ValueNotifier(false);

  /// Changes each time the session ends without the user signing out: the
  /// token expired or the server stopped accepting it.
  final sessionExpired = ValueNotifier(0);
  Timer? _expiryTimer;

  LatLng? get searchLocation {
    final manual = _manualLocation;
    if (manual != null &&
        DateTime.now().difference(manual.$2) < const Duration(minutes: 30)) {
      return manual.$1;
    }
    return preferences.value.locationMode == 'while_using' ||
            _locationAllowedThisSession
        ? _deviceLocationWithin(const Duration(minutes: 30))
        : null;
  }

  LatLng? _deviceLocationWithin(Duration age) {
    final recent = _recentLocation;
    return recent != null && DateTime.now().difference(recent.$2) < age
        ? recent.$1
        : null;
  }

  Future<LatLng?> locate({bool requestPermission = false}) async {
    final token = _accessToken;
    bool allowed() =>
        preferences.value.locationMode == 'while_using' ||
        requestPermission ||
        _locationAllowedThisSession;
    if (!allowed()) return null;
    // A position from the last minute is good enough and needs no lookup.
    final cached = _deviceLocationWithin(const Duration(minutes: 1));
    if (cached != null) return cached;
    final point = await deviceLocation(
      allowed: true,
      requestPermission: requestPermission || _locationAllowedThisSession,
    );
    if (token != _accessToken || !allowed()) return null;
    if (point == null) {
      // A slow or failed lookup is not a refusal: keep the last position.
      return _deviceLocationWithin(const Duration(minutes: 30));
    }
    _recentLocation = (point, DateTime.now());
    if (requestPermission) _locationAllowedThisSession = true;
    return point;
  }

  void setManualLocation(LatLng point) {
    _manualLocation = (point, DateTime.now());
  }

  Future<LostlyUser> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final json = await _request(
      'POST',
      '/auth/register',
      body: {'name': name, 'email': email, 'password': password},
    );
    return _acceptAuthentication(json);
  }

  Future<LostlyUser> login({
    required String email,
    required String password,
  }) async {
    final json = await _request(
      'POST',
      '/auth/login',
      body: {'email': email, 'password': password},
    );
    return _acceptAuthentication(json);
  }

  Future<String> forgotPassword(String email) async {
    final json = await _request(
      'POST',
      '/auth/forgot-password',
      body: {'email': email},
    );
    return json['message'] as String;
  }

  Future<LostlyUser> updateProfile({
    required String name,
    required String? phone,
    required String? city,
    String? avatar,
  }) async {
    final json = await _request(
      'PATCH',
      '/users/me',
      body: {'name': name, 'phone': phone, 'city': city, 'avatar': ?avatar},
    );
    final user = LostlyUser.fromJson(json['user'] as Map<String, dynamic>);
    final token = _accessToken;
    if (token != null) await _saveSession(token, user);
    return user;
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final json = await _request(
      'PATCH',
      '/users/me/password',
      body: {'currentPassword': currentPassword, 'newPassword': newPassword},
    );
    // Older tokens stop working after a password change, so keep the new one.
    final token = json['token'];
    final saved = await _authStorage.read();
    if (token is! String || token.isEmpty || saved == null) return;
    final session = jsonDecode(saved) as Map<String, dynamic>;
    await _authStorage.write(jsonEncode({...session, 'token': token}));
    _accessToken = token;
    _watchExpiry();
  }

  Future<LostlySettings> getSettings() async {
    final token = _accessToken;
    final json = await _request('GET', '/users/me/settings');
    final settings = LostlySettings.fromJson(
      json['settings'] as Map<String, dynamic>,
    );
    if (token == _accessToken) preferences.value = settings;
    return settings;
  }

  Future<LostlySettings> updateSettings(LostlySettings settings) async {
    final token = _accessToken;
    final json = await _request(
      'PATCH',
      '/users/me/settings',
      body: settings.toJson(),
    );
    final saved = LostlySettings.fromJson(
      json['settings'] as Map<String, dynamic>,
    );
    if (token == _accessToken) {
      if (saved.locationMode == 'never') {
        _recentLocation = null;
        _locationAllowedThisSession = false;
      }
      preferences.value = saved;
    }
    return saved;
  }

  String? _pushToken;
  Future<void>? _pushRegistration;
  bool _loggingOut = false;
  bool pushNotificationsActive = false;

  Future<void> registerPushToken(String token) async {
    if (!signedIn.value || _loggingOut) return;
    _pushToken = token;
    final registration = _request(
      'POST',
      '/users/me/push-token',
      body: {'token': token},
    );
    _pushRegistration = registration;
    final result = await registration;
    if (signedIn.value && !_loggingOut) {
      pushNotificationsActive = result['enabled'] == true;
    }
  }

  Future<void> logout() async {
    _loggingOut = true;
    try {
      await _pushRegistration;
    } on LostlyApiException {
      // Still attempt to remove the token if registration failed.
    }
    try {
      final token = _pushToken;
      if (token != null && signedIn.value) {
        await _request(
          'DELETE',
          '/users/me/push-token',
          body: {'token': token},
        );
      }
    } on LostlyApiException {
      // Push delivery must not prevent signing out.
    } finally {
      await _clearSession();
      _loggingOut = false;
    }
  }

  Future<void> deleteAccount(String password) async {
    await _request('DELETE', '/users/me', body: {'password': password});
    await _clearSession();
  }

  Future<List<LostlyNotification>> getNotifications() async {
    try {
      await refreshNearbyLocation();
    } on LostlyApiException {
      // The inbox is still useful when refreshing the nearby area fails.
    }
    final json = await _request('GET', '/users/me/notifications');
    return [
      for (final item in json['notifications'] as List<dynamic>)
        LostlyNotification.fromJson(item as Map<String, dynamic>),
    ];
  }

  Future<void> refreshNearbyLocation({bool requestPermission = false}) async {
    final settings = preferences.value;
    if (!settings.notifyNearbyItems || settings.locationMode != 'while_using') {
      return;
    }
    final token = _accessToken;
    final point = await locate(requestPermission: requestPermission);
    if (point == null ||
        token != _accessToken ||
        !preferences.value.notifyNearbyItems ||
        preferences.value.locationMode != 'while_using') {
      return;
    }
    await _request(
      'PATCH',
      '/users/me/nearby-location',
      body: {
        'latitude': double.parse(point.latitude.toStringAsFixed(3)),
        'longitude': double.parse(point.longitude.toStringAsFixed(3)),
      },
    );
  }

  Future<void> markNotificationsRead(List<String> ids) async {
    await _request('PATCH', '/users/me/notifications', body: {'ids': ids});
  }

  Future<LostlyUser?> restoreSession() async {
    final saved = await _authStorage.read();
    if (saved == null) return null;

    try {
      final session = jsonDecode(saved);
      if (session is! Map<String, dynamic> ||
          session['token'] is! String ||
          (session['token'] as String).isEmpty ||
          session['user'] is! Map<String, dynamic>) {
        throw const FormatException('Invalid saved session.');
      }
      final user = LostlyUser.fromJson(session['user'] as Map<String, dynamic>);
      final token = session['token'] as String;
      final expiry = _tokenExpiry(token);
      if (expiry != null && !expiry.isAfter(DateTime.now())) {
        await _clearSession();
        return null;
      }
      _accessToken = token;
      signedIn.value = true;
      _watchExpiry();
      return user;
    } on FormatException {
      await _clearSession();
      return null;
    } on TypeError {
      await _clearSession();
      return null;
    }
  }

  Future<List<String>> getCategories() async {
    final json = await _request('GET', '/categories');
    return (json['categories'] as List<dynamic>).cast<String>();
  }

  Future<List<EventZone>> getEvents() async {
    final json = await _request('GET', '/events');
    return [
      for (final event in json['events'] as List<dynamic>)
        EventZone.fromJson(event as Map<String, dynamic>),
    ];
  }

  Future<List<CommunitySummary>> getMyCommunities() async {
    final json = await _request('GET', '/communities/my');
    return [
      for (final community in json['communities'] as List<dynamic>)
        CommunitySummary.fromJson(community as Map<String, dynamic>),
    ];
  }

  Future<List<CommunitySummary>> discoverCommunities() async {
    final json = await _request('GET', '/communities/discover');
    return [
      for (final community in json['communities'] as List<dynamic>)
        CommunitySummary.fromJson(community as Map<String, dynamic>),
    ];
  }

  Future<CommunityCreationResult> createCommunity({
    required String name,
    required String category,
    required String visibility,
    Map<String, Object?>? event,
  }) async {
    final json = await _request(
      'POST',
      '/communities',
      body: {
        'name': name,
        'category': category,
        'visibility': visibility,
        'event': ?event,
      },
    );
    return CommunityCreationResult.fromJson(json);
  }

  Future<CommunityDetails> getCommunityDetails(String id) async =>
      CommunityDetails.fromJson(await _request('GET', '/communities/$id'));

  Future<CommunityEvent> createCommunityEvent(
    String communityId,
    Map<String, Object?> event,
  ) async {
    final json = await _request(
      'POST',
      '/communities/$communityId/events',
      body: event,
    );
    return CommunityEvent.fromJson(json['event'] as Map<String, dynamic>);
  }

  Future<CommunityEvent> getCommunityEvent(String eventId) async {
    final json = await _request('GET', '/communities/events/$eventId');
    return CommunityEvent.fromJson(json['event'] as Map<String, dynamic>);
  }

  Future<CommunityInvitePreview> previewCommunityInvite(String code) async =>
      CommunityInvitePreview.fromJson(
        await _request('GET', '/communities/invites/preview/$code'),
      );

  Future<String> joinCommunity({
    String? inviteCode,
    String? communityId,
  }) async {
    final json = await _request(
      'POST',
      '/communities/join',
      body: {'invite_code': ?inviteCode, 'community_id': ?communityId},
    );
    return json['communityId'] as String;
  }

  Future<void> leaveCommunity(String communityId) async {
    await _request('DELETE', '/communities/$communityId/membership');
  }

  Future<CommunityInvite> regenerateCommunityInvite(String communityId) async {
    final json = await _request(
      'POST',
      '/communities/$communityId/invites/regenerate',
      body: {},
    );
    return CommunityInvite.fromJson(json['invite'] as Map<String, dynamic>);
  }

  Future<List<ItemReport>> getReports({
    String? query,
    String? city,
    String? status,
    String? category,
    int? daysBack,
    DateTime? from,
    DateTime? until,
    bool oldest = false,
    bool myGroups = false,
    LatLng? location,
    String? group,
    String? communityId,
    double? radiusKm,
  }) async {
    final center = location ?? searchLocation;
    final uri = _uri('/reports', {
      ...?query != null && query.trim().isNotEmpty
          ? {'query': query.trim()}
          : null,
      ...?status == null ? null : {'status': status},
      ...?category == null ? null : {'category': category},
      'city': ?city,
      if (oldest) 'sort': 'oldest',
      if (myGroups) 'my_groups': 'true',
      if (from != null) 'from': from.toUtc().toIso8601String(),
      if (until != null) 'until': until.toUtc().toIso8601String(),
      ...?daysBack == null ? null : {'days_back': '$daysBack'},
      ...?group == null ? null : {'group': group},
      'community_id': ?communityId,
      ...?radiusKm == null
          ? null
          : {
              'radius_km': '$radiusKm',
              'latitude': '${center?.latitude ?? AppConfig.searchLatitude}',
              'longitude': '${center?.longitude ?? AppConfig.searchLongitude}',
            },
    });
    try {
      final json = await _requestUri('GET', uri);
      final reports = (json['reports'] as List<dynamic>)
          .map((report) => ItemReport.fromJson(report as Map<String, dynamic>))
          .toList();
      await _saveCachedReports(uri, reports);
      offlineStatus.value = false;
      cachedReportsSyncedAt.value = null;
      return reports;
    } on LostlyNetworkException {
      offlineStatus.value = true;
      final cached = await _readCachedReports(uri);
      if (cached == null) rethrow;
      cachedReportsSyncedAt.value = cached.$1;
      return cached.$2;
    }
  }

  Future<void> _saveCachedReports(Uri uri, List<ItemReport> reports) async {
    final syncedAt = DateTime.now();
    await _localStateStorage.write(
      _reportsCacheKey(uri),
      jsonEncode({
        'syncedAt': syncedAt.toIso8601String(),
        'reports': reports.map((report) => report.toJson()).toList(),
      }),
    );
  }

  Future<(DateTime, List<ItemReport>)?> _readCachedReports(Uri uri) async {
    final saved = await _localStateStorage.read(_reportsCacheKey(uri));
    if (saved == null) return null;
    final json = jsonDecode(saved);
    if (json is! Map<String, dynamic> || json['reports'] is! List) {
      throw const FormatException('Invalid cached reports.');
    }
    final syncedAt = DateTime.parse(json['syncedAt'] as String);
    final reports = (json['reports'] as List<dynamic>)
        .map((report) => ItemReport.fromJson(report as Map<String, dynamic>))
        .toList();
    return (syncedAt, reports);
  }

  String _reportsCacheKey(Uri uri) =>
      'lostly_reports_${Uri.encodeComponent(uri.query)}';

  String _draftKey(String? scope) =>
      scope == null ? _reportDraftKey : '${_reportDraftKey}_$scope';

  Future<Map<String, dynamic>?> getSavedReportDraft({String? scope}) async {
    final saved = await _localStateStorage.read(_draftKey(scope));
    if (saved == null) return null;
    final json = jsonDecode(saved);
    if (json is! Map<String, dynamic>) {
      throw const FormatException('Invalid saved report draft.');
    }
    return json;
  }

  Future<void> saveReportDraft(Map<String, Object?> draft, {String? scope}) =>
      _localStateStorage.write(_draftKey(scope), jsonEncode(draft));

  Future<void> clearSavedReportDraft({String? scope}) =>
      _localStateStorage.delete(_draftKey(scope));

  Future<MatchSummary> getMatchSummary() async {
    final json = await _request('GET', '/matches/summary');
    return MatchSummary(
      count: json['count'] as int,
      group: json['group'] as String,
    );
  }

  Future<MatchList> getMatches({
    String? lostItemId,
    bool requestsOnly = false,
  }) async {
    final uri = _uri('/matches', {
      'lost_item_id': ?lostItemId,
      if (requestsOnly) 'requests_only': 'true',
    });
    final json = await _requestUri('GET', uri);
    final data = MatchList.fromJson(json);
    // Older servers return lostItems even for requests_only, but omit
    // foundItems. Their per-report endpoint already supports both owners.
    if (json.containsKey('lostItems') && json['foundItems'] is! List) {
      return _includeFoundMatches(
        data,
        lostItemId: lostItemId,
        requestsOnly: requestsOnly,
      );
    }
    return data;
  }

  Future<MatchList> _includeFoundMatches(
    MatchList data, {
    String? lostItemId,
    required bool requestsOnly,
  }) async {
    final reports = (await getMyReports()).where(
      (report) => report.isFound && !report.isClosed,
    );
    final entries = await Future.wait([
      for (final report in reports)
        () async {
          final owned = MatchReport.fromItemReport(report);
          final matches = await getReportMatches(report.id);
          return (
            report,
            [
              for (final match in matches)
                if (requestsOnly
                    ? match.requestStatus == 'PENDING'
                    : match.status.toLowerCase() != 'dismissed')
                  MatchDetails.fromFoundReport(owned, match),
            ],
          );
        }(),
    ]);
    return MatchList(
      lostItems: data.lostItems,
      foundItems: [
        for (final (report, matches) in entries)
          MatchLostItem(
            id: report.id,
            title: report.title,
            matchCount: matches.length,
            isFound: true,
          ),
      ],
      matches: [
        ...data.matches.where(
          (match) => !requestsOnly || match.requestStatus == 'PENDING',
        ),
        for (final (report, matches) in entries)
          if (lostItemId == null || lostItemId == report.id) ...matches,
      ],
    );
  }

  Future<MatchDetails> getMatchDetails(
    String id, {
    MatchDetails? initialMatch,
  }) async {
    if (initialMatch?.isReportMatchSummary == true) {
      final foundItem = initialMatch!.foundItem;
      final matches = await getReportMatches(foundItem.id!);
      final match = matches.where((match) => match.id == id).firstOrNull;
      if (match == null) {
        throw const LostlyApiException('Poklapanje više nije dostupno.');
      }
      return MatchDetails.fromFoundReport(foundItem, match);
    }
    return MatchDetails.fromResponse(await _request('GET', '/matches/$id'));
  }

  Future<void> dismissMatch(String id) async {
    await _request('POST', '/matches/$id/dismiss', body: {});
  }

  Future<List<ItemReport>> getMyReports() async {
    final json = await _request('GET', '/users/me/reports');
    return (json['reports'] as List<dynamic>)
        .map((report) => ItemReport.fromJson(report as Map<String, dynamic>))
        .toList();
  }

  Future<ItemReport?> getMyReport(String id) async =>
      (await getMyReports()).where((report) => report.id == id).firstOrNull;

  Future<ProfileSummary> getProfileSummary() async {
    final json = await _request('GET', '/users/me/summary');
    return ProfileSummary(
      communities: json['communities'] as int,
      incidents: json['incidents'] as int,
      returned: json['returned'] as int,
      communityNames:
          (json['communityNames'] as List?)?.cast<String>() ?? const [],
      incidentTitles:
          (json['incidentTitles'] as List?)?.cast<String>() ?? const [],
      unreadMessages: json['unreadMessages'] as int? ?? 0,
    );
  }

  Future<List<ReportMatch>> getReportMatches(String reportId) async {
    final json = await _request('GET', '/reports/$reportId/matches');
    return (json['matches'] as List<dynamic>)
        .map((match) => ReportMatch.fromJson(match as Map<String, dynamic>))
        .toList();
  }

  Future<void> deleteReport(String reportId) async {
    await _request('DELETE', '/reports/$reportId', body: {});
    reportsChanged.value++;
  }

  Future<void> closeReport({
    required String reportId,
    required String reason,
  }) async {
    await _request(
      'POST',
      '/reports/$reportId/close',
      body: {'reason': reason},
    );
  }

  Future<void> flagPotentialTheft(String reportId) async {
    await _request('POST', '/reports/$reportId/incident', body: {});
  }

  Future<Map<String, dynamic>> createIncident(
    String reportId,
    Map<String, Object?> draft,
  ) => _request('POST', '/reports/$reportId/incidents', body: draft);

  Future<List<Map<String, dynamic>>> getIncidents() async =>
      ((await _request('GET', '/incidents'))['incidents'] as List)
          .cast<Map<String, dynamic>>();

  Future<Map<String, dynamic>> getIncident(String id) =>
      _request('GET', '/incidents/$id');

  Future<void> replyToIncident(String id, String message) async {
    await _request('POST', '/incidents/$id/reply', body: {'message': message});
  }

  Future<void> updateReport({
    required String reportId,
    required String title,
    required String? description,
    required String? location,
    String? privateDetail,
  }) async {
    await _request(
      'PATCH',
      '/reports/$reportId',
      body: {
        'title': title,
        'description': description,
        'location': location,
        'privateDetail': ?privateDetail,
      },
    );
  }

  Future<List<ChatPreview>> getChats() async {
    final json = await _request('GET', '/conversations');
    return (json['conversations'] as List<dynamic>)
        .map((chat) => ChatPreview.fromJson(chat as Map<String, dynamic>))
        .toList();
  }

  Future<int> getUnreadCount() async {
    final json = await _request('GET', '/conversations/unread');
    return json['count'] as int? ?? 0;
  }

  Future<ChatPreview> openChat(String matchId) async {
    final json = await _request(
      'POST',
      '/conversations',
      body: {'matchId': matchId},
    );
    return ChatPreview.fromJson(json['conversation'] as Map<String, dynamic>);
  }

  Future<List<ChatMessage>> getMessages(String chatId) async {
    final json = await _request('GET', '/conversations/$chatId/messages');
    return (json['messages'] as List<dynamic>)
        .map((item) => ChatMessage.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<void> sendMessage(
    String chatId,
    String text, {
    Uint8List? image,
  }) async {
    await _request(
      'POST',
      '/conversations/$chatId/messages',
      body: {'text': text, if (image != null) 'image': base64Encode(image)},
    );
  }

  String messageImageUrl(String messageId) =>
      _uri('/messages/$messageId/image').toString();

  Map<String, String> get authHeaders => {
    if (_accessToken != null) 'authorization': 'Bearer $_accessToken',
  };

  Uri _uri(String path, [Map<String, String> parameters = const {}]) =>
      _baseUri.replace(
        path: '${_baseUri.path}$path',
        queryParameters: parameters.isEmpty ? null : parameters,
      );

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, Object?>? body,
  }) => _requestUri(method, _uri(path), body: body);

  Future<Map<String, dynamic>> adminRequest(
    String method,
    String path, {
    Map<String, Object?>? body,
  }) => _request(method, path, body: body);

  Future<void> flagReport(String id, String reason) async {
    await _request('POST', '/reports/$id/flag', body: {'reason': reason});
  }

  Future<Map<String, dynamic>> _requestUri(
    String method,
    Uri uri, {
    Map<String, Object?>? body,
  }) async {
    final token = _accessToken;
    try {
      final headers = <String, String>{
        if (body != null) 'content-type': 'application/json',
        if (token != null) 'authorization': 'Bearer $token',
      };
      final response = await switch (method) {
        'GET' => _client.get(uri, headers: headers),
        'PATCH' => _client.patch(uri, headers: headers, body: jsonEncode(body)),
        'DELETE' => _client.delete(
          uri,
          headers: headers,
          body: jsonEncode(body),
        ),
        _ => _client.post(uri, headers: headers, body: jsonEncode(body)),
      }.timeout(const Duration(seconds: 60));
      if (response.statusCode == 204) return {};
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const LostlyApiException('Server je vratio neispravan odgovor.');
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        // Signed-in requests are refused with 401 only when the session
        // itself is no longer valid. A newer sign-in is kept.
        if (response.statusCode == 401 &&
            token != null &&
            token == _accessToken) {
          await _expireSession();
        }
        throw LostlyApiException(
          decoded['message'] as String? ?? 'Zahtjev nije uspio.',
        );
      }
      return decoded;
    } on http.ClientException {
      throw const LostlyNetworkException(
        'Nije moguće povezati se sa serverom. Provjerite je li backend pokrenut.',
      );
    } on IOException {
      throw const LostlyNetworkException(
        'Nije moguće povezati se sa serverom. Provjerite internet vezu.',
      );
    } on TimeoutException {
      throw const LostlyNetworkException(
        'Veza je istekla. Provjerite internet vezu i pokušajte ponovo.',
      );
    } on FormatException {
      throw const LostlyApiException('Server je vratio neispravan odgovor.');
    }
  }

  Future<LostlyUser> _acceptAuthentication(Map<String, dynamic> json) async {
    final token = json['token'];
    if (token is! String || token.isEmpty) {
      throw const LostlyApiException('Server nije vratio token za prijavu.');
    }
    final user = LostlyUser.fromJson(json['user'] as Map<String, dynamic>);
    await _saveSession(token, user);
    _accessToken = token;
    signedIn.value = true;
    _watchExpiry();
    return user;
  }

  /// When the token stops being valid, or null if it carries no expiry.
  static DateTime? _tokenExpiry(String token) {
    final parts = token.split('.');
    if (parts.length != 3) return null;
    try {
      final claims = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      final expiry = claims is Map<String, dynamic> ? claims['exp'] : null;
      return expiry is int
          ? DateTime.fromMillisecondsSinceEpoch(expiry * 1000)
          : null;
    } on FormatException {
      return null;
    }
  }

  /// Ends the session when the token expires, even if no request is made.
  void _watchExpiry() {
    _expiryTimer?.cancel();
    final token = _accessToken;
    final expiry = token == null ? null : _tokenExpiry(token);
    if (expiry == null) return;
    final remaining = expiry.difference(DateTime.now());
    if (remaining <= Duration.zero) {
      unawaited(_expireSession());
      return;
    }
    // Browsers fire timers longer than about 24 days at once, so check again
    // daily until the last day.
    _expiryTimer = remaining < const Duration(days: 1)
        ? Timer(remaining, () => unawaited(_expireSession()))
        : Timer(const Duration(days: 1), _watchExpiry);
  }

  Future<void> _expireSession() async {
    if (_accessToken == null) return;
    await _clearSession();
    // Signing out already returns to the welcome screen.
    if (!_loggingOut) sessionExpired.value++;
  }

  Future<void> _saveSession(String token, LostlyUser user) =>
      _authStorage.write(jsonEncode({'token': token, 'user': user.toJson()}));

  Future<void> _clearSession() async {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    _accessToken = null;
    _pushToken = null;
    _pushRegistration = null;
    pushNotificationsActive = false;
    _recentLocation = null;
    _manualLocation = null;
    _locationAllowedThisSession = false;
    signedIn.value = false;
    preferences.value = const LostlySettings();
    await _authStorage.clear();
  }

  Future<List<Map<String, dynamic>>> getPublicationOptions() async {
    final json = await _request('GET', '/reports/publication-options');
    return (json['destinations'] as List).cast<Map<String, dynamic>>();
  }

  Future<ItemReport> publishReport(Map<String, Object?> draft) async {
    final json = await _request('POST', '/reports', body: draft);
    final report = ItemReport.fromJson(json['report'] as Map<String, dynamic>);
    reportsChanged.value++;
    return report;
  }

  Future<Map<String, dynamic>> getReportDetails(String id) =>
      _request('GET', '/reports/$id');
  Future<void> requestPickup(String id, String match, String message) async {
    await _request(
      'POST',
      '/reports/$id/pickup',
      body: {'matchId': match, 'message': message},
    );
  }

  Future<void> answerPickup(String id, String match, {required bool accept}) =>
      _request(
        'POST',
        '/reports/$id/pickup/answer',
        body: {'matchId': match, 'accept': accept},
      );
}
