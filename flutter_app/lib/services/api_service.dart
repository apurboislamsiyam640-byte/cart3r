import 'dart:convert';
import 'dart:io' show Platform;

import 'package:cronet_http/cronet_http.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import '../l10n/app_strings.dart';
import '../models/app_notification.dart';
import '../models/banner_item.dart';
import '../models/feed_post.dart';
import '../models/json_num.dart';
import '../models/link_card.dart';
import '../models/support_message.dart';
import '../models/telegram_status.dart';
import '../models/task_model.dart';
import '../models/user_model.dart';
import '../models/wallet_model.dart';
import '../models/withdrawal_model.dart';
import '../theme/app_theme.dart';
import 'app_icon_controller.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  const ApiException(this.message, [this.statusCode]);
  @override
  String toString() => message;
}

/// Thin REST client for the CART3R custom backend (Node.js + PostgreSQL).
///
/// Endpoint map (server is the source of truth for all money):
///   POST   /auth/register            POST   /auth/login
///   GET    /auth/me                  PUT    /auth/me (name + avatarData)
///   POST   /auth/logout
///   POST   /auth/change-password
///   POST   /auth/forgot-password     POST   /auth/reset-password (e-mail code)
///   GET    /settings                 (public app settings: min withdraw etc.)
///   GET    /tasks                    GET    /tasks/:id
///   POST   /tasks/:id/start          POST   /tasks/:id/submit
///   GET    /wallet                   GET    /wallet/transactions
///   POST   /withdrawals              GET    /withdrawals/mine
///   GET    /notifications            POST   /notifications/:id/read
///   POST   /rewards/daily-bonus     GET    /referrals/me
///   POST   /admin/verify             (admin gate: role + admin password, server-side)
///   GET    /admin/stats              GET    /admin/users
///   POST   /admin/users/:id/ban      POST   /admin/users/:id/restore
///   GET    /admin/withdrawals        POST   /admin/withdrawals/:id/approve|reject
///   GET    /admin/submissions        POST   /admin/submissions/:id/approve|reject
///   GET    /admin/referrals/pending  POST   /admin/referrals/:id/approve|reject
///   GET    /admin/referrals/summary  (referral leaderboard)
///   POST   /admin/tasks              POST   /admin/notifications (announcement)
///   PUT    /admin/settings/telegram  (bot token + chat id -> stored on SERVER only)
///   GET    /support/my               POST   /support/my (in-app support chat)
///   GET    /admin/support            GET|POST /admin/support/:userId
///   GET    /telegram/status          POST   /telegram/verify (join gate)
///   POST   /admin/telegram/setup-webhook (points the bot webhook at us)
///   GET    /banners                  (active, unexpired carousel banners)
///   GET|POST /admin/banners          DELETE /admin/banners/:id
///   PUT    /admin/banners/:id/active (show/hide without deleting)
///   GET|POST /feed                   POST /feed/:id/like (toggle)
///   GET|POST /feed/:id/comments      DELETE /feed/:id, /feed/comments/:id
///   GET    /admin/feed               DELETE /admin/feed/:id (+comments)
///   PUT    /admin/users/:id/posting  (feed posting ban/unban)
///   GET    /admin/support/users      (support messenger: ALL users)
///   POST|DELETE /devices/token       (FCM push token register/remove)
///   GET    /link-cards               (active dashboard link cards)
///   GET|POST /admin/link-cards       PUT|DELETE /admin/link-cards/:id
///   Live (LiveKit): /live/status, /live/support/*, /live/demo,
///   /live/group, /live/call/*, /admin/live/* — see lib/live/live_api.dart
///   GET /users/:id/profile, PATCH /users/me/profile (public profiles:
///   cover/bio/about) — see lib/profile/profile_api.dart
class ApiService {
  ApiService({http.Client? client}) : _injectedClient = client;

  /// Test/override client. When set it is tried first, with the plain
  /// dart:io client as its transport fallback.
  final http.Client? _injectedClient;

  /// The ONE Cronet engine shared app-wide for the whole app lifetime.
  /// Built lazily on first use and never closed — building an engine per
  /// request or per instance would be far too heavy.
  static CronetEngine? _sharedEngine;
  static http.Client? _cronetClient;
  static http.Client? _plainClient;

  /// Which transport currently works on this phone/carrier. Cronet is the
  /// default; when a request fails at transport level on Cronet but the
  /// SAME request succeeds over plain dart:io, this flips so later
  /// requests go straight to dart:io (and flips back the same way if
  /// dart:io later fails while Cronet succeeds). Static so every
  /// [ApiService] instance (provider, warm-up, feature modules) shares
  /// the lesson instead of re-learning it per instance.
  static bool _preferPlain = false;

