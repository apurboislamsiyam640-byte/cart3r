import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// In-app Browser section (Admin Panel → ব্রাউজার সেকশন): opens the
/// owner's chosen page in a WebView with back / forward / refresh, a
/// loading progress bar and an "open in external browser" option.
///
/// Safety: nothing from the app is shared with the page — no token,
/// no credentials, no autofill, no JS injection. Only http(s) pages
/// load inside; other schemes are handed to the system.
class BrowserScreen extends StatefulWidget {
  final String url;
  final String title;

  const BrowserScreen({super.key, required this.url, required this.title});

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  late final WebViewController _controller;
  int _progress = 0;
  bool _canGoBack = false;
  bool _canGoForward = false;
  String _currentUrl = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _currentUrl = widget.url;
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppColors.navy)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) setState(() => _progress = p);
          },
          onPageStarted: (url) {
            if (mounted) {
              setState(() {
                _currentUrl = url;
                _error = null;
              });
            }
            _refreshNavState();
          },
          onPageFinished: (url) {
            if (mounted) setState(() => _currentUrl = url);
            _refreshNavState();
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && mounted) {
              setState(() => _error = error.description);
            }
          },
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (uri == null) return NavigationDecision.prevent;
            if (uri.scheme == 'http' || uri.scheme == 'https') {
              return NavigationDecision.navigate;
            }
            // tel:/mailto:/intent: etc. go to the system, never inside.
            launchUrl(uri, mode: LaunchMode.externalApplication);
            return NavigationDecision.prevent;
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  Future<void> _refreshNavState() async {
    final back = await _controller.canGoBack();
    final forward = await _controller.canGoForward();
    if (mounted) {
      setState(() {
        _canGoBack = back;
        _canGoForward = forward;
      });
    }
  }

  Future<void> _openExternal() async {
    final uri = Uri.tryParse(_currentUrl.isEmpty ? widget.url : _currentUrl);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  String get _host {
    final uri = Uri.tryParse(_currentUrl);
    return uri?.host ?? '';
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final loading = _progress > 0 && _progress < 100;
    return PopScope(
      canPop: !_canGoBack,
      onPopInvoked: (didPop) async {
        if (!didPop && await _controller.canGoBack()) {
          await _controller.goBack();
          _refreshNavState();
        }
      },
      child: GradientScaffold(
        appBar: AppBar(
          title: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              if (_host.isNotEmpty)
                Text(_host,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 11.5, color: AppColors.textMuted)),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.open_in_new),
              tooltip: lang.t('বাইরের ব্রাউজারে খুলুন', 'Open in browser'),
              onPressed: _openExternal,
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              AnimatedOpacity(
                opacity: loading ? 1 : 0,
                duration: const Duration(milliseconds: 250),
                child: LinearProgressIndicator(
                  value: _progress / 100,
                  minHeight: 3,
                ),
              ),
              Expanded(
                child: _error != null
                    ? EmptyState(
                        icon: Icons.cloud_off_outlined,
                        message: lang.t(
                            'পেজটি লোড করা যায়নি। ইন্টারনেট চেক করে আবার চেষ্টা করুন।',
                            'The page could not be loaded. Check your internet and try again.'),
                        onRetry: () {
                          setState(() => _error = null);
                          _controller.reload();
                        },
                      )
                    : WebViewWidget(controller: _controller),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.navBackground.withOpacity(0.96),
                  border: Border(
                      top: BorderSide(color: Colors.white.withOpacity(0.10))),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back),
                      tooltip: lang.t('পেছনে', 'Back'),
                      onPressed: _canGoBack
                          ? () async {
                              await _controller.goBack();
                              _refreshNavState();
                            }
                          : null,
                    ),
                    IconButton(
                      icon: const Icon(Icons.arrow_forward),
                      tooltip: lang.t('সামনে', 'Forward'),
                      onPressed: _canGoForward
                          ? () async {
                              await _controller.goForward();
                              _refreshNavState();
                            }
                          : null,
                    ),
                    IconButton(
                      icon: const Icon(Icons.refresh),
                      tooltip: lang.t('রিফ্রেশ', 'Refresh'),
                      onPressed: () => _controller.reload(),
                    ),
                    IconButton(
                      icon: const Icon(Icons.home_outlined),
                      tooltip: lang.t('শুরুর পেজ', 'Start page'),
                      onPressed: () =>
                          _controller.loadRequest(Uri.parse(widget.url)),
                    ),
                    IconButton(
                      icon: const Icon(Icons.open_in_new),
                      tooltip:
                          lang.t('বাইরের ব্রাউজারে খুলুন', 'Open in browser'),
                      onPressed: _openExternal,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
