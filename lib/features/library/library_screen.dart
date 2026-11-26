import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/widgets/book_cover.dart';
import '../../app/widgets/editorial_art.dart';
import '../../app/widgets/motion.dart';
import '../../app/widgets/state_banner.dart';
import '../../domain/models/book.dart';
import '../../l10n/app_localizations.dart';
import '../../state/library_controller.dart';
import '../book/book_detail_screen.dart';

/// Main bookshelf showcasing tactile hardcover [BookCover] cards, staggered
/// entrance motion, tactile press scale, and Hero transitions to [BookDetailScreen].
class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key, this.onGoDiscover});

  final VoidCallback? onGoDiscover;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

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
              ? LayoutBuilder(
                  builder: (context, constraints) {
                    return SingleChildScrollView(
                      padding: const EdgeInsets.all(32),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: (constraints.maxHeight - 64).clamp(
                            0.0,
                            double.infinity,
                          ),
                        ),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const BrandEmblem(size: 120),
                              const SizedBox(height: 20),
                              Text(
                                l10n.libraryEmptyTitle,
                                style: theme.textTheme.titleLarge,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                l10n.libraryEmptySubtitle,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              if (onGoDiscover != null) ...[
                                const SizedBox(height: 24),
                                FilledButton.icon(
                                  onPressed: onGoDiscover,
                                  icon: const Icon(Icons.explore_outlined),
                                  label: Text(l10n.tabDiscover),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                  itemCount: books.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final book = books[index];
                    final percent = (book.progress * 100).round();
                    return StaggeredEntrance(
                      index: index,
                      child: PressScaleCard(
                        onTap: () {
                          Navigator.of(context).push(
                            FadeSlidePageRoute<void>(
                              builder: (_) => BookDetailScreen(bookId: book.id),
                            ),
                          );
                        },
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                BookCover(
                                  bookKey: book.id,
                                  title: book.title,
                                  author: book.author,
                                  width: 64,
                                  height: 92,
                                  heroTag: 'book-cover-${book.id}',
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        book.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleMedium,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        l10n.libraryBookMeta(
                                          book.author,
                                          book.chapterCount,
                                          book.wordCount,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall,
                                      ),
                                      const SizedBox(height: 12),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(4),
                                        child: LinearProgressIndicator(
                                          value: book.progress,
                                          minHeight: 5,
                                          backgroundColor:
                                              scheme.surfaceContainerHighest,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      SizedBox(
                                        width: double.infinity,
                                        child: Wrap(
                                          alignment: WrapAlignment.spaceBetween,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          spacing: 8,
                                          runSpacing: 4,
                                          children: [
                                            LicensePill(license: book.license),
                                            Text(
                                              l10n.libraryReadPercent(percent),
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w600,
                                                    fontFeatures: const [
                                                      FontFeature.tabularFigures(),
                                                    ],
                                                    color: book.progress > 0
                                                        ? scheme.primary
                                                        : scheme
                                                              .onSurfaceVariant,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
