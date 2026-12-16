import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

/// Looping call tones (bundled synthesized assets, no network):
/// * [startRingtone] — incoming call: chime loop + gentle haptic
///   pulses (HapticFeedback needs no VIBRATE permission).
/// * [startRingback] — outgoing call: classic ring-back tone, softer.
///
/// Every start/stop is idempotent and failure-proof: a phone that
/// cannot play audio still shows the call screen. Owners MUST call
/// [stop] on accept / decline / timeout / dispose.
class CallTones {
  CallTones._();

  static final CallTones instance = CallTones._();

  AudioPlayer? _player;
  Timer? _haptics;
  String? _playing;

  Future<void> startRingtone() =>
      _start('audio/ringtone.wav', 0.9, haptics: true);

  Future<void> startRingback() =>
      _start('audio/ringback.wav', 0.55, haptics: false);

  Future<void> _start(String asset, double volume,
      {required bool haptics}) async {
    if (_playing == asset) return;
    await stop();
    _playing = asset;
    try {
      final player = AudioPlayer();
      _player = player;
      await player.setReleaseMode(ReleaseMode.loop);
      await player.setVolume(volume);
      await player.play(AssetSource(asset));
    } catch (_) {
      // No audio route: the screen + haptics still announce the call.
    }
    if (haptics) {
      // A short double-pulse each ring cycle, permission-free.
      void pulse() {
        HapticFeedback.heavyImpact();
        Future<void>.delayed(const Duration(milliseconds: 220),
            () => HapticFeedback.heavyImpact());
      }

      pulse();
      _haptics = Timer.periodic(const Duration(milliseconds: 2050), (_) {
        if (_playing == asset) pulse();
      });
    }
  }

  Future<void> stop() async {
    _playing = null;
    _haptics?.cancel();
    _haptics = null;
    final player = _player;
    _player = null;
    if (player != null) {
      try {
        await player.stop();
      } catch (_) {}
      try {
        await player.dispose();
      } catch (_) {}
    }
  }
}
