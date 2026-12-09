import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/app_notification.dart';
import '../models/support_message.dart';
import '../models/task_model.dart';
import '../models/user_model.dart';
import '../models/wallet_model.dart';
import '../models/withdrawal_model.dart';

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
///   POST   /admin/tasks              POST   /admin/notifications (announcement)
///   PUT    /admin/settings/telegram  (bot token + chat id -> stored on SERVER only)
///   GET    /support/my               POST   /support/my (in-app support chat)
///   GET    /admin/support            GET|POST /admin/support/:userId
class ApiService {
  ApiService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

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
  }) async {
    final http.Response res;
    try {
      final uri = _uri(path);
      final encoded = body == null ? null : jsonEncode(body);
      res = await switch (method) {
        'POST' => _client
            .post(uri, headers: _headers, body: encoded)
            .timeout(AppConfig.requestTimeout),
        'PUT' => _client
            .put(uri, headers: _headers, body: encoded)
            .timeout(AppConfig.requestTimeout),
        _ => _client.get(uri, headers: _headers).timeout(
              AppConfig.requestTimeout,
            ),
      };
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
          [Map<String, dynamic>? body]) async =>
      (await _request('POST', path, body: body)) as Map<String, dynamic>;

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
    final data = await _postMap('/auth/register', {
      'name': name,
      'whatsapp': whatsapp,
      'email': email,
      'password': password,
      if (referralCode != null && referralCode.isNotEmpty)
        'referralCode': referralCode,
    });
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
    final data = await _postMap('/auth/login', {
      'identifier': identifier,
      'password': password,
    });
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
    return AppSettings.fromJson(data);
  }

  // --------------------------------------------------------------- tasks
  Future<List<AppTask>> tasks() async =>
      (await _getList('/tasks'))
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

  Future<List<Withdrawal>> myWithdrawals() async =>
      (await _getList('/withdrawals/mine'))
          .map((e) => Withdrawal.fromJson((e as Map).cast<String, dynamic>()))
          .toList();

  // ------------------------------------------------------- notifications
  Future<List<AppNotification>> notifications() async =>
      (await _getList('/notifications'))
          .map((e) =>
              AppNotification.fromJson((e as Map).cast<String, dynamic>()))
          .toList();

  Future<void> markNotificationRead(String id) =>
      _request('POST', '/notifications/$id/read');

  // ------------------------------------------------------------ support
  /// My support conversation with the admin, oldest first (chat order).
  /// Fetching it also marks the admin's replies as read on the server.
  Future<List<SupportMessage>> supportThread() async =>
      (await _getList('/support/my'))
          .map((e) =>
              SupportMessage.fromJson((e as Map).cast<String, dynamic>()))
          .toList();

  /// Sends one support message; returns the stored message (or null when
  /// the server did not echo it back).
  Future<SupportMessage?> sendSupportMessage(String message) async {
    final data = await _postMap('/support/my', {'message': message});
    final inner = data['message'];
    return inner is Map
        ? SupportMessage.fromJson(inner.cast<String, dynamic>())
        : null;
  }

  /// Admin inbox: one conversation per user who has contacted support.
  Future<List<SupportConversation>> adminSupportConversations() async =>
      (await _getList('/admin/support'))
          .map((e) =>
              SupportConversation.fromJson((e as Map).cast<String, dynamic>()))
          .toList();

  /// Admin: full thread with one user (opening it marks their messages
  /// as read by admin on the server).
  Future<List<SupportMessage>> adminSupportThread(String userId) async =>
      (await _getList('/admin/support/$userId'))
          .map((e) =>
              SupportMessage.fromJson((e as Map).cast<String, dynamic>()))
          .toList();

  /// Admin: reply in a user's support thread. The server also creates an
  /// in-app notification for the user.
  Future<void> adminSupportReply(String userId, String message) =>
      _request('POST', '/admin/support/$userId', body: {'message': message});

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

  Future<List<AppUser>> adminUsers() async =>
      (await _getList('/admin/users'))
          .map((e) => AppUser.fromJson((e as Map).cast<String, dynamic>()))
          .toList();

  Future<void> adminSetUserSuspended(String userId, {required bool suspend}) =>
      _request('POST', '/admin/users/$userId/${suspend ? 'ban' : 'restore'}');

  Future<List<Withdrawal>> adminWithdrawals({String status = 'pending'}) async =>
      (await _getList('/admin/withdrawals?status=$status'))
          .map((e) => Withdrawal.fromJson((e as Map).cast<String, dynamic>()))
          .toList();

  Future<void> adminDecideWithdrawal(String id, {required bool approve}) =>
      _request('POST', '/admin/withdrawals/$id/${approve ? 'approve' : 'reject'}');

  Future<AppTask> adminCreateTask({
    required String title,
    required String description,
    required String workUrl,
    required double reward,
    int estimatedMinutes = 0,
    String instructions = '',
    DateTime? deadline,
  }) async {
    final data = await _postMap('/admin/tasks', {
      'title': title,
      'description': description,
      'category': 'data_entry',
      'workUrl': workUrl,
      'reward': reward,
      'estimatedMinutes': estimatedMinutes,
      'instructions': instructions,
      if (deadline != null) 'deadline': deadline.toIso8601String(),
      'published': true,
    });
    return AppTask.fromJson(data);
  }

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

  /// Raw admin settings map (GET /admin/settings): money keys come back as
  /// *_paisa integers, counts as numbers, content keys as strings. The
  /// server never returns the Telegram bot token itself (only
  /// telegram_bot_token_set), so nothing secret reaches the app here.
  Future<Map<String, dynamic>> adminGetSettings() async {
    final data = await _request('GET', '/admin/settings') as Map<String, dynamic>;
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
}
