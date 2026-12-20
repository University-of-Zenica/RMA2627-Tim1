import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../components/app_width.dart';
import '../models/lostly_notification.dart';
import '../models/lostly_settings.dart';
import '../screens/splash_screen.dart';
import '../screens/notifications_screen.dart';
import '../screens/welcome_screen.dart';
import '../services/lostly_api_service.dart';
import '../services/push_notifications.dart';
import '../theme/theme.dart';
import 'language.dart';

class LostlyApp extends StatefulWidget {
  const LostlyApp({super.key, this.apiService});

  final LostlyApiService? apiService;

  @override
  State<LostlyApp> createState() => _LostlyAppState();
}

class _LostlyAppState extends State<LostlyApp> {
  LostlyApiService get _api => widget.apiService ?? LostlyApiService.shared;
  final _navigator = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  PushNotifications? _push;

  @override
  void initState() {
    super.initState();
    _api.signedIn.addListener(_loadSettings);
    _api.sessionExpired.addListener(_returnToWelcome);
    _loadSettings();
    _startPush();
  }

  @override
  void didUpdateWidget(LostlyApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.apiService ?? LostlyApiService.shared;
    if (previous != _api) {
      previous.signedIn.removeListener(_loadSettings);
      previous.sessionExpired.removeListener(_returnToWelcome);
      _api.signedIn.addListener(_loadSettings);
      _api.sessionExpired.addListener(_returnToWelcome);
      _loadSettings();
      _startPush();
    }
  }

  @override
  void dispose() {
    _push?.dispose();
    _api.signedIn.removeListener(_loadSettings);
    _api.sessionExpired.removeListener(_returnToWelcome);
    super.dispose();
  }

  void _startPush() {
    _push?.dispose();
    // Injected API services are used by widget tests.
    if (widget.apiService != null) return;
    final push = PushNotifications(
      _api,
      onMessage: _showPush,
      onOpen: (message) {
        // Allow the splash/login screen to complete its navigation first.
        WidgetsBinding.instance.addPostFrameCallback((_) => _openPush(message));
        WidgetsBinding.instance.ensureVisualUpdate();
      },
    );
    _push = push;
    unawaited(push.initialize());
  }

  void _showPush(RemoteMessage message) {
    final notification = message.notification;
    if (notification == null) return;
    _messenger.currentState?.showSnackBar(
      SnackBar(
        content: Text(
          [notification.title, notification.body].nonNulls.join('\n'),
        ),
        action: SnackBarAction(
          label: _api.preferences.value.language == 'bs' ? 'Otvori' : 'Open',
          onPressed: () => _openPush(message),
        ),
      ),
    );
  }

  /// Opens the inbox, which opens the notification's screen on top of it.
  void _openPush(RemoteMessage message) {
    if (!mounted || !_api.signedIn.value) return;
    _navigator.currentState?.push(
      MaterialPageRoute<void>(
        builder: (_) => NotificationsScreen(
          apiService: _api,
          open: LostlyNotification.fromJson(message.data),
        ),
      ),
    );
  }

  /// Sends the user back to the welcome screen once the session has expired.
  void _returnToWelcome() {
    _navigator.currentState?.pushAndRemoveUntil<void>(
      MaterialPageRoute<void>(builder: (_) => const WelcomeScreen()),
      (_) => false,
    );
    _messenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: LocalizedText(
            'Sesija je istekla. Prijavite se ponovo.',
            'Your session has expired. Please sign in again.',
          ),
        ),
      );
  }

  Future<void> _loadSettings() async {
    if (!_api.signedIn.value) return;
    try {
      await _api.getSettings();
    } on LostlyApiException {
      // Settings can be retried from the Settings screen.
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<LostlySettings>(
    valueListenable: _api.preferences,
    builder: (context, settings, _) => MaterialApp(
      title: 'Lostly',
      navigatorKey: _navigator,
      scaffoldMessengerKey: _messenger,
      debugShowCheckedModeBanner: false,
      theme: LostlyTheme.light,
      darkTheme: LostlyTheme.dark,
      themeMode: switch (settings.themeMode) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      locale: Locale(settings.language),
      supportedLocales: const [Locale('bs'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => LostlyLanguageScope(
        language: settings.language,
        child: AppWidth(child: child!),
      ),
      home: SplashScreen(apiService: _api),
    ),
  );
}