  /// Cronet transport, or null when unavailable (non-Android, or Cronet
  /// setup failure e.g. a device without Google Play Services).
  ///
  /// On Android this uses Cronet — the network engine inside Chrome —
  /// instead of the dart:io socket stack. Verified on the owner's phone
  /// (Robi mobile data): dart:io requests reached the server and the server
  /// answered 200 in ~450 ms, yet ~1 KB success responses consistently
  /// failed to complete through the Dart stack, while Chrome loaded even
  /// 5 KB responses from the same server on the same connection without
  /// trouble. Cronet brings Happy Eyeballs, mature loss recovery and
  /// HTTP/3 support, which is exactly what that carrier path needs.
  ///
  /// But neither transport is trusted alone anymore: in v1.3.0 the Cronet
  /// path stopped reaching the server at all on the owner's phone
  /// (possibly a native-library interaction after flutter_webrtc was
  /// added), while the server and the same login worked from elsewhere.
  /// So every request tries the preferred transport first and, on a
  /// transport-level failure only, retries once on the other one — see
  /// [_sendWithFallback]. The app must survive either transport failing.
  static http.Client? _cronet() {
    if (!Platform.isAndroid) return null;
    if (_cronetClient != null) return _cronetClient;
    try {
      final engine = _sharedEngine ??= CronetEngine.build(
        cacheMode: CacheMode.memory,
        cacheMaxSize: 2 * 1024 * 1024,
      );
      // closeEngine stays false: the engine is shared app-wide and must
      // outlive any single client.
      return _cronetClient = CronetClient.fromCronetEngine(engine);
    } catch (_) {
      return null;
    }
  }

  /// Plain dart:io transport, shared app-wide.
  static http.Client _plain() => _plainClient ??= http.Client();

  /// Transports to try for one request, preferred first. A single entry
  /// when only one transport exists (non-Android / no Cronet).
  List<http.Client> _transports() {
    final injected = _injectedClient;
    if (injected != null) return [injected, _plain()];
    final cronet = _cronet();
    if (cronet == null) return [_plain()];
    return _preferPlain ? [_plain(), cronet] : [cronet, _plain()];
  }

  Future<http.Response> _sendOnce(
    http.Client client,
    String method,
    Uri uri,
    String? encoded,
    Duration timeout,
  ) {
    return switch (method) {
      'POST' => client
          .post(uri, headers: _headers, body: encoded)
          .timeout(timeout),
      'PUT' =>
        client.put(uri, headers: _headers, body: encoded).timeout(timeout),
      'PATCH' => client
          .patch(uri, headers: _headers, body: encoded)
          .timeout(timeout),
      'DELETE' => client
          .delete(uri, headers: _headers, body: encoded)
          .timeout(timeout),
      _ => client.get(uri, headers: _headers).timeout(timeout),
    };
  }

  /// Sends one request with dual-transport resilience: try the preferred
  /// transport; if it throws (connection failure, timeout,
  /// ClientException — no HTTP response was received), retry the SAME
  /// request once on the alternate transport. Any HTTP response, whatever
  /// its status code, is returned as-is and NEVER retried. When the
  /// alternate succeeds it becomes the sticky preference for later
  /// requests. Throws only when every transport failed, which callers
  /// surface as a transport-level [ApiException] (null statusCode).
  Future<http.Response> _sendWithFallback(
    String method,
    Uri uri, {
    String? encoded,
    required Duration timeout,
  }) async {
    final transports = _transports();
    Object? lastError;
    for (var i = 0; i < transports.length; i++) {
      try {
        final res =
            await _sendOnce(transports[i], method, uri, encoded, timeout);
        if (i > 0 && _injectedClient == null && transports.length > 1) {
          // The alternate transport just proved itself on this phone:
          // prefer it from now on (until it fails and the other succeeds).
          _preferPlain = !_preferPlain;
        }
        return res;
      } catch (e) {
        lastError = e;
      }
    }
    throw lastError ?? StateError('No HTTP transport available');
  }

  /// JWT access token, injected by AuthProvider after login / restore.
  String? accessToken;

