import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/features/chat/providers/voice_input_provider.dart';

void main() {
  group('resolveVoiceLocale & selectSpeechLocaleId (pure locale selection)', () {
    test('returns bn_BD when app language is bn and bn_BD is available', () {
      final selection = resolveVoiceLocale(
        appLanguage: 'bn',
        availableLocaleIds: const ['en_US', 'bn_BD'],
      );

      expect(selection.localeId, 'bn_BD');
      expect(selection.isBanglaUnavailable, isFalse);
      expect(
        selectSpeechLocaleId(
          appLanguage: 'bn',
          availableLocaleIds: const ['en_US', 'bn_BD'],
        ),
        'bn_BD',
      );
    });

    test('matches hyphenated and mixed-case Bangla locale IDs', () {
      final selection = resolveVoiceLocale(
        appLanguage: 'bn-BD',
        availableLocaleIds: const ['en-US', 'bn-bd'],
      );

      expect(selection.localeId, 'bn_BD');
      expect(selection.isBanglaUnavailable, isFalse);
    });

    test('matches language-only bn or bn_ locale entries', () {
      expect(
        resolveVoiceLocale(
          appLanguage: 'bn',
          availableLocaleIds: const ['bn'],
        ),
        const VoiceLocaleSelection(
          localeId: 'bn_BD',
          isBanglaUnavailable: false,
        ),
      );

      expect(
        resolveVoiceLocale(
          appLanguage: 'bn',
          availableLocaleIds: const ['bn_'],
        ),
        const VoiceLocaleSelection(
          localeId: 'bn_BD',
          isBanglaUnavailable: false,
        ),
      );
    });

    test('falls back to en_US and flags unavailable when Bangla is missing',
        () {
      final withOtherLocales = resolveVoiceLocale(
        appLanguage: 'bn',
        availableLocaleIds: const ['en_US', 'hi_IN'],
      );
      expect(withOtherLocales.localeId, 'en_US');
      expect(withOtherLocales.isBanglaUnavailable, isTrue);

      final withEmptyLocales = resolveVoiceLocale(
        appLanguage: 'bn',
        availableLocaleIds: const [],
      );
      expect(withEmptyLocales.localeId, 'en_US');
      expect(withEmptyLocales.isBanglaUnavailable, isTrue);
      expect(
        selectSpeechLocaleId(
          appLanguage: 'bn',
          availableLocaleIds: const [],
        ),
        'en_US',
      );
    });

    test('uses en_US when app language is en even if bn_BD is supported', () {
      final selection = resolveVoiceLocale(
        appLanguage: 'en',
        availableLocaleIds: const ['en_US', 'bn_BD'],
      );

      expect(selection.localeId, 'en_US');
      expect(selection.isBanglaUnavailable, isFalse);
      expect(
        selectSpeechLocaleId(
          appLanguage: 'en',
          availableLocaleIds: const ['en_US', 'bn_BD'],
        ),
        'en_US',
      );
    });

    test('uses en_US when app language is en and device locales list is empty',
        () {
      final selection = resolveVoiceLocale(
        appLanguage: 'en',
        availableLocaleIds: const [],
      );

      expect(selection.localeId, 'en_US');
      expect(selection.isBanglaUnavailable, isFalse);
    });
  });
}
