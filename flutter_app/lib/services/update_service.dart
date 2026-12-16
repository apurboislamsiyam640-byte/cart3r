import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../l10n/app_strings.dart';
import '../models/app_notification.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import 'api_service.dart';

/// In-app update flow for APK-link distribution (no Play Store).
///
/// On app start (once per launch, after the user is logged in) the app
/// fetches GET /settings and compares the server's `latestVersionCode`
/// (admin-editable) with this build's [AppConfig.appVersionCode]. When the
/// server version is newer, a popup offers the update; tapping
/// "আপডেট করুন" downloads the APK from `updateUrl` INSIDE the app with a
/// progress bar, then hands the file to the Android system installer.
class UpdateService {
  UpdateService._();

  static bool _checkedThisLaunch = false;
  static bool _forceScreenOpen = false;

  /// Force-update gate: when Admin set Latest higher + force on, old
  /// versions are blocked by a full-screen update screen until updated.
  /// Checked on launch and on resume. Returns true when blocked.
  /// Offline/server error never blocks (fail open, retry on resume).
  static Future<bool> checkForceUpdate(BuildContext context) async {
    if (_forceScreenOpen) return true;
    final AppSettings settings;
    try {
      settings = await context.read<ApiService>().settings();
    } catch (_) {
      return false;
    }
    if (!context.mounted) return false;
    if (!settings.forceUpdate ||
        settings.latestVersionCode <= AppConfig.appVersionCode ||
        settings.updateUrl.isEmpty) {
      return false;
    }
    _forceScreenOpen = true;
    await Navigator.of(context).push(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _ForceUpdateScreen(settings: settings),
    ));
    _forceScreenOpen = false;
    return true;
  }

  /// Checks for an update and shows the popup if one is available.
  /// Safe to call on every MainShell creation: it runs at most once per
  /// app launch and silently does nothing when offline / up to date.
  /// Returns true when the update popup was actually shown, so the caller
  /// can give it priority over other launch popups (e.g. referral promo).
  static Future<bool> maybeShowUpdateDialog(BuildContext context) async {
    if (_checkedThisLaunch) return false;
    _checkedThisLaunch = true;

    final AppSettings settings;
    try {
      settings = await context.read<ApiService>().settings();
    } catch (_) {
      return false; // Offline / server error: never block the app over an update.
    }
    if (!context.mounted) return false;
    if (settings.latestVersionCode <= AppConfig.appVersionCode) return false;
    if (settings.updateUrl.isEmpty) return false;

    final lang = context.read<LanguageController>();
    final message = settings.updateMessage.trim().isNotEmpty
        ? settings.updateMessage.trim()
        : lang.t(
            'নতুন আপডেট এসেছে! আরও ভালো অভিজ্ঞতার জন্য এখনই আপডেট করুন।',
            'A new update is available! Update now for a better experience.');

    await showDialog<void>(
      context: context,
      barrierDismissible: !settings.forceUpdate,
      builder: (ctx) => PopScope(
        canPop: !settings.forceUpdate,
        child: AlertDialog(
          backgroundColor: AppColors.navyCard,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.purple.withOpacity(0.45),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: const Icon(Icons.system_update,
                    color: Colors.white, size: 32),
              ),
              const SizedBox(height: 16),
              Text(
                lang.t('নতুন আপডেট এসেছে 🎉', 'New Update Available 🎉'),
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textMuted, height: 1.5),
              ),
              if (settings.latestVersionName.isNotEmpty) ...[
                const SizedBox(height: 10),
                StatusPill(
                  label:
                      '${lang.t('ভার্সন', 'Version')}: ${settings.latestVersionName}',
                  color: AppColors.electricBlue,
                ),
              ],
              const SizedBox(height: 20),
              GradientButton(
                label: lang.t('আপডেট করুন', 'Update Now'),
                icon: Icons.download,
                onPressed: () {
                  Navigator.of(ctx).pop();
                  _downloadAndInstall(context, settings.updateUrl);
                },
              ),
              if (!settings.forceUpdate) ...[
                const SizedBox(height: 6),
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text(lang.t('পরে', 'Later')),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return true;
  }

  /// Downloads the APK behind a modal progress dialog; on success the
  /// Android system installer is opened for the downloaded file.
  static Future<void> _downloadAndInstall(
      BuildContext context, String url) async {
    final lang = context.read<LanguageController>();
    final file = await showDialog<File>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _DownloadDialog(url: url, lang: lang),
    );
    if (!context.mounted) return;
    if (file == null) {
      showMessage(
        context,
        lang.t(
            'ডাউনলোড ব্যর্থ হয়েছে। ইন্টারনেট সংযোগ চেক করে আবার চেষ্টা করুন।',
            'Download failed. Please check your internet connection and try again.'),
        error: true,
      );
      return;
    }
    final result = await OpenFilex.open(
      file.path,
      type: 'application/vnd.android.package-archive',
    );
    if (result.type != ResultType.done && context.mounted) {
      showMessage(
        context,
        lang.t(
            'ইনস্টলার খোলা যায়নি। ফোনের সেটিংসে এই অ্যাপকে "অজানা অ্যাপ ইনস্টল" করার অনুমতি দিয়ে আবার চেষ্টা করুন।',
            'Could not open the installer. Allow "install unknown apps" for Data entry Homework in your phone settings and try again.'),
        error: true,
      );
    }
  }
}


