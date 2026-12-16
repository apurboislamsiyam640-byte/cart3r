/// In-app Browser section config, served by GET /settings under
/// `browser` and edited in Admin Panel → ব্রাউজার সেকশন
/// (admin keys browser_enabled / browser_url / browser_title).
///
/// When enabled with a URL, Home shows a Browser card that opens the
/// page in an in-app WebView. No app credentials are ever shared with
/// the page (nothing is injected; no autofill).
class BrowserConfig {
  final bool enabled;
  final String url;
  final String title;

  const BrowserConfig({this.enabled = false, this.url = '', this.title = ''});

  bool get isVisible =>
      enabled &&
      (url.trim().startsWith('http://') || url.trim().startsWith('https://'));

  String get displayTitle => title.trim().isNotEmpty ? title.trim() : 'Browser';

  factory BrowserConfig.fromJson(dynamic json) {
    if (json is! Map) return const BrowserConfig();
    final j = json.cast<String, dynamic>();
    return BrowserConfig(
      enabled: j['enabled'] == true || j['enabled']?.toString() == 'true',
      url: j['url']?.toString() ?? '',
      title: j['title']?.toString() ?? '',
    );
  }
}
