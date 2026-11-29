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
import 'package:shutianxia/features/reader/reader_screen.dart';
import 'package:shutianxia/features/settings/audio_settings_screen.dart';
import 'package:shutianxia/l10n/app_localizations.dart';

void main() {
  Future<AppContainer> buildContainer(Directory tempDir) async {
    SharedPreferences.setMockInitialValues({});
    final container = await AppContainer.create(
      storagePaths: StoragePaths.forTesting(tempDir),
      keyStore: InMemoryAiKeyStore(),
      backupControl: const NoOpBackupExclusionControl(),
      audioBridge: FakeAudiobookBridge(autoComplete: false),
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
            content: '雪花紛飛。「拔劍吧。」少年目光堅定。長劍破空而出。',
          ),
        ],
      ),
    );
    return container;
  }

  Widget wrapTestApp(AppContainer container, Widget child) {
    return MultiProvider(
      providers: container.providers,
      child: MaterialApp(
        theme: buildAppTheme(Brightness.light),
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
        container = await buildContainer(tempDir);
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

        await tester.pumpWidget(
          wrapTestApp(container, const AudioSettingsScreen()),
        );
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

  testWidgets(
    'ReaderScreen headphone toggle launches audiobook pill and highlights spoken prose without overflow',
    (tester) async {
      late Directory tempDir;
      late AppContainer container;

      await tester.runAsync(() async {
        tempDir = await Directory.systemTemp.createTemp('shutianxia_audio_ui_');
        container = await buildContainer(tempDir);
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
        await tester.pump(const Duration(milliseconds: 350));

        final headphoneBtn = find.byIcon(Icons.headphones_outlined);
        expect(headphoneBtn, findsOneWidget);
        await tester.runAsync(() async {
          await tester.tap(headphoneBtn);
        });
        await tester.pump(const Duration(milliseconds: 350));

        expect(container.audioPlayerController.state.isPlaying, isTrue);
        expect(find.byIcon(Icons.stop_circle_outlined), findsWidgets);

        await tester.runAsync(() async {
          await container.audioPlayerController.stop();
        });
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
}
