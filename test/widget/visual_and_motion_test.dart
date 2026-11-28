import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shutianxia/app/app_container.dart';
import 'package:shutianxia/app/design_tokens.dart';
import 'package:shutianxia/app/theme.dart';
import 'package:shutianxia/app/widgets/book_cover.dart';
import 'package:shutianxia/app/widgets/editorial_art.dart';
import 'package:shutianxia/app/widgets/motion.dart';
import 'package:shutianxia/core/locale_preference.dart';
import 'package:shutianxia/data/local/ai_key_store.dart';
import 'package:shutianxia/data/local/ios_backup_control.dart';
import 'package:shutianxia/data/local/storage_paths.dart';
import 'package:shutianxia/domain/models/app_settings.dart';
import 'package:shutianxia/domain/models/book.dart';
import 'package:shutianxia/features/onboarding/onboarding_screen.dart';
import 'package:shutianxia/features/reader/reader_screen.dart';
import 'package:shutianxia/l10n/app_localizations.dart';

double _contrastRatio(Color a, Color b) {
  final l1 = a.computeLuminance();
  final l2 = b.computeLuminance();
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

Widget _localizedShell({
  required Widget home,
  ThemeData? theme,
  bool disableAnimations = false,
  List<SingleChildWidget>? providers,
}) {
  Widget app = MaterialApp(
    theme: theme ?? buildAppTheme(Brightness.light),
    locale: AppLocalePreference.localeZhHant,
    supportedLocales: const [
      AppLocalePreference.localeZhHant,
      AppLocalePreference.localeZhHans,
    ],
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    home: home,
  );
  if (disableAnimations) {
    app = MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: app,
    );
  }
  if (providers != null) {
    app = MultiProvider(providers: providers, child: app);
  }
  return app;
}

