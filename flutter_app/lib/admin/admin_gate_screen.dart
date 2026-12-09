import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../services/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import 'admin_panel_screen.dart';

/// Admin Panel login gate (Settings → Admin Panel).
///
/// The lock is enforced by the SERVER: it checks that the signed-in account
/// has role == admin AND verifies the admin password. No admin password or
/// PIN is hardcoded in, or stored by, the app. Repeated wrong attempts are
/// handled server-side (temporary lock + Telegram alert to the admin).
class AdminGateScreen extends StatefulWidget {
  const AdminGateScreen({super.key});

  @override
  State<AdminGateScreen> createState() => _AdminGateScreenState();
}

class _AdminGateScreenState extends State<AdminGateScreen> {
  final _password = TextEditingController();
  bool _loading = false;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    // Already verified this session -> straight into the panel.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.read<AuthProvider>().adminVerified) {
        Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (_) => const AdminPanelScreen()));
      }
    });
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    final lang = context.read<LanguageController>();
    final auth = context.read<AuthProvider>();
    if (!(auth.user?.isAdmin ?? false)) {
      showMessage(
          context,
          lang.t('এই অ্যাকাউন্টটি Admin নয়। অনুগ্রহ করে Admin অ্যাকাউন্ট দিয়ে লগইন করুন।',
              'This account is not an admin account. Please sign in with the admin account.'),
          error: true);
      return;
    }
    setState(() => _loading = true);
    try {
      final ok = await context
          .read<ApiService>()
          .verifyAdmin(password: _password.text);
      if (!mounted) return;
      if (ok) {
        auth.setAdminVerified(true);
        Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (_) => const AdminPanelScreen()));
      } else {
        showMessage(
            context,
            lang.t('Admin পাসওয়ার্ড সঠিক নয়।',
                'The admin password is incorrect.'),
            error: true);
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    return GradientScaffold(
      appBar: AppBar(title: const Text('Admin Panel')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.lock,
                  size: 62, color: AppColors.purpleBright),
              const SizedBox(height: 16),
              Text(lang.t('Admin Panel লক করা আছে', 'The Admin Panel is locked'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(
                lang.t(
                    'এটি খুলতে Admin অ্যাকাউন্টে লগইন থাকতে হবে এবং Admin পাসওয়ার্ড দিতে হবে। যাচাই সার্ভারেই সম্পন্ন হয়।',
                    'To unlock it, you must be signed in with the admin account and enter the admin password. Verification is done on the server.'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textMuted),
              ),
              const SizedBox(height: 22),
              TextField(
                controller: _password,
                obscureText: _obscure,
                decoration: InputDecoration(
                  labelText: lang.t('Admin পাসওয়ার্ড', 'Admin Password'),
                  prefixIcon: const Icon(Icons.key_outlined),
                  suffixIcon: IconButton(
                    icon: Icon(
                        _obscure ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                onSubmitted: (_) => _unlock(),
              ),
              const SizedBox(height: 18),
              GradientButton(
                label: lang.t('আনলক করুন', 'Unlock'),
                icon: Icons.lock_open,
                loading: _loading,
                onPressed: _loading ? null : _unlock,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
