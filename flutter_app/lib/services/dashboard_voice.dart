import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'local_store.dart';

/// Dashboard greeting voice: a different sweet Bengali line each app
/// open, speaking the user's own name via device TTS (female Bengali
/// voice preferred). If TTS/Bengali voice is unavailable on the phone,
/// falls back to the embedded sample greetings. Once per app open,
/// muteable in Settings, never blocks UI.
class DashboardVoice {
  DashboardVoice._();
  static final DashboardVoice instance = DashboardVoice._();

  static const muteKey = 'dashboard_voice_muted';
  static const _countKey = 'dashboard_voice_count';
  static const _greetedKey = 'dashboard_voice_greeted_once';
  bool _playedThisOpen = false;

  static const _lines = [
    'আসসালামু আলাইকুম {name}! আজকের কাজ শুরু করুন, মনোযোগ দিয়ে কাজ করলেই আয় বাড়বে।',
    'স্বাগতম {name}! আপনার জন্য নতুন টাস্ক অপেক্ষা করছে, এখনই শুরু করুন।',
    'হ্যালো {name}! সুন্দর একটি দিন হোক, ধীরে ধীরে কাজ করুন আর আয় করুন।',
    'আসসালামু আলাইকুম {name}! আজও আপনার সাফল্য কামনা করি, কাজে মন দিন।',
  ];

  Future<void> greet({required String name, DateTime? createdAt}) async {
    if (_playedThisOpen) return;
    _playedThisOpen = true;
    try {
      if (await LocalStore.get(muteKey) == '1') return;
      final firstEver = await LocalStore.get(_greetedKey) != '1';
      final isNew = createdAt != null &&
          DateTime.now().difference(createdAt).inMinutes < 30;
      final count =
          int.tryParse(await LocalStore.get(_countKey) ?? '0') ?? 0;
      await LocalStore.set(_countKey, '${count + 1}');
      await LocalStore.set(_greetedKey, '1');
      final firstName = name.trim().split(' ').first;
      final line = (firstEver && isNew)
          ? 'Data entry Homework-এ স্বাগতম $firstName! মনোযোগ দিয়ে কাজ করুন, টাকা আয় করুন, আর সফল হোন।'
          : _lines[count % _lines.length].replaceAll('{name}', firstName);
      final ok = await _speakTts(line);
      if (!ok) {
        // Embedded generic greeting (sample voice) as fallback.
        final asset = 'audio/dashboard-voice-${(count % 3) + 1}.mp3';
        await AudioPlayer().play(AssetSource(asset));
      }
    } catch (_) {}
  }

  Future<bool> _speakTts(String line) async {
    try {
      final tts = FlutterTts();
      final langOk = await tts.isLanguageAvailable('bn-BD');
      if (langOk != true) return false;
      await tts.setLanguage('bn-BD');
      final voices = await tts.getVoices;
      if (voices is List) {
        for (final v in voices) {
          if (v is Map) {
            final locale = (v['locale'] ?? '').toString().toLowerCase();
            final vname = (v['name'] ?? '').toString().toLowerCase();
            if (locale.startsWith('bn') &&
                (vname.contains('female') || vname.contains('-f'))) {
              await tts.setVoice({
                'name': v['name'].toString(),
                'locale': v['locale'].toString(),
              });
              break;
            }
          }
        }
      }
      await tts.setSpeechRate(0.48);
      await tts.setPitch(1.15);
      final result = await tts.speak(line);
      return result == 1;
    } catch (_) {
      return false;
    }
  }
}
