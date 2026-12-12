import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../theme/app_theme.dart';

class ActivationSection extends StatefulWidget {
  const ActivationSection({super.key});

  @override
  State<ActivationSection> createState() => _ActivationSectionState();
}

class _ActivationSectionState extends State<ActivationSection> {
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  final TextEditingController _tokenController = TextEditingController();
  final TextEditingController _idController = TextEditingController();

  bool _isActive = false;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _storageReadFailed = false;

  @override
  void initState() {
    super.initState();
    _loadSavedData();
  }

  Future<void> _loadSavedData() async {
    try {
      final token = await _storage.read(key: 'activation_token');
      final chatId = await _storage.read(key: 'activation_id');
      final status = await _storage.read(key: 'activation_status');

      if (!mounted) return;

      _tokenController.text = token ?? '';
      _idController.text = chatId ?? '';

      setState(() {
        _isActive = status == 'true';
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _storageReadFailed = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('অ্যাক্টিভেশন তথ্য পড়া যায়নি')),
      );
    }
  }

  Future<void> _activate() async {
    final token = _tokenController.text.trim();
    final chatId = _idController.text.trim();

    if (token.isEmpty || chatId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('টোকেন এবং আইডি পূরণ করুন')),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      await _storage.write(key: 'activation_token', value: token);
      await _storage.write(key: 'activation_id', value: chatId);
      await _storage.write(key: 'activation_status', value: 'true');

      if (!mounted) return;

      setState(() {
        _isActive = true;
        _isSaving = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('এক্টিভেশন সংরক্ষিত হয়েছে')),
      );
    } catch (_) {
      if (!mounted) return;

      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('সংরক্ষণ করা যায়নি')),
      );
    }
  }

  @override
  void dispose() {
    _tokenController.dispose();
    _idController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final accent = _isActive ? AppColors.green : AppColors.electricBlue;
    final isLocked = _isActive || _isSaving || _storageReadFailed;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeInOut,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: AppColors.navyCard,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: accent, width: 1.5),
            boxShadow: [
              BoxShadow(
                color: accent.withOpacity(0.22),
                blurRadius: 24,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _tokenController,
                obscureText: true,
                enabled: !isLocked,
                style: const TextStyle(color: Colors.white),
                decoration: _inputDecoration('টোকেন'),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _idController,
                enabled: !isLocked,
                style: const TextStyle(color: Colors.white),
                decoration: _inputDecoration('আইডি'),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed: isLocked ? null : _activate,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor:
                        _isActive ? AppColors.green : AppColors.textMuted,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _isSaving
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text(
                          'এক্টিভ',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.white70),
      filled: true,
      fillColor: AppColors.navBackground,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.white24),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.white24),
      ),
    );
  }
}
