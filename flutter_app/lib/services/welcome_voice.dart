import 'package:audioplayers/audioplayers.dart';

/// Bundled welcome voice (assets/audio/welcome-voice.mp3) played during
/// the registration entrance animation. Embedded in the app — no phone
/// TTS involved. Best-effort, tap animation or leave screen to stop,
/// never blocks the form.
class WelcomeVoice {
  WelcomeVoice._();
  static final WelcomeVoice instance = WelcomeVoice._();

  final AudioPlayer _player = AudioPlayer();
  bool _started = false;

  Future<void> speakWelcome() => _play('audio/welcome-voice.mp3');

  Future<void> speakLogin() => _play('audio/login-voice.mp3');

  Future<void> _play(String asset) async {
    if (_started) return;
    _started = true;
    try {
      await _player.play(AssetSource(asset));
    } catch (_) {}
  }

  Future<void> stop() async {
    _started = false;
    try {
      await _player.stop();
    } catch (_) {}
  }
}
