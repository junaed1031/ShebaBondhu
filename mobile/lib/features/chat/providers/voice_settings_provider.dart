import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String kVoiceAutoSendPrefsKey = 'voice_auto_send';

final initialVoiceAutoSendProvider = Provider<bool>((ref) => true);

class VoiceAutoSendNotifier extends Notifier<bool> {
  @override
  bool build() => ref.watch(initialVoiceAutoSendProvider);

  Future<void> setEnabled(bool enabled) async {
    if (state == enabled) return;
    state = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(kVoiceAutoSendPrefsKey, enabled);
    } catch (_) {}
  }
}

final voiceAutoSendProvider =
    NotifierProvider<VoiceAutoSendNotifier, bool>(VoiceAutoSendNotifier.new);
