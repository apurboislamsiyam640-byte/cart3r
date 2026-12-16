import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'local_store.dart';
import 'push_notifications.dart';

import '../live/live_controller.dart';
import '../models/user_model.dart';
import 'api_service.dart';

/// Holds the login session.
///
/// The JWT is kept on the device (plain app-private storage, see
/// [LocalStore]) so the user stays logged in across app restarts —
/// auto-login — until logout.
class AuthProvider extends ChangeNotifier {
  AuthProvider(this.api);

  final ApiService api;
  static const _tokenKey = 'cart3r_jwt';
  static const _userKey = 'cart3r_user_cache';

  AppUser? _user;
  bool _restoring = true;
  bool _adminVerified = false;

  AppUser? get user => _user;
  bool get isLoggedIn => _user != null;
  bool get isRestoring => _restoring;

  /// True only for this session after the server approved the admin gate.
  bool get adminVerified => _adminVerified && (_user?.isAdmin ?? false);

  /// Call once at startup: restores the saved session, if any.
  Future<void> restoreSession() async {
    // Instant restore: cached user goes straight home, server refresh
    // happens in the background. Session is cleared ONLY on a real
    // 401/403 answer — never on slow/no network, so login persists.
    try {
      final token = await _readToken();
      if (token != null && token.isNotEmpty) {
        api.accessToken = token;
        final cached = await LocalStore.get(_userKey);
        if (cached != null && cached.isNotEmpty) {
          try {
            _user = AppUser.fromJson(
                (jsonDecode(cached) as Map).cast<String, dynamic>());
          } catch (_) {}
        }
        _restoring = false;
        notifyListeners();
        unawaited(_refreshInBackground());
        unawaited(PushNotifications.instance.registerCurrentToken(api));
        return;
      }
    } catch (_) {}
    _restoring = false;
    notifyListeners();
  }

  Future<void> _refreshInBackground() async {
    try {
      _user = await api.me();
      _cacheUser(_user!);
      notifyListeners();
    } on ApiException catch (e) {
      if (e.statusCode == 401 || e.statusCode == 403) {
        await _clearLocal();
        notifyListeners();
      }
      // Network/timeout: keep cached session, stay logged in.
    } catch (_) {}
  }

  void _cacheUser(AppUser user) {
    LocalStore.set(_userKey, jsonEncode(user.toJson()));
  }

  // ------------------------------------------------------------------
  // Failure-proof token storage.
  //
  // On-device storage must NEVER break or stall login: on some
  // phones the encrypted store's KeyStore call hangs forever instead
  // of throwing (seen on Xiaomi/Android 11 — the server answered the
  // login with 200, then the app froze before its next request).
  // LocalStore therefore uses plain SharedPreferences with a hard
  // timeout on every call, and the login path never awaits the write.
  // ------------------------------------------------------------------

  /// Read the saved token; null when absent OR when storage is broken.
  Future<String?> _readToken() => LocalStore.get(_tokenKey);

  /// Persist [token] in the background. Never awaited by the login
  /// flow and never throws: the in-memory session is already live, this
  /// only enables auto-login on the next launch.
  void _persistToken(String token) {
    LocalStore.set(_tokenKey, token);
  }

  /// Delete the saved token. Never throws.
  Future<void> _clearToken() => LocalStore.remove(_tokenKey);

  Future<void> _saveSession(String token, AppUser user) async {
    // Set the in-memory session FIRST: login succeeds even when the
    // on-device storage write below fails.
    api.accessToken = token;
    _user = user;
    notifyListeners();
    unawaited(PushNotifications.instance.registerCurrentToken(api));
    // Persist for auto-login on the next launch — fire-and-forget, so
    // a slow or broken on-device store can never stall the login.
    _persistToken(token);
    _cacheUser(user);
  }

  Future<void> login(String identifier, String password) async {
    final result = await _loginWithRetry(identifier, password);
    await _saveSession(result.token, result.user);
  }

  /// One automatic retry when the request never got an answer at all —
  /// a timeout / connection failure surfaces as an [ApiException] with a
  /// null statusCode. On a cold free-tier server the first attempt wakes
  /// the backend, so the retry usually lands at once. Real HTTP answers
  /// (401 wrong password, 423 temporarily locked, ...) are NOT retried.
  Future<({String token, AppUser user})> _loginWithRetry(
      String identifier, String password) async {
    try {
      return await api.login(identifier: identifier, password: password);
    } on ApiException catch (e) {
      if (e.statusCode != null) rethrow;
      return api.login(identifier: identifier, password: password);
    }
  }

  Future<void> register({
    required String name,
    required String whatsapp,
    required String email,
    required String password,
    String? referralCode,
  }) async {
    try {
      final result = await api.register(
        name: name,
        whatsapp: whatsapp,
        email: email,
        password: password,
        referralCode: referralCode,
      );
      await _saveSession(result.token, result.user);
    } on ApiException catch (e) {
      // Slow-network trap: the registration can succeed on the server
      // while its answer never reaches the phone (timeout — statusCode
      // null), and a repeat attempt then answers 409 "already
      // registered". In both cases one login with the same Gmail +
      // password tells the truth: if it succeeds, the account exists and
      // is ours, so we proceed exactly like a fresh registration; if it
      // fails, the ORIGINAL register error is the one worth showing.
      // Exactly one fallback attempt — no loop.
      if (e.statusCode != null && e.statusCode != 409) rethrow;
      try {
        await login(email, password);
      } catch (_) {
        throw e;
      }
    }
  }

  Future<void> refreshUser() async {
    if (!isLoggedIn) return;
    _user = await api.me();
    _cacheUser(_user!);
    notifyListeners();
  }

  /// Saves profile edits (name / photo) on the server and swaps in the
  /// returned user object so every screen shows the new profile at once.
  Future<void> updateProfile({String? name, String? avatarData}) async {
    _user = await api.updateProfile(name: name, avatarData: avatarData);
    notifyListeners();
  }

  /// Merges a saved public-profile edit (PATCH /users/me/profile) into
  /// the in-memory user so every screen shows it at once. The profile
  /// payload has no email/whatsapp/role, so it can never replace the
  /// whole user object — only the public fields are copied over.
  /// [clearCover] = the cover photo was removed.
  void applyProfileUpdate({
    String? name,
    String? avatarData,
    String? coverData,
    bool clearCover = false,
    String? bio,
    String? about,
  }) {
    final current = _user;
    if (current == null) return;
    _user = current.copyWith(
      name: name,
      avatarData: avatarData,
      coverData: coverData,
      clearCover: clearCover,
      bio: bio,
      about: about,
    );
    notifyListeners();
  }

  void setAdminVerified(bool value) {
    _adminVerified = value;
    notifyListeners();
  }

  Future<void> _clearLocal() async {
    api.accessToken = null;
    _user = null;
    _adminVerified = false;
    await _clearToken();
    await LocalStore.remove(_userKey);
  }

  Future<void> logout() async {
    // A live session belongs to the logged-in account: disconnect it
    // before the session is cleared so it never outlives the login.
    await LiveController.instance.endLocal();
    // Remove this phone's push token while the JWT is still valid, so
    // the next account on this phone never receives this user's pushes.
    await PushNotifications.instance.unregisterCurrentToken(api);
    await api.logout();
    await _clearLocal();
    notifyListeners();
  }
}
