import 'json_num.dart';

/// Adsterra ads configuration, served by GET /settings under `ads` and
/// edited by the owner in the Admin Panel (Admin → বিজ্ঞাপন (Ads)).
///
/// Everything here is VISIBLE, legitimate advertising: banner codes render
/// in fixed slots on Home / Tasks / Wallet / Profile, Direct Links appear
/// as clearly-labeled sponsored cards the user taps voluntarily, and the
/// sponsored break is a visible full-screen page with a close button.
/// Nothing is hidden and nothing is auto-clicked.
class AdDirectLink {
  final String title;
  final String url;

  const AdDirectLink({required this.title, required this.url});

  factory AdDirectLink.fromJson(Map<String, dynamic> json) => AdDirectLink(
        title: json['title']?.toString() ?? '',
        url: json['url']?.toString() ?? '',
      );
}

/// Sponsored break ("স্পনসরড বিরতি"): a visible full-screen sponsored page
/// shown at natural break points, at most [maxPerDay] times per day.
class AdBreakConfig {
  final bool enabled;
  final String url;
  final int maxPerDay;

  const AdBreakConfig(
      {this.enabled = false, this.url = '', this.maxPerDay = 1});

  factory AdBreakConfig.fromJson(Map<String, dynamic> json) => AdBreakConfig(
        enabled:
            json['enabled'] == true || json['enabled']?.toString() == 'true',
        url: json['url']?.toString() ?? '',
        maxPerDay: toIntOrNull(json['maxPerDay']) ?? 1,
      );
}

class AdsConfig {
  /// The eight banner slots, in Admin Panel order.
  static const List<String> slots = [
    'home',
    'home2',
    'tasks',
    'task_details',
    'wallet',
    'withdraw',
    'profile',
    'feed',
  ];

  /// Master switch from the Admin Panel. When false, no ad UI is shown
  /// anywhere in the app, whatever codes are stored.
  final bool enabled;

  /// Per-section switches (Admin keys `ad_section_<slot>_enabled`).
  /// A slot missing from the map (older server) counts as ON, so an
  /// old backend never silently hides banners the owner placed.
  final Map<String, bool> sections;

  /// Max banner impressions per device per day (Admin key
  /// `ad_daily_limit`). 0 = unlimited. Enforced on-device; see
  /// AdDailyLimit in widgets/ad_banner.dart.
  final int dailyLimit;

  /// Pasted banner/native codes by slot: 'home' (dashboard middle) |
  /// 'home2' (dashboard bottom) | 'tasks' | 'task_details' (before work
  /// starts) | 'wallet' | 'withdraw' | 'profile' | 'feed'. Empty = none.
  final Map<String, String> banners;

  /// Sponsored cards for Home (server only sends entries with a URL).
  final List<AdDirectLink> directLinks;

  final AdBreakConfig breakAd;

  const AdsConfig({
    this.enabled = false,
    this.sections = const {},
    this.dailyLimit = 0,
    this.banners = const {},
    this.directLinks = const [],
    this.breakAd = const AdBreakConfig(),
  });

  /// Is this banner section switched on in the Admin Panel?
  bool sectionEnabled(String slot) => sections[slot] ?? true;

  /// A banner renders only when ads are on, its section is on and a
  /// code exists (its own, or the documented fallback). The daily
  /// limit is checked separately at mount time.
  bool shouldShow(String slot) =>
      enabled && sectionEnabled(slot) && bannerFor(slot).trim().isNotEmpty;

  /// The pasted code for a slot ('home' | 'tasks' | 'wallet' | 'profile'),
  /// or '' when the slot has no banner.
  String bannerFor(String slot) {
    final own = banners[slot] ?? '';
    if (own.trim().isNotEmpty) return own;
    // Friendly fallbacks so one pasted code can fill related screens
    // (never the same screen twice: home2 has no fallback).
    switch (slot) {
      case 'withdraw':
        return banners['wallet'] ?? '';
      case 'task_details':
        return banners['tasks'] ?? '';
      case 'feed':
        return banners['home'] ?? '';
      default:
        return '';
    }
  }

  factory AdsConfig.fromJson(dynamic json) {
    if (json is! Map) return const AdsConfig();
    final j = json.cast<String, dynamic>();
    final banners = <String, String>{};
    final rawBanners = j['banners'];
    if (rawBanners is Map) {
      for (final slot in slots) {
        banners[slot] = rawBanners[slot]?.toString() ?? '';
      }
    }
    final links = <AdDirectLink>[];
    final rawLinks = j['directLinks'];
    if (rawLinks is List) {
      for (final e in rawLinks) {
        if (e is Map) {
          final link = AdDirectLink.fromJson(e.cast<String, dynamic>());
          if (link.url.trim().isNotEmpty) links.add(link);
        }
      }
    }
    final sections = <String, bool>{};
    final rawSections = j['sections'];
    if (rawSections is Map) {
      for (final slot in slots) {
        final v = rawSections[slot];
        if (v != null) sections[slot] = v == true || v.toString() == 'true';
      }
    }
    final rawBreak = j['breakAd'];
    final limit = toIntOrNull(j['dailyLimit']) ?? 0;
    return AdsConfig(
      enabled: j['enabled'] == true || j['enabled']?.toString() == 'true',
      sections: sections,
      dailyLimit: limit < 0 ? 0 : limit,
      banners: banners,
      directLinks: links,
      breakAd: rawBreak is Map
          ? AdBreakConfig.fromJson(rawBreak.cast<String, dynamic>())
          : const AdBreakConfig(),
    );
  }
}
