import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/audio/bundled_g2pw_model_manager.dart';
import '../data/audio/bundled_mandarin_model_manager.dart';
import '../data/audio/cantonese_model_manager.dart';
import '../data/audio/cloud_openai_tts_engine.dart';
import '../data/audio/disk_audio_cache_store.dart';
import '../data/audio/kokoro_model_manager.dart';
import '../data/audio/native_audiobook_bridge.dart';
import '../data/audio/sherpa_kokoro_tts_engine.dart';
import '../data/booksource/book_source_client.dart';
import '../data/booksource/book_source_repository.dart';
import '../data/local/ai_key_store.dart';
import '../data/local/annotation_store.dart';
import '../data/local/custom_font_store.dart';
import '../data/local/ios_backup_control.dart';
import '../data/local/library_store.dart';
import '../data/local/progress_store.dart';
import '../data/local/reading_stats_store.dart';
import '../data/local/storage_paths.dart';
import '../data/remote/ai_client.dart';
import '../data/remote/catalog_registry.dart';
import '../data/remote/gutendex_client.dart';
import '../data/remote/internet_archive_client.dart';
import '../data/remote/web_book_extractor.dart';
import '../data/remote/web_search_client.dart';
import '../data/remote/wikisource_client.dart';
import '../domain/services/audiobook_interfaces.dart';
import '../state/audio_player_controller.dart';
import '../state/book_organize_controller.dart';
import '../state/book_source_controller.dart';
import '../state/library_controller.dart';
import '../state/locale_controller.dart';
import '../state/reader_session_controller.dart';
import '../state/search_controller.dart';
import '../state/settings_controller.dart';

/// Composition root assembling all stores, clients, and MultiProvider
/// controllers for both production bootstrap and isolated testing.
class AppContainer {
  AppContainer({
    required this.localeController,
    required this.settingsController,
    required this.libraryController,
    required this.searchController,
    required this.readerSessionController,
    required this.audioPlayerController,
    required this.bookSourceController,
    required this.bookOrganizeController,
    required this.catalogRegistry,
    this._ownedAiStructurer,
    this._ownedWebBookExtractor,
    this._ownedWebSearchClient,
    this._ownedBookSourceClient,
  });

  final LocaleController localeController;
  final SettingsController settingsController;
  final LibraryController libraryController;
  final CatalogSearchController searchController;
  final ReaderSessionController readerSessionController;
  final AudioPlayerController audioPlayerController;
  final BookSourceController bookSourceController;
  final BookOrganizeController bookOrganizeController;
  final CatalogRegistry catalogRegistry;
  final AiStructurer? _ownedAiStructurer;
  final WebBookExtractor? _ownedWebBookExtractor;
  final WebSearchApiClient? _ownedWebSearchClient;
  final BookSourceClient? _ownedBookSourceClient;

