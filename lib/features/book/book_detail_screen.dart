import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/widgets/state_banner.dart';
import '../../core/locale_preference.dart';
import '../../data/bookpack/bookpack_service.dart';
import '../../domain/models/audio_models.dart';
import '../../domain/models/book.dart';
import '../../state/audio_player_controller.dart';
import '../../state/library_controller.dart';
import '../../state/locale_controller.dart';
import '../../state/reader_session_controller.dart';
import '../../state/settings_controller.dart';
import '../reader/reader_screen.dart';

/// Book details screen: metadata, reading launcher, BYOK AI chapter title card
/// (with Apple 5.1.2(i) Consent Gate & one-tap restore), multi-role audiobook
/// script preview reservation, compliant BookPack export, and deletion.
class BookDetailScreen extends StatefulWidget {
  const BookDetailScreen({super.key, required this.bookId});

  final String bookId;

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<ReaderSessionController>().openBookById(widget.bookId);
      }
    });
  }

  Future<bool> _showAiConsentDialog(String targetHost) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('第三方 AI 資料外傳同意'),
          content: Text(
            '您即將使用 BYOK AI 章節標題建議功能。\n\n'
            '• 傳送範圍：最多前 24 章、每章開頭 500 字（不傳送整書全文）。\n'
            '• 接收對象：$targetHost（由您自行設定之遠端 API 服務）。\n'
            '• 正文保護：AI 只回傳建議標題，絕不改寫正文，且可隨時一鍵還原原標題。\n\n'
            '請勿將不願提供給第三方 AI 服務商的私人敏感文件送出。是否同意傳送至 $targetHost？',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('同意並傳送'),
            ),
          ],
        );
      },
    );
    return approved == true;
  }

  Future<void> _handleSuggestAiTitles() async {
    final reader = context.read<ReaderSessionController>();
    final settings = context.read<SettingsController>();
    final preferTraditional =
        context.read<LocaleController>().preference !=
        AppLocalePreference.zhHans;

    var result = await reader.suggestChapterTitles(
      settingsController: settings,
      preferTraditionalChinese: preferTraditional,
    );
    if (!mounted) return;

    if (result.needsConsent) {
      final host = result.consentRequiredHost!;
      final agreed = await _showAiConsentDialog(host);
      if (!mounted || !agreed) return;
      await settings.grantAiConsentForHost(host);
      if (!mounted) return;

      result = await reader.suggestChapterTitles(
        settingsController: settings,
        preferTraditionalChinese: preferTraditional,
      );
    }

    if (mounted && result.errorMessage != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(result.errorMessage!)));
    }
  }

  Future<void> _handleExportBookPack(Book book) async {
    var mode = BookPackGutenbergMode.includeLicenseNotice;
    if (book.source == BookSource.gutenberg) {
      final chosen = await showDialog<BookPackGutenbergMode>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('匯出 BookPack 合規選項'),
            content: const Text(
              '此書來自 Project Gutenberg。為符合 Project Gutenberg 商標授權條款，請選擇匯出方式：\n\n'
              '• 附帶完整授權頁（預設）：保留來源標註並於書包內附帶完整授權聲明。\n'
              '• 去商標純公版匯出：移除所有 Project Gutenberg 商標名稱。',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(null),
                child: const Text('取消'),
              ),
              OutlinedButton(
                onPressed: () =>
                    Navigator.of(dialogContext)
                        .pop(BookPackGutenbergMode.stripTrademark),
                child: const Text('去商標匯出'),
              ),
              FilledButton(
                onPressed: () =>
                    Navigator.of(dialogContext)
                        .pop(BookPackGutenbergMode.includeLicenseNotice),
                child: const Text('附帶授權頁匯出'),
              ),
            ],
          );
        },
      );
      if (!mounted || chosen == null) return;
      mode = chosen;
    }

    final file = await context.read<LibraryController>().exportBookPack(
      book.id,
      gutenbergMode: mode,
    );
    if (!mounted || file == null) return;

    // Pass explicit sharePositionOrigin to prevent iPad popover crash on iOS.
    final renderBox = context.findRenderObject() as RenderBox?;
    final origin = renderBox == null
        ? const Rect.fromLTWH(0, 0, 1, 1)
        : renderBox.localToGlobal(Offset.zero) & renderBox.size;

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: '${book.title} (BookPack)',
        sharePositionOrigin: origin,
      ),
    );
  }

  Future<void> _handleDelete(Book book) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('刪除書籍'),
          content: Text('確定要刪除《${book.title}》與其本地快取、閱讀進度嗎？此操作無法復原。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('確認刪除'),
            ),
          ],
        );
      },
    );
    if (!mounted || confirmed != true) return;

    final reader = context.read<ReaderSessionController>();
    final library = context.read<LibraryController>();
    await reader.closeBook();
    await library.deleteBook(book.id);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = context.select<ReaderSessionController, bool>(
      (c) => c.isLoadingBook,
    );
    final book = context.select<ReaderSessionController, Book?>(
      (c) => c.openBook,
    );
    final progress = context.select<ReaderSessionController, ReadingProgress?>(
      (c) => c.openProgress,
    );
    final isAiBusy = context.select<ReaderSessionController, bool>(
      (c) => c.isAiBusy,
    );
    final aiStatus = context.select<ReaderSessionController, String?>(
      (c) => c.aiStatus,
    );
    final error = context.select<ReaderSessionController, String?>(
      (c) => c.error,
    );
    final isExporting = context.select<LibraryController, bool>(
      (c) => c.isExporting,
    );
    final audioScript = context
        .select<AudioPlayerController, ChapterAudioScript?>(
          (c) => c.previewScript,
        );

    return Scaffold(
      appBar: AppBar(title: Text(book?.title ?? '書籍詳情')),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : (book == null || book.id != widget.bookId)
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(error ?? '無法載入書籍內容。'),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  book.title,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 6),
                Text(
                  '${book.author} · ${book.chapters.length} 章 · 約 ${book.wordCount} 字',
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    LicensePill(license: book.license),
                    Chip(
                      label: Text(book.sourceName),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                if (book.description.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(book.description),
                ],
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ReaderScreen(
                          bookId: book.id,
                          initialChapterIndex: progress?.chapterIndex ?? 0,
                          initialCharOffset: progress?.charOffset ?? 0,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.chrome_reader_mode_outlined),
                  label: Text(
                    (progress != null && progress.percent > 0)
                        ? '繼續閱讀（${(progress.percent * 100).round()}%）'
                        : '開始閱讀',
                  ),
                ),
                const SizedBox(height: 16),
                // AI Chapter Title Card (BYOK + Consent Gate + One-tap Restore)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'AI 章節標題整理（可選 BYOK）',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        const Text('僅傳送前 24 章開頭片段（每章最多 500 字）以建議清晰章節名，絕不修改正文。'),
                        if (aiStatus != null) ...[
                          const SizedBox(height: 8),
                          StateBanner(message: aiStatus),
                        ],
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.tonal(
                              onPressed: isAiBusy
                                  ? null
                                  : _handleSuggestAiTitles,
                              child: Text(isAiBusy ? '整理中…' : '建議章節標題'),
                            ),
                            if (book.chapters.any((c) => c.hasAiTitleOverride))
                              OutlinedButton(
                                onPressed: isAiBusy
                                    ? null
                                    : () => context
                                          .read<ReaderSessionController>()
                                          .restoreOriginalChapterTitles(),
                                child: const Text('一鍵還原原標題'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // Multi-role Audiobook Reservation Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '多角色 AI 聽書（預留模組）',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          '已內建離線中文引號對白拆解引擎，可先預覽第一章旁白與對白區段；後續版本將接入多角色 AI 語音合成。',
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () {
                            context
                                .read<AudioPlayerController>()
                                .previewChapterScript(
                                  book: book,
                                  chapterIndex: 0,
                                );
                          },
                          icon: const Icon(Icons.record_voice_over_outlined),
                          label: const Text('預覽第一章對白拆解'),
                        ),
                        if (audioScript != null &&
                            audioScript.chapterId ==
                                book.chapters.first.id) ...[
                          const SizedBox(height: 8),
                          Text(
                            '拆解結果：共 ${audioScript.spans.length} 段（對白 '
                            '${audioScript.spans.where((s) => s.isDialogue).length} 段 / 旁白 '
                            '${audioScript.spans.where((s) => !s.isDialogue).length} 段）',
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // Export & Delete Actions
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.ios_share),
                        title: Text(
                          isExporting ? '正在打包 BookPack…' : '匯出 BookPack 書包',
                        ),
                        subtitle: const Text('產生可攜式 .wbook.zip 並透過系統分享'),
                        enabled: !isExporting,
                        onTap: () => _handleExportBookPack(book),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: Icon(
                          Icons.delete_outline,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        title: Text(
                          '從書架刪除',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                        onTap: () => _handleDelete(book),
                      ),
                    ],
                  ),
                ),
                if (book.licenseNotice != null &&
                    book.licenseNotice!.trim().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ExpansionTile(
                    title: const Text('原始授權聲明（License Notice）'),
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          book.licenseNotice!,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  '章節目錄（前 ${book.chapters.length > 20 ? 20 : book.chapters.length} 章）',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < book.chapters.length && i < 20; i++)
                  ListTile(
                    dense: true,
                    title: Text(book.chapters[i].title),
                    subtitle: book.chapters[i].hasAiTitleOverride
                        ? Text('原標題：${book.chapters[i].originalTitle}')
                        : null,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ReaderScreen(
                            bookId: book.id,
                            initialChapterIndex: i,
                            initialCharOffset: 0,
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
    );
  }
}
