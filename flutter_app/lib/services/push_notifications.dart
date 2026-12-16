import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'api_service.dart';
import 'local_store.dart';

/// Background/terminated FCM entry point. The notification payload is
/// displayed by Android/FCM itself; this handler only makes sure Firebase
/// is initialized in the background isolate and never throws.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {
    // Push must never crash the app, including in a background isolate.
  }
}

/// FCM push notifications + foreground local-notification display.
///
/// Everything here is best-effort and crash-safe: if Firebase, Google Play
/// Services, notification permission, or the backend token endpoint is
/// unavailable, the app continues normally with in-app notifications only.
class PushNotifications {
  PushNotifications._();

  static final PushNotifications instance = PushNotifications._();

  /// Root navigator, wired into MaterialApp in main.dart. MainShell also
  /// registers [navigationHandler] so feed pushes can switch tabs instead
  /// of pushing a second Feed screen on top of the shell.
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static const String channelId = 'cart3r_default';
  static const String _tokenStoreKey = 'cart3r_fcm_token';

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  bool _initializing = false;
  ApiService? _api;
  String? _pendingType;
  Map<String, dynamic> _pendingData = const {};

  /// Set by MainShell while it is mounted. Returns true when it handled
  /// the payload type (feed tab switch, support route, inbox route).
  /// [data] is the full FCM data map (e.g. conversationId for
  /// type=direct_message, callId/video for type=call).
  bool Function(String type, Map<String, dynamic> data)? navigationHandler;

  Future<void> initialize() async {
    if (_initialized || _initializing) return;
    _initializing = true;
    try {
      await Firebase.initializeApp().timeout(const Duration(seconds: 8));
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      await _localNotifications.initialize(
        const InitializationSettings(android: androidInit),
        onDidReceiveNotificationResponse: (response) {
          _handlePayload(response.payload);
        },
      );
      final androidPlugin =
          _localNotifications.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          channelId,
          'Data entry Homework',
          description: 'Task, support, feed and announcement notifications',
          importance: Importance.max,
        ),
      );

      // Tap on a local notification that cold-started the app.
      try {
        final launch =
            await _localNotifications.getNotificationAppLaunchDetails();
        if (launch?.didNotificationLaunchApp == true) {
          _handlePayload(launch?.notificationResponse?.payload);
        }
      } catch (_) {
        // Best effort; FCM initial-message handling below still runs.
      }
      FirebaseMessaging.onMessage.listen(_showForegroundMessage);
      FirebaseMessaging.onMessageOpenedApp.listen((message) {
        _handleType(message.data['type']?.toString(), Map.of(message.data));
      });
      FirebaseMessaging.instance.onTokenRefresh.listen((token) {
        final api = _api;
        if (api != null && api.accessToken != null) {
          unawaited(_registerToken(api, token));
        }
      });

      final initialMessage =
          await FirebaseMessaging.instance.getInitialMessage();
      if (initialMessage != null) {
        _handleType(initialMessage.data['type']?.toString(),
            Map.of(initialMessage.data));
      }
      _initialized = true;
    } catch (_) {
      // No Firebase/Play Services/permission: in-app notifications still
      // work, and login/startup must never depend on push.
      _initialized = false;
    } finally {
      _initializing = false;
    }
  }

  /// Ask permission, fetch the current FCM token, and register it with the
  /// backend for the logged-in user. Called after login/session restore.
  Future<void> registerCurrentToken(ApiService api) async {
    _api = api;
    try {
      if (!_initialized) await initialize();
      if (!_initialized) return;
      await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await _registerToken(api, token);
      }
    } catch (_) {
      // Best effort only.
    }
  }

  Future<void> _registerToken(ApiService api, String token) async {
    try {
      await LocalStore.set(_tokenStoreKey, token);
      if (api.accessToken == null) return;
      await api.registerDeviceToken(token);
    } catch (_) {
      // The next login/token refresh retries registration.
    }
  }

  /// Best-effort logout cleanup, called before the session is cleared so
  /// the DELETE still carries the user's JWT.
  Future<void> unregisterCurrentToken(ApiService api) async {
    try {
      var token = await LocalStore.get(_tokenStoreKey);
      if ((token == null || token.isEmpty) && _initialized) {
        token = await FirebaseMessaging.instance
            .getToken()
            .timeout(const Duration(seconds: 3));
      }
      if (token != null && token.isNotEmpty) {
        await api.deleteDeviceToken(token).timeout(const Duration(seconds: 5));
      }
    } catch (_) {
      // Logout must proceed even if push cleanup cannot reach the server.
    } finally {
      _api = null;
      await LocalStore.remove(_tokenStoreKey);
    }
  }

  Future<void> _showForegroundMessage(RemoteMessage message) async {
    try {
      final notification = message.notification;
      // Data-only pushes carry their text in the data map.
      final title = notification?.title ??
          message.data['title']?.toString() ??
          'Data entry Homework';
      final body = notification?.body ?? message.data['body']?.toString() ?? '';
      // A ringing call must surface NOW, not only as a banner: route
      // it (the shell poll opens the incoming-call screen) as well as
      // showing the local notification.
      final type = message.data['type']?.toString();
      if (type == 'call' || type == 'incoming_call') {
        _handleType(type, Map.of(message.data));
      }
      if (title.isEmpty && body.isEmpty) return;
      final id = DateTime.now().millisecondsSinceEpoch.remainder(1000000000);
      await _localNotifications.show(
        id,
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            'Data entry Homework',
            channelDescription:
                'Task, support, feed and announcement notifications',
            importance: Importance.max,
            priority: Priority.high,
            icon: '@mipmap/ic_launcher',
          ),
        ),
        payload: jsonEncode(message.data),
      );
    } catch (_) {
      // Foreground display is decoration; never surface push errors.
    }
  }

  void _handlePayload(String? payload) {
    if (payload == null || payload.isEmpty) {
      _handleType(null, const {});
      return;
    }
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map) {
        _handleType(
            decoded['type']?.toString(), decoded.cast<String, dynamic>());
        return;
      }
    } catch (_) {
      // Older/plain payloads are treated as the type itself.
    }
    _handleType(payload, const {});
  }

  void _handleType(String? type, Map<String, dynamic> data) {
    final normalized = (type == null || type.isEmpty) ? 'broadcast' : type;
    final handler = navigationHandler;
    if (handler != null && handler(normalized, data)) return;
    // App may still be restoring the session / passing the Telegram gate.
    // MainShell consumes this once it is mounted.
    _pendingType = normalized;
    _pendingData = data;
  }

  /// Called by MainShell after it mounts. Returns the pending push
  /// type + data map, if the app was opened from a notification before
  /// the shell existed.
  ({String type, Map<String, dynamic> data})? consumePending() {
    final type = _pendingType;
    if (type == null) return null;
    final data = _pendingData;
    _pendingType = null;
    _pendingData = const {};
    return (type: type, data: data);
  }
}
