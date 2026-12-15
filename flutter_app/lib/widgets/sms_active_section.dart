import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../theme/app_theme.dart';

/// SMS Active section for Settings.
///
/// Simple English UI matching the rest of CART3R: a glass card on the
/// navy theme with an animated RGB border. The user enters a Telegram
/// bot token and chat ID, taps Verify to see the bot username, and only
/// then can tap Active. Once saved, the token, chat ID, username and
/// ON/OFF state stay on the phone (secure storage), so they survive
/// offline use and phone restarts without being entered again.
class SmsActiveSection extends StatefulWidget {
  const SmsActiveSection({super.key});

  @override
  State<SmsActiveSection> createState() => _SmsActiveSectionState();
}

class _SmsActiveSectionState extends State<SmsActiveSection>
    with SingleTickerProviderStateMixin {
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  static const String _tokenKey = 'sms_active_bot_token';
  static const String _chatIdKey = 'sms_active_chat_id';
  static const String _usernameKey = 'sms_active_bot_username';
  static const String _activeKey = 'sms_active_is_active';
  static const String _onKey = 'sms_active_is_on';

  final TextEditingController _tokenController = TextEditingController();
  final TextEditingController _chatIdController = TextEditingController();
  late final AnimationController _rgbController;

  bool _loading = true;
  bool _verifying = false;
  bool _saving = false;
  bool _testing = false;
  bool _testConfirmed = false;
  bool _isActive = false;
  bool _isOn = true;
  String? _botUsername;
  String? _verifiedToken;
  String? _verifiedChatId;
  String? _botPhotoUrl;

  bool get _canActivate =>
      !_isActive &&
      !_verifying &&
      !_saving &&
      _botUsername != null &&
      _testConfirmed &&
      _verifiedToken == _tokenController.text.trim() &&
      _verifiedChatId == _chatIdController.text.trim();

  @override
  void initState() {
    super.initState();
    _rgbController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
    _tokenController.addListener(_onInputChanged);
    _chatIdController.addListener(_onInputChanged);
    _loadSaved();
  }

  @override
  void dispose() {
    _rgbController.dispose();
    _tokenController.dispose();
    _chatIdController.dispose();
    super.dispose();
  }

  void _onInputChanged() {
    if (!_isActive && mounted) {
      setState(() {
        if (_verifiedToken != _tokenController.text.trim() ||
            _verifiedChatId != _chatIdController.text.trim()) {
          _testConfirmed = false;
        }
      });
    }
  }

  Future<void> _loadSaved() async {
    try {
      final token = await _storage.read(key: _tokenKey);
      final chatId = await _storage.read(key: _chatIdKey);
      final username = await _storage.read(key: _usernameKey);
      final active = await _storage.read(key: _activeKey);
      final on = await _storage.read(key: _onKey);
      if (!mounted) return;
      _tokenController.text = token ?? '';
      _chatIdController.text = chatId ?? '';
      setState(() {
        _botUsername = (username == null || username.isEmpty) ? null : username;
        _isActive = active == 'true';
        _isOn = on != 'false';
        if (_isActive) {
          _verifiedToken = _tokenController.text.trim();
          _verifiedChatId = _chatIdController.text.trim();
          _testConfirmed = true;
        }
        _loading = false;
      });
      if (_isActive && (token ?? '').isNotEmpty) {
        _loadBotPhoto(token!.trim());
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }


  Future<void> _loadBotPhoto(String token) async {
    try {
      final meResponse = await http
          .get(Uri.parse('https://api.telegram.org/bot$token/getMe'))
          .timeout(const Duration(seconds: 20));
      final me = jsonDecode(meResponse.body) as Map<String, dynamic>;
      final botId = (me['result'] as Map<String, dynamic>?)?['id'];
      if (botId == null) return;
      final photosResponse = await http
          .get(Uri.parse(
              'https://api.telegram.org/bot$token/getUserProfilePhotos?user_id=$botId&limit=1'))
          .timeout(const Duration(seconds: 20));
      final photos = jsonDecode(photosResponse.body) as Map<String, dynamic>;
      final photoList =
          (photos['result'] as Map<String, dynamic>?)?['photos'] as List?;
      if (photoList == null || photoList.isEmpty) return;
      final sizes = photoList.first as List;
      if (sizes.isEmpty) return;
      final fileId = (sizes.last as Map<String, dynamic>)['file_id'];
      final fileResponse = await http
          .get(Uri.parse(
              'https://api.telegram.org/bot$token/getFile?file_id=$fileId'))
          .timeout(const Duration(seconds: 20));
      final file = jsonDecode(fileResponse.body) as Map<String, dynamic>;
      final filePath =
          (file['result'] as Map<String, dynamic>?)?['file_path']?.toString();
      if (filePath == null || filePath.isEmpty || !mounted) return;
      setState(() {
        _botPhotoUrl = 'https://api.telegram.org/file/bot$token/$filePath';
      });
    } catch (_) {
      // Photo is only a visual check; username verification still works.
    }
  }

  Future<void> _verify() async {
    final token = _tokenController.text.trim();
    final chatId = _chatIdController.text.trim();
    if (token.isEmpty || chatId.isEmpty) {
      _showMessage('Enter Bot Token and Chat ID');
      return;
    }

    setState(() => _verifying = true);
    try {
      final meResponse = await http
          .get(Uri.parse('https://api.telegram.org/bot$token/getMe'))
          .timeout(const Duration(seconds: 20));
      final me = jsonDecode(meResponse.body) as Map<String, dynamic>;
      if (meResponse.statusCode != 200 || me['ok'] != true) {
        throw Exception('Invalid Bot Token');
      }
      final result = me['result'] as Map<String, dynamic>? ?? {};
      final username = result['username']?.toString() ?? '';
      if (username.isEmpty) throw Exception('Bot username not found');

      // Also prove the Chat ID works by sending a short test message.
      final sendResponse = await http
          .post(
            Uri.parse('https://api.telegram.org/bot$token/sendMessage'),
            body: {
              'chat_id': chatId,
              'text': 'CART3R SMS Active: test successful.',
            },
          )
          .timeout(const Duration(seconds: 20));
      final sent = jsonDecode(sendResponse.body) as Map<String, dynamic>;
      if (sendResponse.statusCode != 200 || sent['ok'] != true) {
        throw Exception('Invalid Chat ID');
      }

      if (!mounted) return;
      setState(() {
        _botUsername = username;
        _verifiedToken = token;
        _verifiedChatId = chatId;
        _testConfirmed = false;
        _verifying = false;
      });
      _loadBotPhoto(token);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _botUsername = null;
        _verifiedToken = null;
        _verifiedChatId = null;
        _botPhotoUrl = null;
        _verifying = false;
      });
      _showMessage(e.toString().replaceFirst('Exception: ', ''));
    }
  }


  Future<void> _sendTest() async {
    final token = _verifiedToken ?? _tokenController.text.trim();
    final chatId = _verifiedChatId ?? _chatIdController.text.trim();
    if (_botUsername == null || token.isEmpty || chatId.isEmpty) {
      _showMessage('Tap Verify first and check the bot photo and username');
      return;
    }
    setState(() => _testing = true);
    try {
      final response = await http
          .post(
            Uri.parse('https://api.telegram.org/bot$token/sendMessage'),
            body: {
              'chat_id': chatId,
              'text':
                  'CART3R SMS Active test: this message reached your own Telegram bot (@$_botUsername). If you received it here, your bot is correct.',
            },
          )
          .timeout(const Duration(seconds: 20));
      final sent = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode != 200 || sent['ok'] != true) {
        throw Exception('Test failed. Check Bot Token and Chat ID.');
      }
      if (!mounted) return;
      setState(() {
        _testing = false;
        _testConfirmed = true;
      });
      _showMessage('Test sent. Check your Telegram bot, then tap Active.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _testing = false);
      _showMessage(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _activate() async {
    if (!_canActivate) {
      _showMessage('Verify, check photo and username, then tap Test SMS');
      return;
    }
    setState(() => _saving = true);
    try {
      await _storage.write(key: _tokenKey, value: _verifiedToken);
      await _storage.write(key: _chatIdKey, value: _verifiedChatId);
      await _storage.write(key: _usernameKey, value: _botUsername);
      await _storage.write(key: _activeKey, value: 'true');
      await _storage.write(key: _onKey, value: 'true');
      if (!mounted) return;
      setState(() {
        _isActive = true;
        _isOn = true;
        _saving = false;
      });
      _showMessage('SMS Active saved');
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showMessage('Could not save. Please try again.');
    }
  }

  Future<void> _setOn(bool on) async {
    setState(() => _isOn = on);
    try {
      await _storage.write(key: _onKey, value: on.toString());
    } catch (_) {
      // The switch still reflects the choice for this session.
    }
  }

  Future<void> _remove() async {
    try {
      await _storage.delete(key: _tokenKey);
      await _storage.delete(key: _chatIdKey);
      await _storage.delete(key: _usernameKey);
      await _storage.delete(key: _activeKey);
      await _storage.delete(key: _onKey);
    } catch (_) {
      // Clear the UI either way so a new bot can be connected.
    }
    if (!mounted) return;
    _tokenController.clear();
    _chatIdController.clear();
    setState(() {
      _isActive = false;
      _isOn = true;
      _botUsername = null;
      _verifiedToken = null;
      _verifiedChatId = null;
      _botPhotoUrl = null;
      _testConfirmed = false;
    });
  }

  InputDecoration _decoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: AppColors.textMuted),
      filled: true,
      fillColor: Colors.white.withOpacity(0.07),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.white.withOpacity(0.16)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.white.withOpacity(0.16)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppColors.purple),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.white.withOpacity(0.10)),
      ),
    );
  }

  Widget _label(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.textMuted,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return AnimatedBuilder(
      animation: _rgbController,
      builder: (context, child) {
        final hue = _rgbController.value * 360;
        final colors = List<Color>.generate(
          7,
          (i) => HSVColor.fromAHSV(1, (hue + i * 60) % 360, 0.85, 1).toColor(),
        );
        return Container(
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: colors),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: colors.first.withOpacity(0.35),
                blurRadius: 22,
                spreadRadius: 1,
              ),
            ],
          ),
          child: child,
        );
      },
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.navyCard.withOpacity(0.96),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'SMS Active',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            const Text(
              'Create your own bot with @BotFather. Never use a Bot Token or Chat ID given by anyone else, including an admin. Check the bot photo and username after Verify, confirm the Test SMS in your own bot, and activate only if it is your own bot. CART3R task, balance, withdrawal and announcement alerts will be sent to your own bot.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted, fontSize: 12.5, height: 1.45),
            ),
            const SizedBox(height: 18),
            _label('Bot Token'),
            TextField(
              controller: _tokenController,
              enabled: !_isActive,
              obscureText: true,
              style: const TextStyle(color: Colors.white),
              decoration: _decoration('Enter Bot Token'),
            ),
            const SizedBox(height: 14),
            _label('Chat ID'),
            TextField(
              controller: _chatIdController,
              enabled: !_isActive,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: Colors.white),
              decoration: _decoration('Enter Chat ID'),
            ),
            if (_botUsername != null) ...[
              const SizedBox(height: 16),
              Center(
                child: CircleAvatar(
                  radius: 36,
                  backgroundColor: AppColors.purple,
                  backgroundImage: _botPhotoUrl == null
                      ? null
                      : NetworkImage(_botPhotoUrl!),
                  child: _botPhotoUrl == null
                      ? const Icon(Icons.smart_toy_outlined,
                          color: Colors.white, size: 34)
                      : null,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '@$_botUsername',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.green,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _isActive
                    ? (_isOn ? 'Active' : 'Saved · OFF')
                    : 'Check the bot photo and username carefully.\nActivate only if this is your own bot.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12.5,
                ),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: OutlinedButton(
                      onPressed: (_isActive || _verifying) ? null : _verify,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.purpleBright,
                        side: BorderSide(color: AppColors.purple),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      child: _verifying
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text(
                              'Verify',
                              style: TextStyle(fontWeight: FontWeight.w900),
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: (_canActivate || _isActive)
                            ? AppColors.primaryGradient
                            : null,
                        color: (_canActivate || _isActive)
                            ? null
                            : Colors.white.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: ElevatedButton(
                        onPressed: _canActivate ? _activate : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          disabledBackgroundColor: Colors.transparent,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                        ),
                        child: _saving
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(
                                _isActive ? 'Active ✓' : 'Active',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 52,
              child: OutlinedButton.icon(
                onPressed: (_botUsername == null || _testing) ? null : _sendTest,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.green,
                  side: const BorderSide(color: AppColors.green),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                icon: _testing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(_testConfirmed
                        ? Icons.check_circle_outline
                        : Icons.send_outlined),
                label: Text(
                  _testConfirmed ? 'Test SMS Sent ✓' : 'Test SMS',
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Tap Test SMS and confirm the test message arrives in your own Telegram bot before tapping Active.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted, fontSize: 12.5, height: 1.45),
            ),
            if (_isActive)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton(
                    onPressed: () => _setOn(!_isOn),
                    child: Text(_isOn ? 'Turn OFF' : 'Turn ON'),
                  ),
                  TextButton(
                    onPressed: _remove,
                    child: const Text(
                      'Remove',
                      style: TextStyle(color: AppColors.danger),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
