import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shutianxia/app/theme.dart';
import 'package:shutianxia/data/local/ai_key_store.dart';
import 'package:shutianxia/data/local/custom_font_store.dart';
import 'package:shutianxia/data/local/storage_paths.dart';
import 'package:shutianxia/domain/models/app_settings.dart';
import 'package:shutianxia/state/settings_controller.dart';

void main() {
  group('Reader fonts (7 built-in presets + custom local font import)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('stx_fonts_test_');
      SharedPreferences.setMockInitialValues({});
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'resolves distinct CJK font stacks for all 7 built-in ReaderFont presets',
      () {
        final palette = readerPaletteFor(ReaderTheme.paper);
        for (final font in ReaderFont.values) {
          final parsed = ReaderFont.fromName(font.name);
          expect(parsed, font);
          final style = readerTextStyleFor(
            AppSettings(readerFont: font),
            palette,
          );
          if (font == ReaderFont.system) {
            expect(style.fontFamily, isNull);
          } else {
            expect(style.fontFamily, isNotNull);
            expect(style.fontFamilyFallback, isNotEmpty);
          }
        }
        // Serif must explicitly resolve to a CJK Song/Ming family (not generic 'serif').
        final serifStyle = readerTextStyleFor(
          const AppSettings(readerFont: ReaderFont.serif),
          palette,
        );
        expect(serifStyle.fontFamily, 'Songti TC');
        expect(serifStyle.fontFamilyFallback, contains('Hiragino Mincho ProN'));
      },
    );

    test('imports custom .ttf font, registers via FontLoader, persists across restart, switches to built-in, and deletes cleanly', () async {
      final paths = StoragePaths.forTesting(tempDir);
      final store = CustomFontStore(paths: paths);
      final registered = <String>[];

      Future<void> fakeRegistrar(String family, Uint8List bytes) async {
        registered.add(family);
      }

      final prefs = await SharedPreferences.getInstance();
      final controller = SettingsController(
        preferences: prefs,
        keyStore: InMemoryAiKeyStore(),
        customFontStore: store,
        fontRegistrar: fakeRegistrar,
      );
      await controller.initialize();

      // Reject unsupported file extension.
      final bad = await controller.importCustomFont(
        fileName: 'notes.txt',
        bytes: Uint8List.fromList([1, 2, 3, 4]),
      );
      expect(bad, isNull);
      expect(controller.error, contains('.ttf'));

      // Import valid custom font -> persists, registers, and activates immediately.
      final imported = await controller.importCustomFont(
        fileName: 'LXGW-WenKai-Regular.ttf',
        bytes: Uint8List.fromList(List<int>.filled(64, 42)),
      );
      expect(imported, isNotNull);
      expect(imported!.displayName, 'LXGW WenKai Regular');
      expect(controller.customFonts.length, 1);
      expect(controller.settings.customFontFamily, imported.familyName);
      expect(registered, contains(imported.familyName));

      // Reader style uses custom font family when active.
      final customStyle = readerTextStyleFor(
        controller.settings,
        readerPaletteFor(ReaderTheme.paper),
      );
      expect(customStyle.fontFamily, imported.familyName);

      // Cold restart reloads custom font manifest, re-registers family, and restores selection.
      final registeredOnRestart = <String>[];
      final restarted = SettingsController(
        preferences: prefs,
        keyStore: InMemoryAiKeyStore(),
        customFontStore: store,
        fontRegistrar: (family, _) async => registeredOnRestart.add(family),
      );
      await restarted.initialize();
      expect(restarted.customFonts.length, 1);
      expect(restarted.settings.customFontFamily, imported.familyName);
      expect(registeredOnRestart, contains(imported.familyName));

      // Selecting a built-in font clears active custom font cleanly.
      await restarted.updateReaderSettings(readerFont: ReaderFont.kai);
      expect(restarted.settings.readerFont, ReaderFont.kai);
      expect(restarted.settings.customFontFamily, isNull);

      // Re-select custom font and then delete it -> falls back to built-in kai.
      await restarted.updateReaderSettings(
        customFontFamily: imported.familyName,
      );
      expect(restarted.settings.customFontFamily, imported.familyName);
      await restarted.deleteCustomFont(imported.id);
      expect(restarted.customFonts, isEmpty);
      expect(restarted.settings.customFontFamily, isNull);
      expect(restarted.settings.readerFont, ReaderFont.kai);
    });
  });
}