  static Future<AppContainer> create({
    StoragePaths? storagePaths,
    SharedPreferences? preferences,
    BackupExclusionControl? backupControl,
    AiKeyStore? keyStore,
    CatalogRegistry? catalogRegistry,
    AiStructurer? aiStructurer,
    WebBookExtractor? webBookExtractor,
    WebSearchApiClient? webSearchClient,
    BookSourceRepository? bookSourceRepository,
    BookSourceClient? bookSourceClient,
    VoiceScriptAnalyzer? scriptAnalyzer,
    AudiobookBridgeClient? audioBridge,
    KokoroModelManager? kokoroModelManager,
    BundledMandarinModelManager? bundledMandarinManager,
    BundledG2pWModelManager? bundledG2pWManager,
    CantoneseModelManager? cantoneseModelManager,
    MultiRoleTtsEngine? kokoroEngine,
    MultiRoleTtsEngine? cloudTtsEngine,
    Duration progressDebounce = const Duration(milliseconds: 500),
  }) async {
    final paths = storagePaths ?? await StoragePaths.resolvePlatform();
    final effectiveBackupControl =
        backupControl ?? const PlatformBackupExclusionControl();
    final registry =
        catalogRegistry ??
        CatalogRegistry([
          WikisourceCatalogClient(),
          InternetArchiveCatalogClient(),
          GutendexClient(),
        ]);

    final ownsAi = aiStructurer == null;
    final sharedAi = aiStructurer ?? AiStructurer();
    final ownsExtractor = webBookExtractor == null;
    final sharedExtractor = webBookExtractor ?? WebBookExtractor();
    final ownsWebSearch = webSearchClient == null;
    final sharedWebSearch = webSearchClient ?? WebSearchApiClient();
    final ownsBookSourceClient = bookSourceClient == null;
    final sharedBookSourceClient = bookSourceClient ?? BookSourceClient();

    final libraryStore = LibraryStore(
      paths: paths,
      backupControl: effectiveBackupControl,
    );
    final progressStore = ProgressStore(paths: paths);
    final annotationStore = AnnotationStore(paths: paths);
    final statsStore = ReadingStatsStore(paths: paths);

    final customFontStore = CustomFontStore(paths: paths);
    final audioCacheStore = DiskAudioCacheStore(
      paths: paths,
      backupControl: effectiveBackupControl,
    );
    final resolvedKokoroManager =
        kokoroModelManager ??
        KokoroModelManager(paths: paths, backupControl: effectiveBackupControl);
    final resolvedBundledMandarinManager =
        bundledMandarinManager ??
        (audioBridge == null
            ? BundledMandarinModelManager(
                paths: paths,
                backupControl: effectiveBackupControl,
              )
            : null);
    final resolvedBundledG2pWManager =
        bundledG2pWManager ??
        (audioBridge == null
            ? BundledG2pWModelManager(
                paths: paths,
                backupControl: effectiveBackupControl,
              )
            : null);
    final resolvedCantoneseManager =
        cantoneseModelManager ??
        CantoneseModelManager(
          paths: paths,
          backupControl: effectiveBackupControl,
        );
    final resolvedKokoroEngine =
        kokoroEngine ??
        SherpaKokoroTtsEngine(
          modelManager: resolvedKokoroManager,
          bundledMandarinManager: resolvedBundledMandarinManager,
          g2pwModelManager: resolvedBundledG2pWManager,
          cantoneseModelManager: resolvedCantoneseManager,
        );
    final resolvedCloudEngine = cloudTtsEngine ?? CloudOpenAiTtsEngine();

    final localeController = LocaleController(preferences: preferences);
    final settingsController = SettingsController(
      preferences: preferences,
      keyStore: keyStore,
      aiStructurer: sharedAi,
      customFontStore: customFontStore,
    );
    final bookSourceController = BookSourceController(
      repository:
          bookSourceRepository ??
          BookSourceRepository(preferences: preferences),
      client: sharedBookSourceClient,
    );
    final libraryController = LibraryController(
      libraryStore: libraryStore,
      progressStore: progressStore,
      catalogRegistry: registry,
      webBookExtractor: sharedExtractor,
      bookSourceClient: sharedBookSourceClient,
      aiStructurer: sharedAi,
    );
    final searchController = CatalogSearchController(
      registry: registry,
      aiStructurer: sharedAi,
      webSearchClient: sharedWebSearch,
      bookSourceController: bookSourceController,
    );
    final readerSessionController = ReaderSessionController(
      libraryController: libraryController,
      aiStructurer: sharedAi,
      annotationStore: annotationStore,
      statsStore: statsStore,
      progressDebounce: progressDebounce,
    );
    final bookOrganizeController = BookOrganizeController(
      libraryController: libraryController,
      readerSessionController: readerSessionController,
      aiStructurer: sharedAi,
    );
    final audioPlayerController = AudioPlayerController(
      scriptAnalyzer: scriptAnalyzer,
      libraryController: libraryController,
      readerSessionController: readerSessionController,
      settingsController: settingsController,
      bridge: audioBridge ?? MethodChannelAudiobookBridge(),
      cacheStore: audioCacheStore,
      kokoroModelManager: resolvedKokoroManager,
      bundledMandarinManager: resolvedBundledMandarinManager,
      cantoneseModelManager: resolvedCantoneseManager,
      kokoroEngine: resolvedKokoroEngine,
      cloudEngine: resolvedCloudEngine,
      aiStructurer: sharedAi,
    );

    await localeController.initialize();
    await settingsController.initialize();
    await bookSourceController.initialize();
    await libraryController.initialize();
    await readerSessionController.initialize();
    await audioPlayerController.initialize();

    return AppContainer(
      localeController: localeController,
      settingsController: settingsController,
      libraryController: libraryController,
      searchController: searchController,
      readerSessionController: readerSessionController,
      audioPlayerController: audioPlayerController,
      bookSourceController: bookSourceController,
      bookOrganizeController: bookOrganizeController,
      catalogRegistry: registry,
      ownedAiStructurer: ownsAi ? sharedAi : null,
      ownedWebBookExtractor: ownsExtractor ? sharedExtractor : null,
      ownedWebSearchClient: ownsWebSearch ? sharedWebSearch : null,
      ownedBookSourceClient: ownsBookSourceClient
          ? sharedBookSourceClient
          : null,
    );
  }

  List<SingleChildWidget> get providers => [
    ChangeNotifierProvider<LocaleController>.value(value: localeController),
    ChangeNotifierProvider<SettingsController>.value(value: settingsController),
    ChangeNotifierProvider<LibraryController>.value(value: libraryController),
    ChangeNotifierProvider<CatalogSearchController>.value(
      value: searchController,
    ),
    ChangeNotifierProvider<ReaderSessionController>.value(
      value: readerSessionController,
    ),
    ChangeNotifierProvider<AudioPlayerController>.value(
      value: audioPlayerController,
    ),
    ChangeNotifierProvider<BookSourceController>.value(
      value: bookSourceController,
    ),
    ChangeNotifierProvider<BookOrganizeController>.value(
      value: bookOrganizeController,
    ),
  ];

  void dispose() {
    bookOrganizeController.dispose();
    readerSessionController.dispose();
    audioPlayerController.dispose();
    searchController.dispose();
    bookSourceController.dispose();
    libraryController.dispose();
    settingsController.dispose();
    localeController.dispose();
    catalogRegistry.closeAll();
    _ownedAiStructurer?.close();
    _ownedWebBookExtractor?.close();
    _ownedWebSearchClient?.close();
    _ownedBookSourceClient?.close();
  }
}