/// Full-screen force-update block: no back, no dismiss — download and
/// install the new version to continue.
class _ForceUpdateScreen extends StatelessWidget {
  final AppSettings settings;
  const _ForceUpdateScreen({required this.settings});

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final message = settings.updateMessage.trim().isNotEmpty
        ? settings.updateMessage.trim()
        : lang.t('নতুন আপডেট এসেছে। চালিয়ে যেতে আপডেট করুন।',
            'A new update is available. Please update to continue.');
    return PopScope(
      canPop: false,
      child: GradientScaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(Icons.system_update,
                    size: 72, color: AppColors.electricBlue),
                const SizedBox(height: 20),
                Text(lang.t('আপডেট প্রয়োজন', 'Update Required'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w900)),
                const SizedBox(height: 12),
                Text(message,
                    textAlign: TextAlign.center,
                    style:
                        const TextStyle(color: AppColors.textMuted, height: 1.5)),
                if (settings.latestVersionName.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Center(
                    child: StatusPill(
                      label:
                          '${lang.t('নতুন ভার্সন', 'New version')}: ${settings.latestVersionName}',
                      color: AppColors.electricBlue,
                    ),
                  ),
                ],
                const SizedBox(height: 28),
                GradientButton(
                  label: lang.t('এখনই আপডেট করুন', 'Update Now'),
                  icon: Icons.download,
                  onPressed: () =>
                      UpdateService._downloadAndInstall(context, settings.updateUrl),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Modal progress dialog that owns the APK download: streams the file to
/// the app temp directory while showing percentage + progress bar, then
/// pops with the downloaded [File] (or null on failure).
class _DownloadDialog extends StatefulWidget {
  final String url;
  final LanguageController lang;

  const _DownloadDialog({required this.url, required this.lang});

  @override
  State<_DownloadDialog> createState() => _DownloadDialogState();
}

class _DownloadDialogState extends State<_DownloadDialog> {
  double? _progress; // null = size unknown / connecting

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    try {
      final file = await _downloadApk(widget.url);
      if (mounted) Navigator.of(context).pop(file);
    } catch (_) {
      if (mounted) Navigator.of(context).pop(null);
    }
  }

  /// Streams the APK into the temp directory as CART3R-update.apk.
  /// Throws on any network / IO failure. Both the connect and the
  /// transfer are time-boxed (30s without a single byte is a dead
  /// connection), so the non-dismissible progress dialog ALWAYS exits —
  /// with the file, or with null and an error message.
  Future<File> _downloadApk(String url) async {
    final client = http.Client();
    try {
      final response = await client
          .send(http.Request('GET', Uri.parse(url)))
          .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('Download failed (${response.statusCode})');
      }
      final total = response.contentLength ?? -1;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/CART3R-update.apk');
      final sink = file.openWrite();
      var received = 0;
      try {
        await for (final chunk
            in response.stream.timeout(const Duration(seconds: 30))) {
          sink.add(chunk);
          received += chunk.length;
          if (mounted && total > 0) {
            setState(() => _progress = received / total);
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (received == 0) throw const HttpException('Downloaded file is empty');
      return file;
    } finally {
      client.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.lang;
    final pct = _progress == null ? null : (_progress! * 100).round();
    return PopScope(
      canPop: false,
      child: AlertDialog(
        backgroundColor: AppColors.navyCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.downloading,
                size: 40, color: AppColors.electricBlue),
            const SizedBox(height: 14),
            Text(
              lang.t('আপডেট ডাউনলোড হচ্ছে…', 'Downloading update…'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: _progress,
                minHeight: 9,
                backgroundColor: Colors.white.withOpacity(0.12),
                valueColor: AlwaysStoppedAnimation<Color>(
                    AppColors.electricBlue),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              pct == null ? '…' : '$pct%',
              style: const TextStyle(
                  color: AppColors.textMuted, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}
