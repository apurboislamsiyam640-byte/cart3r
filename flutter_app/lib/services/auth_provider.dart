import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/user_model.dart';
import 'api_service.dart';

/// Holds the login session.
///
/// The JWT is kept in flutter_secure_storage (encrypted on device) so the
/// user stays logged in across app restarts — auto-login — until logout.
class AuthProvider extends ChangeNotifier {
  AuthProvider(this.api);

  final ApiService api;
  static const _storage = FlutterSecureStorage();
  static const _tokenKey = 'cart3r_jwt';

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
    try {
      final token = await _readToken();
      if (token != null && token.isNotEmpty) {
        api.accessToken = token;
        _user = await api.me();
      }
    } catch (_) {
      await _clearLocal();
    } finally {
      _restoring = false;
      notifyListeners();
    }
  }

  // ------------------------------------------------------------------
  // Failure-proof token storage.
  //
  // flutter_secure_storage can throw a PlatformException on devices
  // whose Android KeyStore / EncryptedSharedPreferences entry got
  // corrupted (a known failure after app updates on some OEM ROMs).
  // A storage failure must NEVER break login: the session then simply
  // lives in memory for this run instead of persisting across restarts.
  // ------------------------------------------------------------------

  /// Read the saved token; null when absent OR when storage is broken.
  Future<String?> _readToken() async {
    try {
      return await _storage.read(key: _tokenKey);
    } catch (_) {
      return null;
    }
  }

  /// Persist [token]. If the write fails, delete the (possibly corrupted)
  /// key and retry once; if it still fails, give up silently — the
  /// in-memory session is unaffected either way. Never throws.
  Future<void> _writeToken(String token) async {
    try {
      await _storage.write(key: _tokenKey, value: token);
      return;
    } catch (_) {
      // Fall through to the delete-and-retry below.
    }
    await _clearToken();
    try {
      await _storage.write(key: _tokenKey, value: token);
    } catch (_) {
      // Storage stays broken on this device: in-memory session only.
    }
  }

  /// Delete the saved token. Never throws.
  Future<void> _clearToken() async {
    try {
      await _storage.delete(key: _tokenKey);
    } catch (_) {
      // Nothing more we can do — the in-memory session is already gone.
    }
  }

  Future<void> _saveSession(String token, AppUser user) async {
    // Set the in-memory session FIRST: login succeeds even when the
    // on-device storage write below fails.
    api.accessToken = token;
    _user = user;
    notifyListeners();
    // Persist for auto-login on the next launch — best effort only.
    await _writeToken(token);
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
    notifyListeners();
  }

  /// Saves profile edits (name / photo) on the server and swaps in the
  /// returned user object so every screen shows the new profile at once.
  Future<void> updateProfile({String? name, String? avatarData}) async {
    _user = await api.updateProfile(name: name, avatarData: avatarData);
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
  }

  Future<void> logout() async {
    await api.logout();
    await _clearLocal();
    notifyListeners();
  }
}
