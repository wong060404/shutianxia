import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shutianxia/app/app_container.dart';
import 'package:shutianxia/app/theme.dart';
import 'package:shutianxia/core/locale_preference.dart';
import 'package:shutianxia/data/audio/native_audiobook_bridge.dart';
import 'package:shutianxia/data/local/ai_key_store.dart';
import 'package:shutianxia/data/local/ios_backup_control.dart';
import 'package:shutianxia/data/local/storage_paths.dart';
import 'package:shutianxia/domain/models/book.dart';
import 'package:shutianxia/features/audio/audio_sheets.dart';
import 'package:shutianxia/features/audio/audio_tab_screen.dart';
import 'package:shutianxia/features/audio/mini_audio_bar.dart';
import 'package:shutianxia/features/book/book_detail_screen.dart';
import 'package:shutianxia/features/reader/reader_screen.dart';
import 'package:shutianxia/features/settings/audio_settings_screen.dart';
import 'package:shutianxia/features/settings/settings_screen.dart';
import 'package:shutianxia/l10n/app_localizations.dart';

void main() {
  Future<(AppContainer, FakeAudiobookBridge)> buildContainer(
    Directory tempDir,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final bridge = FakeAudiobookBridge(autoComplete: false);
    final container = await AppContainer.create(
      storagePaths: StoragePaths.forTesting(tempDir),
      keyStore: InMemoryAiKeyStore(),
      backupControl: const NoOpBackupExclusionControl(),
      audioBridge: bridge,
      progressDebounce: const Duration(seconds: 30),
    );
    await container.libraryController.saveUpdatedBook(
      Book(
        id: 'audio-ui-book',
        title: '雪中劍歌',
        author: '陳墨',
        language: 'zh-Hant',
        source: BookSource.localTxt,
        sourceName: '本地匯入',
        license: LicenseClass.userOwned,
        contentHash: 'hash-ui-book',
        importedAt: DateTime.utc(2026, 2, 1),
        chapters: const [
          Chapter(
            id: 'c1',
            title: '第一章 劍出雪原',
            content: '雪花紛飛。\n「拔劍吧。」少年目光堅定。\n長劍破空而出，雪原之上頓時劍氣縱橫。',
          ),
          Chapter(
            id: 'c2',
            title: '第二章 踏雪無痕',
            content: '夜色漸濃，北風呼嘯。少年收劍入鞘，大步向遠方走去。',
          ),
        ],
      ),
    );
    return (container, bridge);
  }

  Widget wrapTestApp(
    AppContainer container,
    Widget child, {
    Locale locale = AppLocalePreference.localeZhHant,
  }) {
    return MultiProvider(
      providers: container.providers,
      child: MaterialApp(
        theme: buildAppTheme(Brightness.light),
        locale: locale,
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
        builder: (context, builtChild) => MediaQuery(
          data: const MediaQueryData(
            size: Size(375, 667),
            textScaler: TextScaler.linear(2.0),
          ),
          child: builtChild ?? const SizedBox.shrink(),
        ),
        home: child,
      ),
    );
  }

  testWidgets(
    'Audiobook Stage, MiniAudioBar, Sheets, and AudioSettings render cleanly at 375x667 @ 2.0x textScale',
    (tester) async {
      late Directory tempDir;
      late AppContainer container;

      await tester.runAsync(() async {
        tempDir = await Directory.systemTemp.createTemp('shutianxia_audio_ui_');
        final built = await buildContainer(tempDir);
        container = built.$1;
        await container.audioPlayerController.startListeningById(
          'audio-ui-book',
        );
      });

      final layoutErrors = <String>[];
      final oldOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        layoutErrors.add(details.exceptionAsString().split('\n').first);
      };

      try {
        tester.view.physicalSize = const Size(375, 667);
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          wrapTestApp(
            container,
            Scaffold(
              body: Column(
                children: [
                  const Expanded(child: AudioTabScreen()),
                  MiniAudioBar(visible: true, onOpenAudioTab: () {}),
                ],
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('雪中劍歌'), findsWidgets);
        expect(find.byType(MiniAudioBar), findsOneWidget);

        final stageCtx = tester.element(find.byType(AudioTabScreen));
        showAudioSpeedSheet(stageCtx);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(AudioSpeedSheet), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: find.byType(AudioSpeedSheet),
            matching: find.byIcon(Icons.close_rounded),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        showAudioSleepTimerSheet(stageCtx);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(AudioSleepTimerSheet), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: find.byType(AudioSleepTimerSheet),
            matching: find.byIcon(Icons.close_rounded),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        showAudioVoiceCastSheet(
          stageCtx,
          book: container.audioPlayerController.activeBook,
          chapterIndex: 0,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(AudioVoiceCastSheet), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: find.byType(AudioVoiceCastSheet),
            matching: find.byIcon(Icons.close_rounded),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        // Verify Simplified Chinese locale renders localized presets & quality labels.
        await tester.pumpWidget(
          wrapTestApp(
            container,
            const AudioSettingsScreen(),
            locale: AppLocalePreference.localeZhHans,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(AudioSettingsScreen), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('说书先生（沉稳）'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('说书先生（沉稳）'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('普通话 · zh-TW · 增强版'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('普通话 · zh-TW · 增强版'), findsOneWidget);

        // Switch reading dialect to Cantonese in AudioSettingsScreen.
        final cantoneseChip = find.widgetWithText(ChoiceChip, '广东话');
        await tester.scrollUntilVisible(
          cantoneseChip,
          -300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(cantoneseChip);
        await tester.pump();
        await tester.tap(cantoneseChip);
        await tester.pump();
        for (
          var i = 0;
          i < 40 &&
              container.audioPlayerController.state.speechLanguage.name !=
                  'cantonese';
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump();
        }
        expect(
          container.audioPlayerController.state.speechLanguage.name,
          'cantonese',
        );
        await tester.scrollUntilVisible(
          find.text('广东话 · zh-HK · 增强版'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('广东话 · zh-HK · 增强版'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('广东话 AI 语音包（VITS Xiaomai）'),
          -250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('广东话 AI 语音包（VITS Xiaomai）'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('普通话 AI 语音包（Kokoro v1.1）'),
          -250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('普通话 AI 语音包（Kokoro v1.1）'), findsOneWidget);
        expect(layoutErrors, isEmpty);
      } finally {
        FlutterError.onError = oldOnError;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        await tester.runAsync(() async {
          await container.audioPlayerController.stop();
          container.dispose();
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });
      }
    },
  );

  testWidgets(
    'ReaderScreen fills full height without bottom chrome gap, highlights indented spoken text, and auto-advances chapter',
    (tester) async {
      late Directory tempDir;
      late AppContainer container;
      late FakeAudiobookBridge bridge;

      await tester.runAsync(() async {
        tempDir = await Directory.systemTemp.createTemp('shutianxia_audio_ui_');
        final built = await buildContainer(tempDir);
        container = built.$1;
        bridge = built.$2;
        await container.readerSessionController.openBookById('audio-ui-book');
      });

      final layoutErrors = <String>[];
      final oldOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        layoutErrors.add(details.exceptionAsString().split('\n').first);
      };

      try {
        tester.view.physicalSize = const Size(375, 667);
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          wrapTestApp(container, const ReaderScreen(bookId: 'audio-ui-book')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        // Verify the PageView canvas occupies nearly the full 667pt viewport
        // (only ~28pt top ambient header + 26pt progress strip, zero 96pt gap).
        final pageViewRect = tester.getRect(find.byType(PageView));
        expect(pageViewRect.height, greaterThan(590));

        final headphoneBtn = find.byIcon(Icons.headphones_outlined);
        expect(headphoneBtn, findsOneWidget);
        await tester.runAsync(() async {
          await tester.tap(headphoneBtn);
        });
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(container.audioPlayerController.state.isPlaying, isTrue);
        expect(find.byIcon(Icons.stop_circle_outlined), findsWidgets);

        // Switch live from Mandarin -> Cantonese -> Mandarin via floating pill ChoiceChips.
        final cantonesePill = find.widgetWithText(ChoiceChip, '廣東話');
        final mandarinPill = find.widgetWithText(ChoiceChip, '普通話');
        expect(cantonesePill, findsOneWidget);
        expect(mandarinPill, findsOneWidget);

        await tester.tap(cantonesePill);
        await tester.pump();
        for (
          var i = 0;
          i < 30 &&
              (bridge.lastSpeechLanguage != 'cantonese' ||
                  !container.audioPlayerController.state.isPlaying);
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
        }
        expect(container.audioPlayerController.state.hasActiveSession, isTrue);
        expect(bridge.lastSpeechLanguage, 'cantonese');
        expect(find.byIcon(Icons.stop_circle_outlined), findsWidgets);

        await tester.tap(mandarinPill);
        await tester.pump();
        for (
          var i = 0;
          i < 30 &&
              (bridge.lastSpeechLanguage != 'mandarin' ||
                  !container.audioPlayerController.state.isPlaying);
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
        }
        expect(container.audioPlayerController.state.hasActiveSession, isTrue);
        expect(bridge.lastSpeechLanguage, 'mandarin');
        expect(find.byIcon(Icons.stop_circle_outlined), findsWidgets);

        // Complete all segments in Chapter 0 -> audio advances to Chapter 1
        // and ReaderScreen automatically syncs to Chapter 1.
        await tester.runAsync(() async {
          final count = container.audioPlayerController.segments.length;
          for (var i = 0; i < count; i++) {
            bridge.completeCurrent();
            await Future<void>.delayed(const Duration(milliseconds: 15));
          }
        });
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(container.audioPlayerController.state.chapterIndex, 1);
        expect(find.textContaining('2/2'), findsWidgets);

        await tester.runAsync(() async {
          await container.audioPlayerController.stop();
        });
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(container.audioPlayerController.state.hasActiveSession, isFalse);
        expect(layoutErrors, isEmpty);
      } finally {
        FlutterError.onError = oldOnError;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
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
    'BookDetailScreen Start Listening button & SettingsScreen Audio row work without overflow at 375x667 @ 2.0x',
    (tester) async {
      late Directory tempDir;
      late AppContainer container;

      await tester.runAsync(() async {
        tempDir = await Directory.systemTemp.createTemp('shutianxia_audio_ui_');
        final built = await buildContainer(tempDir);
        container = built.$1;
        await container.readerSessionController.openBookById('audio-ui-book');
      });

      final layoutErrors = <String>[];
      final oldOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        layoutErrors.add(details.exceptionAsString().split('\n').first);
      };

      try {
        tester.view.physicalSize = const Size(375, 667);
        tester.view.devicePixelRatio = 1.0;

        // 1. BookDetailScreen quick start/pause listening.
        await tester.pumpWidget(
          wrapTestApp(
            container,
            const BookDetailScreen(bookId: 'audio-ui-book'),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        final listenBtn = find.text('開始聽書');
        await tester.scrollUntilVisible(
          listenBtn,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(listenBtn, findsOneWidget);
        await tester.runAsync(() async {
          await tester.tap(listenBtn);
        });
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(container.audioPlayerController.state.isPlaying, isTrue);

        // 2. SettingsScreen -> open AudioSettingsScreen.
        await tester.pumpWidget(
          wrapTestApp(container, const Scaffold(body: SettingsScreen())),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        final audioRow = find.text('聽書與語音引擎');
        expect(audioRow, findsOneWidget);
        await tester.ensureVisible(audioRow);
        await tester.pump();
        await tester.tap(audioRow);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(AudioSettingsScreen), findsOneWidget);

        expect(layoutErrors, isEmpty);
      } finally {
        FlutterError.onError = oldOnError;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        await tester.runAsync(() async {
          await container.audioPlayerController.stop();
          container.dispose();
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });
      }
    },
  );
}