  Uri _uri(String path) => Uri.parse('${AppConfig.apiBaseUrl}$path');

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (accessToken != null) 'Authorization': 'Bearer $accessToken',
      };

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Duration? timeout,
  }) async {
    final effectiveTimeout = timeout ?? AppConfig.requestTimeout;
    final http.Response res;
    try {
      // Dual-transport: a transport-level failure (no HTTP response)
      // retries once on the alternate stack; see _sendWithFallback.
      res = await _sendWithFallback(
        method,
        _uri(path),
        encoded: body == null ? null : jsonEncode(body),
        timeout: effectiveTimeout,
      );
    } catch (_) {
      throw const ApiException(
          'সার্ভারের সঙ্গে যোগাযোগ করা যাচ্ছে না। ইন্টারনেট চেক করে আবার চেষ্টা করুন।');
    }

    dynamic decoded;
    if (res.body.isNotEmpty) {
      try {
        decoded = jsonDecode(res.body);
      } catch (_) {
        decoded = null;
      }
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      // Prefer a server-provided friendly message: some endpoints answer
      // with { message: ... } directly (e.g. the 429 task-limit body),
      // while the backend's error handler uses { error: ... }. Either is
      // shown to the user as-is; only the bare 'Internal server error'
      // placeholder is swapped for the friendly generic text.
      String? serverMessage;
      if (decoded is Map) {
        serverMessage =
            decoded['message']?.toString() ?? decoded['error']?.toString();
        if (serverMessage == 'Internal server error') serverMessage = null;
      }
      throw ApiException(
        serverMessage ??
            'কিছু একটা সমস্যা হয়েছে (${res.statusCode})। আবার চেষ্টা করুন।',
        res.statusCode,
      );
    }
    // Accept both raw payloads and { data: ... } envelopes.
    if (decoded is Map && decoded.containsKey('data')) return decoded['data'];
    return decoded;
  }

  Future<Map<String, dynamic>> _postMap(String path,
          [Map<String, dynamic>? body, Duration? timeout]) async =>
      (await _request('POST', path, body: body, timeout: timeout))
          as Map<String, dynamic>;

  /// Best-effort wake-up ping for the free-tier backend: a cold serverless
  /// function + database can take many seconds to answer the first real
  /// request, which used to surface as a false "server unreachable" error
  /// on login / registration. Fire-and-forget — every error is swallowed
  /// and the result is never used.
  Future<void> warmUp() async {
    try {
      var base = AppConfig.apiBaseUrl;
      if (base.endsWith('/')) base = base.substring(0, base.length - 1);
      if (base.endsWith('/api')) base = base.substring(0, base.length - 4);
      // Same dual-transport path as real requests, so a broken preferred
      // transport is detected (and the sticky preference flipped) by this
      // ping instead of by the user's first login attempt.
      await _sendWithFallback(
        'GET',
        Uri.parse('$base/health'),
        timeout: const Duration(seconds: 10),
      );
    } catch (_) {
      // Waking the server is best-effort only.
    }
  }

  /// Generic JSON-map GET for feature modules that keep their own typed
  /// wrappers (lib/live/live_api.dart). Tolerates empty/non-map answers
  /// by returning an empty map instead of throwing a cast error.
  Future<Map<String, dynamic>> getMap(String path) async {
    final data = await _request('GET', path);
    if (data is Map) return data.cast<String, dynamic>();
    return <String, dynamic>{};
  }

  /// Generic JSON-map POST; see [getMap].
  Future<Map<String, dynamic>> postMap(String path,
      [Map<String, dynamic>? body]) async {
    final data = await _request('POST', path, body: body);
    if (data is Map) return data.cast<String, dynamic>();
    return <String, dynamic>{};
  }

  /// Generic JSON-map PATCH; see [getMap]. Used by
  /// lib/profile/profile_api.dart. An explicit null value in [body]
  /// is sent as JSON null (clearing a field server-side).
  Future<Map<String, dynamic>> patchMap(String path,
      [Map<String, dynamic>? body]) async {
    final data = await _request('PATCH', path, body: body);
    if (data is Map) return data.cast<String, dynamic>();
    return <String, dynamic>{};
  }

  /// Generic JSON-map DELETE; see [getMap]. Used by lib/dm/dm_api.dart.
  Future<Map<String, dynamic>> deleteMap(String path) async {
    final data = await _request('DELETE', path);
    if (data is Map) return data.cast<String, dynamic>();
    return <String, dynamic>{};
  }

  Future<List<dynamic>> _getList(String path) async {
    final data = await _request('GET', path);
    if (data is List) return data;
    if (data is Map && data['items'] is List) return data['items'] as List;
    return const [];
  }

  // ---------------------------------------------------------------- auth
  Future<({String token, AppUser user})> register({
    required String name,
    required String whatsapp,
    required String email,
    required String password,
    String? referralCode,
  }) async {
    final data = await _postMap(
        '/auth/register',
        {
          'name': name,
          'whatsapp': whatsapp,
          'email': email,
          'password': password,
          if (referralCode != null && referralCode.isNotEmpty)
            'referralCode': referralCode,
        },
        AppConfig.authTimeout);
    return (
      token: data['token']?.toString() ?? '',
      user: AppUser.fromJson((data['user'] as Map).cast<String, dynamic>()),
    );
  }

  /// Login with Gmail OR WhatsApp number + password.
  Future<({String token, AppUser user})> login({
    required String identifier,
    required String password,
  }) async {
    final data = await _postMap(
        '/auth/login',
        {
          'identifier': identifier,
          'password': password,
        },
        AppConfig.authTimeout);
    return (
      token: data['token']?.toString() ?? '',
      user: AppUser.fromJson((data['user'] as Map).cast<String, dynamic>()),
    );
  }

  Future<AppUser> me() async {
    final data = await _request('GET', '/auth/me') as Map<String, dynamic>;
    return AppUser.fromJson(data);
  }

  /// Updates the editable profile fields: full name and/or profile photo.
  /// [avatarData] is a base64 JPEG string (the app downscales to 512x512
  /// before sending; the server caps the decoded size at 300 KB and stores
  /// it in the database — the User ID is server-assigned and NOT editable,
  /// so it is never sent here). Returns the fresh user object.
  Future<AppUser> updateProfile({String? name, String? avatarData}) async {
    final data = await _request('PUT', '/auth/me', body: {
      if (name != null) 'name': name,
      if (avatarData != null) 'avatarData': avatarData,
    }) as Map<String, dynamic>;
    // The server returns the flat user object (same shape as GET /auth/me);
    // tolerate a { user: ... } envelope just in case.
    final inner = data['user'];
    return AppUser.fromJson(
        inner is Map ? inner.cast<String, dynamic>() : data);
  }

  /// Registers this phone's FCM token for push notifications. The server
  /// reassigns the token if a different account logs in on this phone.
  Future<void> registerDeviceToken(String token) => _request(
        'POST',
        '/devices/token',
        body: {'token': token, 'platform': 'android'},
      );

  /// Removes this phone's FCM token on logout (best-effort caller-side).
  Future<void> deleteDeviceToken(String token) => _request(
        'DELETE',
        '/devices/token',
        body: {'token': token},
      );

  Future<void> logout() async {
    try {
      await _request('POST', '/auth/logout');
    } catch (_) {
      // Local logout proceeds even if the server call fails.
    }
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) =>
      _request('POST', '/auth/change-password', body: {
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      });

  /// Password reset, step 1: ask the server to e-mail a 6-digit reset code
  /// to the account's Gmail. The server always answers OK (it never reveals
  /// whether the account exists), so this completes even for unknown Gmails.
  Future<void> forgotPassword(String gmail) async {
    await _postMap('/auth/forgot-password', {'gmail': gmail});
  }

  /// Password reset, step 2: set a new password with the e-mailed code.
  Future<void> resetPassword({
    required String gmail,
    required String code,
    required String newPassword,
  }) async {
    await _postMap('/auth/reset-password', {
      'gmail': gmail,
      'code': code,
      'newPassword': newPassword,
    });
  }

  // ------------------------------------------------------------ settings
  Future<AppSettings> settings() async {
    final data = await _request('GET', '/settings') as Map<String, dynamic>;
    final settings = AppSettings.fromJson(data);
    // The active design rides along with the settings: applying it here
    // means every settings fetch (startup, Home load, refresh) re-skins
    // the app when the owner picks a different design in the Admin Panel.
    ThemeController.instance.applyFromServer(settings.appTheme);
    // Same idea for the launcher icon: the owner's Admin Panel choice
    // rides along with the settings and applies on every phone. Only
    // apply it when the server actually sent the key — older server code
    // (before the v1.1.7 deploy) has no app_icon, and a missing key must
    // never reset a locally picked icon back to the default.
    final rawSettings =
        (data['settings'] is Map) ? (data['settings'] as Map) : data;
    if (rawSettings.containsKey('appIcon') ||
        rawSettings.containsKey('app_icon')) {
      await AppIconController.instance.applyFromServer(settings.appIcon);
    }
    // Default app language from the Admin Panel: applies to everyone who
    // never picked a language in their own Settings (their explicit
    // choice always wins). Only when the server sent the key, so an
    // older server can never flip anyone's language.
    if (rawSettings.containsKey('appLanguage') ||
        rawSettings.containsKey('app_language')) {
      await LanguageController.instance?.applyFromServer(settings.appLanguage);
    }
    return settings;
  }

  // --------------------------------------------------------------- tasks
  Future<List<AppTask>> tasks() async => (await _getList('/tasks'))
      .map((e) => AppTask.fromJson((e as Map).cast<String, dynamic>()))
      .toList();

  Future<void> startTask(String taskId) =>
      _request('POST', '/tasks/$taskId/start');

  Future<void> submitTask(String taskId, {String? note}) =>
      _request('POST', '/tasks/$taskId/submit', body: {
        if (note != null && note.isNotEmpty) 'note': note,
      });

  // -------------------------------------------------------------- wallet
  Future<Wallet> wallet() async {
    final data = await _request('GET', '/wallet') as Map<String, dynamic>;
    return Wallet.fromJson(data);
  }

  Future<List<WalletTransaction>> transactions() async =>
      (await _getList('/wallet/transactions'))
          .map((e) =>
              WalletTransaction.fromJson((e as Map).cast<String, dynamic>()))
          .toList();

  // --------------------------------------------------------- withdrawals
  Future<Withdrawal> createWithdrawal({
    required WithdrawMethod method,
    required String accountNumber,
    required double amount,
  }) async {
    final data = await _postMap('/withdrawals', {
      'method': method.apiValue,
      'accountNumber': accountNumber,
      'amount': amount,
    });
    return Withdrawal.fromJson(data);
  }

  /// Payment Profiles (bKash + Nagad Phone/Match Pin), owner-only.
  Future<Map<String, dynamic>> paymentProfile() async =>
      (await _request('GET', '/withdrawals/payment-profile'))
          as Map<String, dynamic>;

  Future<Map<String, dynamic>> savePaymentProfile({
    required String method,
    required String phone,
    required String profileName,
    required String matchPin,
  }) async =>
      (await _request('PUT', '/withdrawals/payment-profile', body: {
        'method': method,
        'phone': phone,
        'profileName': profileName,
        'matchPin': matchPin,
      })) as Map<String, dynamic>;

  Future<List<Withdrawal>> myWithdrawals() async =>
      (await _getList('/withdrawals/mine'))
          .map((e) => Withdrawal.fromJson((e as Map).cast<String, dynamic>()))
          .toList();

  // ------------------------------------------------------- notifications
  Future<List<AppNotification>> notifications() async => (await _getList(
          '/notifications'))
      .map((e) => AppNotification.fromJson((e as Map).cast<String, dynamic>()))
      .toList();

  Future<void> markNotificationRead(String id) =>
      _request('POST', '/notifications/$id/read');

  // ------------------------------------------------------------ support
  /// My support conversation with the admin, oldest first (chat order).
  /// Fetching it also marks the admin's replies as read on the server.
  Future<List<SupportMessage>> supportThread() async => (await _getList(
          '/support/my'))
      .map((e) => SupportMessage.fromJson((e as Map).cast<String, dynamic>()))
      .toList();

  /// Sends one support message — text, a photo ([imageData] base64 JPEG),
  /// or both; returns the stored message (or null when the server did
  /// not echo it back).
  Future<SupportMessage?> sendSupportMessage(String message,
      {String? imageData}) async {
    final data = await _postMap('/support/my', {
      'message': message,
      if (imageData != null) 'imageData': imageData,
    });
    final inner = data['message'];
    return inner is Map
        ? SupportMessage.fromJson(inner.cast<String, dynamic>())
        : null;
  }

  /// Deletes my own support message (soft delete; placeholder remains).
  Future<void> deleteSupportMessage(String messageId) =>
      _request('DELETE', '/support/my/$messageId');

  /// Admin inbox: one conversation per user who has contacted support.
  Future<List<SupportConversation>> adminSupportConversations() async =>
      (await _getList('/admin/support'))
          .map((e) =>
              SupportConversation.fromJson((e as Map).cast<String, dynamic>()))
          .toList();

  /// Admin support messenger: EVERY registered user (new registrations
  /// appear automatically), newest activity first, with last-message
  /// preview and unread count. Tapping a row opens the same thread as
  /// [adminSupportThread].
  Future<List<SupportUser>> adminSupportUsers() async =>
      (await _getList('/admin/support/users'))
          .map((e) => SupportUser.fromJson((e as Map).cast<String, dynamic>()))
          .toList();

  /// Admin: full thread with one user (opening it marks their messages
  /// as read by admin on the server).
  Future<List<SupportMessage>> adminSupportThread(String userId) async =>
      (await _getList('/admin/support/$userId'))
          .map((e) =>
              SupportMessage.fromJson((e as Map).cast<String, dynamic>()))
          .toList();

  /// Admin: reply in a user's support thread — text, a photo
  /// ([imageData] base64 JPEG), or both. The server also creates an
  /// in-app notification for the user.
  Future<void> adminSupportReply(String userId, String message,
          {String? imageData}) =>
      _request('POST', '/admin/support/$userId', body: {
        'message': message,
        if (imageData != null) 'imageData': imageData,
      });

  /// Admin: delete any support message (either side), soft delete.
  Future<void> adminDeleteSupportMessage(String messageId) =>
      _request('DELETE', '/admin/support/messages/$messageId');

  // ----------------------------------------------------------- telegram
  /// Telegram join gate state for the logged-in user. Fetching this also
  /// makes the server issue the personal bot deep-link code (once).
  Future<TelegramStatus> telegramStatus() async {
    final data =
        await _request('GET', '/telegram/status') as Map<String, dynamic>;
    return TelegramStatus.fromJson(data);
  }

  /// Asks the server to verify channel membership via the Telegram Bot
  /// API. Always answers 200: [joined] false carries a machine-readable
  /// [reason] (not_linked | not_member | bot_not_configured |
  /// bot_not_admin | error) that the gate screen maps to a friendly line.
  Future<({bool joined, String? reason})> telegramVerify() async {
    final data = await _postMap('/telegram/verify');
    return (
      joined: data['joined'] == true,
      reason: data['reason']?.toString(),
    );
  }

  // ------------------------------------------------------------ banners
  /// Banners for the Home carousel: only the ones visible right now
  /// (active and not expired — the server filters, the app just shows).
  Future<List<BannerItem>> banners() async => (await _getList('/banners'))
      .map((e) => BannerItem.fromJson((e as Map).cast<String, dynamic>()))
      .toList();

  /// Admin: every banner, including expired and hidden ones.
  Future<List<BannerItem>> adminBanners() async =>
      (await _getList('/admin/banners'))
          .map((e) => BannerItem.fromJson((e as Map).cast<String, dynamic>()))
          .toList();

  /// Admin: create a banner. [imageData] is a base64 JPEG (the app
  /// downscales to max width 1080 and stays under the server's 800 KB
  /// decoded cap). [durationHours] null/0 = stays until deleted.
  Future<BannerItem> adminCreateBanner({
    required String imageData,
    String text = '',
    String linkUrl = '',
    String buttonText = '',
    double? durationHours,
  }) async {
    final data = await _postMap('/admin/banners', {
      'imageData': imageData,
      'text': text,
      'linkUrl': linkUrl,
      'buttonText': buttonText,
      if (durationHours != null && durationHours > 0)
        'durationHours': durationHours,
    });
    final inner = data['banner'];
    return BannerItem.fromJson(
        inner is Map ? inner.cast<String, dynamic>() : data);
  }

  Future<void> adminDeleteBanner(String id) =>
      _request('DELETE', '/admin/banners/$id');

  /// Admin: show/hide a banner without deleting it.
  Future<void> adminSetBannerActive(String id, {required bool isActive}) =>
      _request('PUT', '/admin/banners/$id/active',
          body: {'isActive': isActive});

  // ------------------------------------------------------------ rewards
  /// Claims today's daily bonus. The server decides eligibility and amount.
  Future<Map<String, dynamic>> claimDailyBonus() =>
      _postMap('/rewards/daily-bonus');

  Future<ReferralInfo> referralInfo() async {
    final data = await _request('GET', '/referrals/me') as Map<String, dynamic>;
    return ReferralInfo.fromJson(data);
  }

  // --------------------------------------------------------------- admin
  /// Admin gate: the server checks role == admin AND the admin password.
  /// Nothing admin-related is decided or stored on the device.
  Future<bool> verifyAdmin({required String password}) async {
    final data = await _postMap('/admin/verify', {'password': password});
    return data['verified'] == true;
  }

  Future<Map<String, dynamic>> adminStats() async =>
      (await _request('GET', '/admin/stats')) as Map<String, dynamic>;

  /// Admin user list: online users first (server sorts), up to 100,
  /// with the true total count for the header.
  Future<({List<AppUser> users, int total})> adminUsers() async {
    final data = await _request('GET', '/admin/users?limit=100');
    final map = (data as Map).cast<String, dynamic>();
    final items = (map['items'] as List? ?? const [])
        .map((e) => AppUser.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
    final total = (map['total'] as num?)?.round() ?? items.length;
    return (users: items, total: total);
  }

  /// Permanently delete a user account and all its data (admin only).
  Future<void> adminDeleteUser(String userId) =>
      _request('DELETE', '/admin/users/$userId');

  Future<void> adminSetUserSuspended(String userId, {required bool suspend}) =>
      _request('POST', '/admin/users/$userId/${suspend ? 'ban' : 'restore'}');

  Future<List<Withdrawal>> adminWithdrawals(
          {String status = 'pending'}) async =>
      (await _getList('/admin/withdrawals?status=$status'))
          .map((e) => Withdrawal.fromJson((e as Map).cast<String, dynamic>()))
          .toList();

  Future<void> adminDecideWithdrawal(String id, {required bool approve}) =>
      _request(
          'POST', '/admin/withdrawals/$id/${approve ? 'approve' : 'reject'}');

  /// Task submissions awaiting / past admin review, oldest first (serial
  /// order). Rows are raw maps: they mix task fields with the submitter's
  /// name, permanent User ID (userNo) and WhatsApp from the server JOIN.
  Future<List<Map<String, dynamic>>> adminSubmissions({
    String status = 'submitted',
  }) async =>
      (await _getList('/admin/submissions?status=$status'))
          .map((e) => (e as Map).cast<String, dynamic>())
          .toList();

  /// Approving a submission is the ONLY path that pays the task reward
  /// (server-side, atomic) — the app just sends the decision.
  Future<void> adminApproveSubmission(String id) =>
      _request('POST', '/admin/submissions/$id/approve');

  Future<void> adminRejectSubmission(String id, {String? reviewNote}) =>
      _request('POST', '/admin/submissions/$id/reject', body: {
        if (reviewNote != null && reviewNote.trim().isNotEmpty)
          'review_note': reviewNote.trim(),
      });

  /// Referrals held for admin review (e.g. same-device sign-ups), with the
  /// referrer's and the new user's names / User IDs joined in.
  Future<List<Map<String, dynamic>>> adminReferralsPending() async =>
      (await _getList('/admin/referrals/pending'))
          .map((e) => (e as Map).cast<String, dynamic>())
          .toList();

  Future<void> adminApproveReferral(String id) =>
      _request('POST', '/admin/referrals/$id/approve');

  Future<void> adminRejectReferral(String id) =>
      _request('POST', '/admin/referrals/$id/reject');

  /// Referral leaderboard: one row per referrer with total / approved /
  /// pending / rejected counts and total earned (earnedPaisa).
  Future<List<Map<String, dynamic>>> adminReferralSummary() async =>
      (await _getList('/admin/referrals/summary'))
          .map((e) => (e as Map).cast<String, dynamic>())
          .toList();

  Future<AppTask> adminCreateTask({
    required String title,
    required String description,
    required String workUrl,
    required double reward,
    int estimatedMinutes = 0,
    String instructions = '',
    DateTime? deadline,
    String category = 'data_entry',
    String? imageData,
  }) async {
    final data = await _postMap('/admin/tasks', {
      'title': title,
      'description': description,
      'category': category,
      'workUrl': workUrl,
      'reward': reward,
      'estimatedMinutes': estimatedMinutes,
      'instructions': instructions,
      if (deadline != null) 'deadline': deadline.toIso8601String(),
      if (imageData != null && imageData.isNotEmpty) 'imageData': imageData,
      'published': true,
    });
    return AppTask.fromJson(data);
  }

  Future<List<AppTask>> adminTasks() async =>
      (await _getList('/admin/tasks'))
          .map((e) => AppTask.fromJson((e as Map).cast<String, dynamic>()))
          .toList();

  Future<void> adminUpdateTask(String id, Map<String, dynamic> body) =>
      _request('PUT', '/admin/tasks/$id', body: body);

  Future<void> adminDeleteTask(String id) =>
      _request('DELETE', '/admin/tasks/$id');

  Future<void> adminSetTaskPublished(String id, bool published) => _request(
      'POST', '/admin/tasks/$id/${published ? 'publish' : 'unpublish'}');

  Future<void> adminSendAnnouncement({
    required String title,
    required String body,
  }) =>
      _request('POST', '/admin/notifications',
          body: {'title': title, 'body': body, 'type': 'announcement'});

  /// Sends the Telegram bot token + chat id to the SERVER, which stores and
  /// uses them. The token is never persisted in the app.
  Future<void> adminSaveTelegramSettings({
    required String botToken,
    required String chatId,
  }) =>
      _request('PUT', '/admin/settings/telegram',
          body: {'botToken': botToken, 'chatId': chatId});

  /// Points the Telegram bot's webhook at this server (with the stored
  /// secret) so users pressing Start in the bot get linked. The owner taps
  /// this once in the Admin Panel after saving the bot token. Returns the
  /// server's answer, including Telegram's own result payload.
  Future<Map<String, dynamic>> adminSetupTelegramWebhook() =>
      _postMap('/admin/telegram/setup-webhook');

  /// Raw admin settings map (GET /admin/settings): money keys come back as
  /// *_paisa integers, counts as numbers, content keys as strings. The
  /// server never returns the Telegram bot token itself (only
  /// telegram_bot_token_set), so nothing secret reaches the app here.
  Future<Map<String, dynamic>> adminGetSettings() async {
    final data =
        await _request('GET', '/admin/settings') as Map<String, dynamic>;
    final inner = data['settings'];
    if (inner is Map) return inner.cast<String, dynamic>();
    return data;
  }

  /// Saves admin-editable settings (PUT /admin/settings). Money amounts are
  /// sent in TAKA under the short keys the server expects (welcome_bonus,
  /// referral_bonus, default_task_reward, min_withdraw, daily_bonus);
  /// min_referrals_for_withdraw is a plain count and the content keys are
  /// plain strings. Changes apply to the app without an app update.
  Future<void> adminUpdateSettings(Map<String, dynamic> values) =>
      _request('PUT', '/admin/settings', body: values);

  // ---------------------------------------------------------------- feed
  /// Community Feed page, newest first. [before] is the createdAt of the
  /// oldest post already shown (cursor pagination).
  Future<List<FeedPost>> feed({DateTime? before, int limit = 20}) async {
    final query = StringBuffer('/feed?limit=$limit');
    if (before != null) {
      query.write(
          '&before=${Uri.encodeQueryComponent(before.toUtc().toIso8601String())}');
    }
    return (await _getList(query.toString()))
        .map((e) => FeedPost.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  /// Creates a feed post (text and/or base64 JPEG image). The server
  /// enforces the posting ban and the daily limit with friendly errors.
  Future<FeedPost> createFeedPost({String text = '', String? imageData}) async {
    final data = await _postMap('/feed', {
      'text': text,
      if (imageData != null && imageData.isNotEmpty) 'imageData': imageData,
    });
    final inner = data['post'];
    return FeedPost.fromJson(
        inner is Map ? inner.cast<String, dynamic>() : data);
  }

  /// Live (unexpired) stories grouped by author, own group first.
  Future<List<StoryGroup>> feedStories() async =>
      (await _getList('/feed/stories'))
          .map((e) => StoryGroup.fromJson((e as Map).cast<String, dynamic>()))
          .where((g) => g.stories.isNotEmpty)
          .toList();

  /// Adds a 24-hour story (photo and/or text ≤500 chars). Same posting
  /// ban + daily limit as feed posts, enforced server-side.
  Future<FeedStory> createFeedStory(
      {String text = '', String? imageData}) async {
    final data = await _postMap('/feed/stories', {
      'text': text,
      if (imageData != null && imageData.isNotEmpty) 'imageData': imageData,
    });
    final inner = data['story'];
    return FeedStory.fromJson(
        inner is Map ? inner.cast<String, dynamic>() : data);
  }

  /// Deletes my own story.
  Future<void> deleteFeedStory(String storyId) =>
      _request('DELETE', '/feed/stories/$storyId');

  /// Like toggle; returns the new liked state and total like count.
  Future<({bool liked, int likeCount})> toggleFeedLike(String postId) async {
    final data = await _postMap('/feed/$postId/like');
    return (
      liked: data['liked'] == true,
      likeCount: toIntOrNull(data['likeCount']) ?? 0,
    );
  }

  Future<List<FeedComment>> feedComments(String postId) async =>
      (await _getList('/feed/$postId/comments'))
          .map((e) => FeedComment.fromJson((e as Map).cast<String, dynamic>()))
          .toList();

  Future<FeedComment> addFeedComment(String postId, String text) async {
    final data = await _postMap('/feed/$postId/comments', {'text': text});
    final inner = data['comment'];
    return FeedComment.fromJson(
        inner is Map ? inner.cast<String, dynamic>() : data);
  }

  /// Deletes my own feed post (server soft-deletes; others' posts 404).
  Future<void> deleteFeedPost(String postId) =>
      _request('DELETE', '/feed/$postId');

  /// Deletes my own feed comment.
  Future<void> deleteFeedComment(String commentId) =>
      _request('DELETE', '/feed/comments/$commentId');

  /// Admin: feed moderation list (all live posts, author posting state
  /// included for ban/unban).
  Future<List<FeedPost>> adminFeed() async => (await _getList('/admin/feed'))
      .map((e) => FeedPost.fromJson((e as Map).cast<String, dynamic>()))
      .toList();

  Future<void> adminDeleteFeedPost(String postId) =>
      _request('DELETE', '/admin/feed/$postId');

  Future<void> adminDeleteFeedComment(String commentId) =>
      _request('DELETE', '/admin/feed/comments/$commentId');

  /// Admin: feed posting ban/unban for one user (posts + comments).
  Future<void> adminSetUserPosting(String userId, {required bool canPost}) =>
      _request('PUT', '/admin/users/$userId/posting',
          body: {'canPost': canPost});

  // ---------------------------------------------------------- link cards
  /// Active dashboard link cards in the owner's chosen order.
  Future<List<LinkCard>> linkCards() async => (await _getList('/link-cards'))
      .map((e) => LinkCard.fromJson((e as Map).cast<String, dynamic>()))
      .toList();

  /// Admin: every link card, including switched-off ones.
  Future<List<LinkCard>> adminLinkCards() async =>
      (await _getList('/admin/link-cards'))
          .map((e) => LinkCard.fromJson((e as Map).cast<String, dynamic>()))
          .toList();

  Future<LinkCard> adminCreateLinkCard({
    required String title,
    required String url,
    String? imageData,
    bool isActive = true,
    int sortOrder = 0,
  }) async {
    final data = await _postMap('/admin/link-cards', {
      'title': title,
      'url': url,
      if (imageData != null && imageData.isNotEmpty) 'imageData': imageData,
      'isActive': isActive,
      'sortOrder': sortOrder,
    });
    final inner = data['card'];
    return LinkCard.fromJson(
        inner is Map ? inner.cast<String, dynamic>() : data);
  }

  /// Admin: partial link-card update. [imageData] semantics follow the
  /// server: omit [touchImage] to keep the image, pass imageData null
  /// with touchImage to clear it, or a base64 JPEG to replace it.
  Future<LinkCard> adminUpdateLinkCard(
    String id, {
    String? title,
    String? url,
    bool touchImage = false,
    String? imageData,
    bool? isActive,
    int? sortOrder,
  }) async {
    final data = await _request('PUT', '/admin/link-cards/$id', body: {
      if (title != null) 'title': title,
      if (url != null) 'url': url,
      if (touchImage) 'imageData': imageData,
      if (isActive != null) 'isActive': isActive,
      if (sortOrder != null) 'sortOrder': sortOrder,
    }) as Map<String, dynamic>;
    final inner = data['card'];
    return LinkCard.fromJson(
        inner is Map ? inner.cast<String, dynamic>() : data);
  }

  Future<void> adminDeleteLinkCard(String id) =>
      _request('DELETE', '/admin/link-cards/$id');
}
