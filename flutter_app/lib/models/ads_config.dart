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

  const AdBreakConfig({this.enabled = false, this.url = '', this.maxPerDay = 1});

  factory AdBreakConfig.fromJson(Map<String, dynamic> json) => AdBreakConfig(
        enabled: json['enabled'] == true || json['enabled']?.toString() == 'true',
        url: json['url']?.toString() ?? '',
        maxPerDay: toIntOrNull(json['maxPerDay']) ?? 1,
      );
}

class AdsConfig {
  /// Master switch from the Admin Panel. When false, no ad UI is shown
  /// anywhere in the app, whatever codes are stored.
  final bool enabled;

  /// Pasted banner/native codes by slot: 'home' | 'tasks' | 'wallet' |
  /// 'profile'. Empty string = no banner in that slot.
  final Map<String, String> banners;

  /// Sponsored cards for Home (server only sends entries with a URL).
  final List<AdDirectLink> directLinks;

  final AdBreakConfig breakAd;

  const AdsConfig({
    this.enabled = false,
    this.banners = const {},
    this.directLinks = const [],
    this.breakAd = const AdBreakConfig(),
  });

  /// The pasted code for a slot ('home' | 'tasks' | 'wallet' | 'profile'),
  /// or '' when the slot has no banner.
  String bannerFor(String slot) => banners[slot] ?? '';

  factory AdsConfig.fromJson(dynamic json) {
    if (json is! Map) return const AdsConfig();
    final j = json.cast<String, dynamic>();
    final banners = <String, String>{};
    final rawBanners = j['banners'];
    if (rawBanners is Map) {
      for (final slot in ['home', 'tasks', 'wallet', 'profile']) {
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
    final rawBreak = j['breakAd'];
    return AdsConfig(
      enabled: j['enabled'] == true || j['enabled']?.toString() == 'true',
      banners: banners,
      directLinks: links,
      breakAd: rawBreak is Map
          ? AdBreakConfig.fromJson(rawBreak.cast<String, dynamic>())
          : const AdBreakConfig(),
    );
  }
}
