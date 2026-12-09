import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:provider/provider.dart';

import '../screens/sponsored_break_screen.dart';
import 'api_service.dart';

/// Decides whether to show the sponsored break ("স্পনসরড বিরতি") — the
/// VISIBLE full-screen sponsored page configured in the Admin Panel
/// (Admin → বিজ্ঞাপন (Ads)).
///
/// Shown only when ALL of these hold:
///   * ads are enabled and the break itself is enabled,
///   * a break URL is set, and
///   * today's shown count (kept on the device) is below the admin's
///     per-day cap (ad_break_max_per_day).
/// Callers pass a [trigger] ('app_open' | 'task_submitted') naming the
/// natural break point; both triggers follow the same rules today.
class SponsoredBreak {
  SponsoredBreak._();

  static const _storage = FlutterSecureStorage();
  static const _dateKey = 'cart3r_ad_break_date';
  static const _countKey = 'cart3r_ad_break_count';

  static String _todayKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month}-${now.day}';
  }

  /// Shows the break when the rules above allow it. Returns true when the
  /// break was actually shown. Never throws — ads must not break the app.
  static Future<bool> maybeShow(
    BuildContext context, {
    required String trigger,
  }) async {
    try {
      final settings = await context.read<ApiService>().settings();
      final breakAd = settings.ads.breakAd;
      if (!settings.ads.enabled ||
          !breakAd.enabled ||
          breakAd.url.trim().isEmpty ||
          breakAd.maxPerDay <= 0) {
        return false;
      }

      // Per-day cap, counted on the device (date + count in secure
      // storage, the app's existing storage mechanism).
      var shownToday = 0;
      try {
        final savedDate = await _storage.read(key: _dateKey);
        if (savedDate == _todayKey()) {
          shownToday =
              int.tryParse(await _storage.read(key: _countKey) ?? '') ?? 0;
        }
      } catch (_) {
        // Storage unreadable: treat as "not shown yet" for today.
      }
      if (shownToday >= breakAd.maxPerDay) return false;
      if (!context.mounted) return false;

      // Count this showing BEFORE pushing the page, so a crash or kill
      // mid-break cannot exceed the daily cap.
      try {
        await _storage.write(key: _dateKey, value: _todayKey());
        await _storage.write(
            key: _countKey, value: '${shownToday + 1}');
      } catch (_) {
        // Best effort — still show the break.
      }
      if (!context.mounted) return false;

      await Navigator.of(context).push(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => SponsoredBreakScreen(url: breakAd.url.trim()),
        ),
      );
      return true;
    } catch (_) {
      // Settings fetch / navigation failure: no break, no noise.
      return false;
    }
  }
}
