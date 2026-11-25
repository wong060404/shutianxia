import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/widgets/state_banner.dart';
import '../../core/locale_preference.dart';
import '../../domain/models/catalog_book.dart';
import '../../domain/services/license_gate.dart';
import '../../state/library_controller.dart';
import '../../state/locale_controller.dart';
import '../../state/search_controller.dart';
import '../book/book_detail_screen.dart';

/// Discover & Import screen supporting:
/// 1. Extensible public-domain catalog search (with copyright == false badge &
///    regional public-domain disclaimer).
/// 2. Local `.epub` / `.txt` / `.wbook.zip` import strictly gated behind user
///    rights attestation before parsing any full-text bytes.
class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key, this.onImported});

  final VoidCallback? onImported;

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final TextEditingController _queryController = TextEditingController();
  static const LicenseGate _gate = LicenseGate();

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  Future<bool> _confirmAttestation(String fileName) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('本地匯入權利聲明'),
          content: Text(
            '即將匯入「$fileName」。\n\n'
            '請確認您對此檔案擁有合法閱讀與個人使用權利，且檔案不含 DRM 保護。'
            '本應用僅將檔案儲存在您的本機裝置上，不會上傳至開發者伺服器。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('我確認有權使用並匯入'),
            ),
          ],
        );
      },
    );
    return result == true;
  }

  Future<bool?> _askDuplicateAction(String existingTitle, String existingId) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('書架已有相同書籍'),
          content: Text('偵測到《$existingTitle》已存在於您的書架中。您要直接開啟既有書籍，還是仍匯入為新副本？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(null),
              child: const Text('取消'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('開啟既有書籍'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('匯入新副本'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _handleCatalogImport(CatalogBook candidate) async {
    final library = context.read<LibraryController>();
    var outcome = await library.importCatalogBook(candidate);
    if (!mounted) return;

    if (outcome.isDuplicate) {
      final dup = outcome.duplicateOf!;
      final importCopy = await _askDuplicateAction(dup.title, dup.id);
      if (!mounted || importCopy == null) return;
      if (!importCopy) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => BookDetailScreen(bookId: dup.id),
          ),
        );
        return;
      }
      outcome = await library.importCatalogBook(
        candidate,
        allowDuplicate: true,
      );
    }

    if (mounted && outcome.isSuccess) {
      widget.onImported?.call();
    }
  }

  Future<void> _handlePickLocalFile() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['epub', 'txt', 'zip'],
    );
    if (!mounted || picked == null) {
      return;
    }

    // Legal invariant: ask user attestation BEFORE reading/parsing full text.
    final attested = await _confirmAttestation(picked.name);
    if (!mounted || !attested) {
      return;
    }

    final bytes = await picked.readAsBytes();
    if (!mounted) {
      return;
    }

    final localePref = context.read<LocaleController>().preference;
    final preferTraditional = localePref != AppLocalePreference.zhHans;
    final library = context.read<LibraryController>();

    var outcome = await library.importLocalBytes(
      bytes: bytes,
      fileName: picked.name,
      attested: true,
      preferTraditional: preferTraditional,
    );
    if (!mounted) return;

    if (outcome.isDuplicate) {
      final dup = outcome.duplicateOf!;
      final importCopy = await _askDuplicateAction(dup.title, dup.id);
      if (!mounted || importCopy == null) return;
      if (!importCopy) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => BookDetailScreen(bookId: dup.id),
          ),
        );
        return;
      }
      outcome = await library.importLocalBytes(
        bytes: bytes,
        fileName: picked.name,
        attested: true,
        preferTraditional: preferTraditional,
        allowDuplicate: true,
      );
    }

    if (mounted && outcome.isSuccess) {
      widget.onImported?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.public), text: '公版書目錄'),
              Tab(icon: Icon(Icons.upload_file_outlined), text: '匯入本地檔案'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildCatalogTab(context),
                _buildLocalImportTab(context),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCatalogTab(BuildContext context) {
    final search = context.watch<CatalogSearchController>();
    final isImporting = context.select<LibraryController, bool>(
      (c) => c.isImporting,
    );
    final libraryError = context.select<LibraryController, String?>(
      (c) => c.error,
    );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _queryController,
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                    hintText: '搜尋書名或作者（例如：三國、紅樓夢、Austen）',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onSubmitted: (value) {
                    if (value.trim().isNotEmpty) {
                      context.read<CatalogSearchController>().search(value);
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: search.isSearching
                    ? null
                    : () => context.read<CatalogSearchController>().search(
                        _queryController.text,
                      ),
                child: const Text('搜尋'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              ChoiceChip(
                label: const Text('中文優先'),
                selected: search.languageFilter == 'zh',
                onSelected: (_) => context
                    .read<CatalogSearchController>()
                    .setLanguageFilter('zh'),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('全部語言'),
                selected: search.languageFilter == null,
                onSelected: (_) => context
                    .read<CatalogSearchController>()
                    .setLanguageFilter(null),
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Text(
            '法域提示：目前公版目錄依美國版權法（Project Gutenberg）判定；若您位於其他地區，請自行確認當地版權法規。',
            style: TextStyle(fontSize: 12),
          ),
        ),
        if (search.error != null)
          StateBanner(
            message: search.error!,
            isError: true,
            onDismiss: () =>
                context.read<CatalogSearchController>().clearError(),
          ),
        if (libraryError != null)
          StateBanner(
            message: libraryError,
            isError: true,
            onDismiss: () => context.read<LibraryController>().clearError(),
          ),
        if (search.isSearching || isImporting) const LinearProgressIndicator(),
        Expanded(
          child: search.results.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('輸入關鍵字搜尋合法公版經典，或直接點「搜尋」瀏覽熱門中文公版書。'),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: search.results.length + (search.hasMore ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == search.results.length) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Center(
                          child: OutlinedButton(
                            onPressed: search.isLoadingMore
                                ? null
                                : () => context
                                      .read<CatalogSearchController>()
                                      .loadMore(),
                            child: Text(
                              search.isLoadingMore ? '載入中…' : '載入更多結果',
                            ),
                          ),
                        ),
                      );
                    }

                    final book = search.results[index];
                    final decision = _gate.evaluateCatalogBook(book);
                    final canDownload =
                        decision.canImportFullText &&
                        book.hasDownloadableFormat;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        title: Text(book.title),
                        subtitle: Text(
                          '${book.displayAuthor} · ${book.sourceName}'
                          '${decision.canImportFullText ? '' : '（未確認公版，僅供參考）'}',
                        ),
                        trailing: FilledButton.tonal(
                          onPressed: (!canDownload || isImporting)
                              ? null
                              : () => _handleCatalogImport(book),
                          child: Text(canDownload ? '匯入' : '受限'),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildLocalImportTab(BuildContext context) {
    final isImporting = context.select<LibraryController, bool>(
      (c) => c.isImporting,
    );
    final error = context.select<LibraryController, String?>((c) => c.error);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (error != null)
          StateBanner(
            message: error,
            isError: true,
            onDismiss: () => context.read<LibraryController>().clearError(),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '匯入您裝置上的電子書',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                const Text(
                  '• 支援格式：無 DRM 的 EPUB（.epub）、純文字（.txt，自動辨識 UTF-8 / UTF-16 / 繁體 Big5 / 簡體 GBK）、以及書天下 BookPack（.wbook.zip）。\n'
                  '• 安全防護：自動於背景執行緒解析，並具備檔案上限、Zip-Slip 與 Zip Bomb 防護。\n'
                  '• 匯入前須先完成個人合法權利聲明。',
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: isImporting ? null : _handlePickLocalFile,
                  icon: const Icon(Icons.folder_open),
                  label: Text(isImporting ? '正在解析與匯入…' : '選擇本地檔案'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
