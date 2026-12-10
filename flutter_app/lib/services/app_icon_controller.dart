import 'package:flutter/services.dart';

import '../icons/app_icons.dart';
import 'local_store.dart';

/// Holds the active launcher icon for this phone.
///
/// The server is the source of truth (the owner's Admin Panel choice,
/// delivered as `appIcon` in GET /settings and applied by
/// [ApiService.settings]); the last applied id is also kept on the device
/// (plain on-device storage, same pattern as ThemeController) so the
/// correct icon is re-applied on the next launch, before the settings
/// fetch returns.
///
/// The actual switch is done natively: [setIcon] calls the `setIcon`
/// method on the `cart3r/app_icon` channel, handled in MainActivity.kt,
/// which enables one launcher component (MainActivity for `default`, or
/// that icon's activity-alias) and disables the others. The call never
/// throws to the caller — failures are swallowed so a missing/locked
/// component can never break login or the home screen.
class AppIconController {
  AppIconController._() {
    _restore();
  }

  static final AppIconController instance = AppIconController._();

  static const _key = 'cart3r_app_icon';
  static const _channel = MethodChannel('cart3r/app_icon');

  String _iconId = AppIcons.defaultId;

  String get iconId => _iconId;
  AppIconOption get option => AppIcons.byId(_iconId);

  Future<void> _restore() async {
    try {
      final saved = await LocalStore.get(_key);
      if (AppIcons.isValid(saved) && saved != _iconId) {
        _iconId = saved!;
        await _applyNative(_iconId);
      }
    } catch (_) {
      // Storage or channel unavailable: keep the default icon.
    }
  }

  /// Switch the launcher icon now. Unknown ids are ignored; the choice is
  /// persisted so it survives restarts. The native switch is applied on
  /// every call, not only when the id changed: if an earlier native call
  /// failed silently, the next settings fetch must be able to heal it
  /// instead of trusting the persisted id.
  Future<void> setIcon(String id) async {
    if (!AppIcons.isValid(id)) return;
    _iconId = id;
    await _persist(id);
    await _applyNative(id);
  }

  /// Apply the icon id the server sent in GET /settings.
  Future<void> applyFromServer(String? id) async {
    if (id != null) await setIcon(id);
  }

  Future<void> _applyNative(String id) async {
    try {
      final option = AppIcons.byId(id);
      await _channel.invokeMethod<bool>('setIcon', {
        'alias': option.alias ?? 'default',
      });
    } catch (_) {
      // Icon switching is best-effort (some launchers / OEM skins ignore
      // component changes until reboot). Never break the app over it.
    }
  }

  Future<void> _persist(String id) async {
    try {
      await LocalStore.set(_key, id);
    } catch (_) {
      // Non-fatal: the icon still applies for this session.
    }
  }
}