void main() {
  group('DesignTokens & WCAG accessibility contrast', () {
    test('clothPaletteForKey is deterministic across repeated calls', () {
      final p1 = DesignTokens.clothPaletteForKey('pg:23962');
      final p2 = DesignTokens.clothPaletteForKey('pg:23962');
      expect(p1.cover, p2.cover);
      expect(p1.spine, p2.spine);
      expect(p1.trim, p2.trim);

      // Multiple distinct keys exercise multiple cloth palettes.
      final seenCovers = {
        for (var i = 0; i < 30; i++)
          DesignTokens.clothPaletteForKey('book-$i').cover,
      };
      expect(seenCovers.length, greaterThanOrEqualTo(4));
    });

    test(
      'all three ReaderPalettes exceed WCAG AAA (7:1) body text contrast',
      () {
        for (final mode in ReaderTheme.values) {
          final palette = readerPaletteFor(mode);
          expect(
            _contrastRatio(palette.text, palette.background),
            greaterThanOrEqualTo(7.0),
            reason: '${mode.name} primary body text must be >= 7:1',
          );
          expect(
            _contrastRatio(palette.secondaryText, palette.background),
            greaterThanOrEqualTo(4.5),
            reason: '${mode.name} secondary text must be >= 4.5:1',
          );
        }
      },
    );

    test('Light (宣紙) and Dark (松煙) themes maintain WCAG AA contrast', () {
      for (final brightness in Brightness.values) {
        final scheme = buildAppTheme(brightness).colorScheme;
        expect(
          _contrastRatio(scheme.onSurface, scheme.surface),
          greaterThanOrEqualTo(7.0),
        );
        expect(
          _contrastRatio(scheme.onPrimary, scheme.primary),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(
            scheme.onSecondaryContainer,
            scheme.secondaryContainer,
          ),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(scheme.onTertiaryContainer, scheme.tertiaryContainer),
          greaterThanOrEqualTo(4.5),
        );
      }
    });
  });

  group('Editorial art & motion widgets', () {
    testWidgets(
      'BrandEmblem, BookCover, AudiobookWaveArt, and motion cards render cleanly in Light & Dark themes',
      (tester) async {
        for (final brightness in Brightness.values) {
          await tester.pumpWidget(
            _localizedShell(
              theme: buildAppTheme(brightness),
              home: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      const BrandEmblem(size: 120),
                      const SizedBox(height: 12),
                      StaggeredEntrance(
                        index: 0,
                        child: PressScaleCard(
                          onTap: () {},
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              BookCover(
                                bookKey: 'light-dark-1',
                                title: '紅樓夢',
                                width: 64,
                                height: 92,
                              ),
                              SizedBox(width: 12),
                              BookCover(
                                bookKey: 'light-dark-2',
                                title: '三國演義',
                                author: '羅貫中',
                                width: 104,
                                height: 148,
                                heroTag: 'test-hero-2',
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const AudiobookWaveArt(height: 64),
                      const VermilionSealDot(size: 10),
                    ],
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byType(BrandEmblem), findsOneWidget);
          expect(find.byType(BookCover), findsNWidgets(2));
          expect(find.byType(AudiobookWaveArt), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets('respects Reduce Motion (disableAnimations: true)', (
      tester,
    ) async {
      await tester.pumpWidget(
        _localizedShell(
          disableAnimations: true,
          home: Scaffold(
            body: StaggeredEntrance(
              index: 2,
              child: PressScaleCard(
                onTap: () {},
                child: const AudiobookWaveArt(height: 60),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AudiobookWaveArt), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Onboarding & immersive Reader interactions', () {
    testWidgets(
      'Onboarding transitions across all three editorial slides with matching artwork',
      (tester) async {
        late Directory tempDir;
        late AppContainer container;
        await tester.runAsync(() async {
          SharedPreferences.setMockInitialValues({});
          tempDir = await Directory.systemTemp.createTemp('shutianxia_onb_');
          container = await AppContainer.create(
            storagePaths: StoragePaths.forTesting(tempDir),
            backupControl: const NoOpBackupExclusionControl(),
            keyStore: InMemoryAiKeyStore(),
          );
        });

        try {
          await tester.pumpWidget(
            _localizedShell(
              providers: container.providers,
              home: const OnboardingScreen(),
            ),
          );
          await tester.pumpAndSettle();

          // Slide 1: EditorialIllustration
          expect(find.byType(EditorialIllustration), findsOneWidget);
          expect(find.text('下一步'), findsOneWidget);

          // Slide 2: Stacked classic BookCover trio
          await tester.tap(find.text('下一步'));
          await tester.pumpAndSettle();
          expect(find.byType(BookCover), findsNWidgets(3));
          expect(find.text('紅樓夢'), findsOneWidget);

          // Slide 3: BrandEmblem + AudiobookWaveArt + CTA switches to "開始使用"
          await tester.tap(find.text('下一步'));
          await tester.pumpAndSettle();
          expect(find.byType(AudiobookWaveArt), findsOneWidget);
          expect(find.text('開始使用'), findsOneWidget);
        } finally {
          await tester.runAsync(() async {
            container.dispose();
            if (await tempDir.exists()) {
              await tempDir.delete(recursive: true);
            }
          });
        }
      },
    );

    testWidgets(
      'ReaderScreen toggles immersive auto-hiding chrome on center tap and turns page on right-edge tap',
      (tester) async {
        late Directory tempDir;
        late AppContainer container;
        late Book book;

        await tester.runAsync(() async {
          SharedPreferences.setMockInitialValues({});
          tempDir = await Directory.systemTemp.createTemp('shutianxia_imm_');
          container = await AppContainer.create(
            storagePaths: StoragePaths.forTesting(tempDir),
            backupControl: const NoOpBackupExclusionControl(),
            keyStore: InMemoryAiKeyStore(),
            progressDebounce: const Duration(seconds: 30),
          );

          final body = List<String>.generate(
            35,
            (i) => '段落${i + 1}：落霞與孤鶩齊飛，秋水共長天一色。漁舟唱晚，響窮彭蠡之濱。',
          ).join('\n\n');
          final outcome = await container.libraryController.importLocalBytes(
            bytes: Uint8List.fromList(utf8.encode('第一回 滕王閣序\n$body')),
            fileName: '滕王閣序.txt',
            attested: true,
          );
          expect(outcome.isSuccess, isTrue);
          book = outcome.importedBook!;
          await container.readerSessionController.openBookById(book.id);
        });

        try {
          await tester.pumpWidget(
            _localizedShell(
              providers: container.providers,
              home: ReaderScreen(bookId: book.id),
            ),
          );
          await tester.pumpAndSettle();

          List<double> chromeOpacities() => tester
              .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
              .map((w) => w.opacity)
              .toList();

          // Initially visible.
          expect(chromeOpacities(), equals([1.0, 1.0]));

          // Tap center of PageView -> hides chrome smoothly.
          final pageViewRect = tester.getRect(find.byType(PageView));
          await tester.tapAt(pageViewRect.center);
          await tester.pumpAndSettle();
          expect(chromeOpacities(), equals([0.0, 0.0]));

          // Tap center again -> restores chrome.
          await tester.tapAt(pageViewRect.center);
          await tester.pumpAndSettle();
          expect(chromeOpacities(), equals([1.0, 1.0]));

          // Tap right edge (>72% width) -> smoothly advances to page 2.
          expect(find.textContaining('· 1/'), findsOneWidget);
          await tester.tapAt(
            Offset(
              pageViewRect.left + pageViewRect.width * 0.88,
              pageViewRect.center.dy,
            ),
          );
          await tester.pumpAndSettle();
          expect(find.textContaining('· 2/'), findsOneWidget);
        } finally {
          await tester.runAsync(() async {
            container.dispose();
            if (await tempDir.exists()) {
              await tempDir.delete(recursive: true);
            }
          });
        }
      },
    );
  });
}
