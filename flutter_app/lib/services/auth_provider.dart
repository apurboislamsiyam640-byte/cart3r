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
      final token = await _storage.read(key: _tokenKey);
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

  Future<void> _saveSession(String token, AppUser user) async {
    api.accessToken = token;
    await _storage.write(key: _tokenKey, value: token);
    _user = user;
    notifyListeners();
  }

  Future<void> login(String identifier, String password) async {
    final result = await api.login(identifier: identifier, password: password);
    await _saveSession(result.token, result.user);
  }

  Future<void> register({
    required String name,
    required String whatsapp,
    required String email,
    required String password,
    String? referralCode,
  }) async {
    final result = await api.register(
      name: name,
      whatsapp: whatsapp,
      email: email,
      password: password,
      referralCode: referralCode,
    );
    await _saveSession(result.token, result.user);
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
    await _storage.delete(key: _tokenKey);
  }

  Future<void> logout() async {
    await api.logout();
    await _clearLocal();
    notifyListeners();
  }
}
