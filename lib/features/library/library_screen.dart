import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/widgets/state_banner.dart';
import '../../domain/models/book.dart';
import '../../l10n/app_localizations.dart';
import '../../state/library_controller.dart';
import '../book/book_detail_screen.dart';

/// Main bookshelf listing all locally imported books with progress and license badges.
class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key, this.onGoDiscover});

  final VoidCallback? onGoDiscover;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final books = context.select<LibraryController, List<BookSummary>>(
      (c) => c.books,
    );
    final error = context.select<LibraryController, String?>((c) => c.error);
    final status = context.select<LibraryController, String?>(
      (c) => c.statusMessage,
    );

    return Column(
      children: [
        if (error != null)
          StateBanner(
            message: error,
            isError: true,
            onDismiss: () => context.read<LibraryController>().clearError(),
          ),
        if (status != null)
          StateBanner(
            message: status,
            onDismiss: () => context.read<LibraryController>().clearStatus(),
          ),
        Expanded(
          child: books.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.menu_book_outlined,
                          size: 56,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          l10n.libraryEmptyTitle,
                          style: Theme.of(context).textTheme.titleMedium,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          l10n.libraryEmptySubtitle,
                          textAlign: TextAlign.center,
                        ),
                        if (onGoDiscover != null) ...[
                          const SizedBox(height: 20),
                          FilledButton.icon(
                            onPressed: onGoDiscover,
                            icon: const Icon(Icons.add),
                            label: Text(l10n.tabDiscover),
                          ),
                        ],
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: books.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final book = books[index];
                    final percent = (book.progress * 100).round();
                    return Card(
                      child: ListTile(
                        title: Text(
                          book.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 4),
                            Text(
                              l10n.libraryBookMeta(
                                book.author,
                                book.chapterCount,
                                book.wordCount,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 6),
                            LinearProgressIndicator(value: book.progress),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                LicensePill(license: book.license),
                                Text(l10n.libraryReadPercent(percent)),
                              ],
                            ),
                          ],
                        ),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => BookDetailScreen(bookId: book.id),
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
