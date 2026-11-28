import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/design_tokens.dart';
import '../../app/widgets/editorial_art.dart';
import '../../domain/booksource/book_source_model.dart';
import '../../l10n/app_localizations.dart';
import '../../state/book_source_controller.dart';

enum _BookSourceFilter { executable, enabled, all }

/// Built-in `shuyuan` book-source browser and toggle manager.
class BookSourceScreen extends StatefulWidget {
  const BookSourceScreen({super.key});

  @override
  State<BookSourceScreen> createState() => _BookSourceScreenState();
}

class _BookSourceScreenState extends State<BookSourceScreen> {
  final TextEditingController _filterController = TextEditingController();
  _BookSourceFilter _filter = _BookSourceFilter.executable;
  String _keyword = '';

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  String _compatLabel(
    AppLocalizations l10n,
    BookSourceCompatibility compatibility,
  ) {
    return switch (compatibility) {
      BookSourceCompatibility.executable => l10n.bookSourceCompatExecutable,
      BookSourceCompatibility.requiresJavaScript => l10n.bookSourceCompatJs,
      BookSourceCompatibility.requiresLogin => l10n.bookSourceCompatLogin,
      BookSourceCompatibility.nonTextType => l10n.bookSourceCompatNonText,
      BookSourceCompatibility.missingRules => l10n.bookSourceCompatMissing,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final controller = context.watch<BookSourceController>();

    final needle = _keyword.trim().toLowerCase();
    final filtered = controller.allSources.where((source) {
      final matchesMode = switch (_filter) {
        _BookSourceFilter.executable => source.isExecutable,
        _BookSourceFilter.enabled =>
          source.isExecutable && controller.isSourceEnabled(source),
        _BookSourceFilter.all => true,
      };
      if (!matchesMode) {
        return false;
      }
      if (needle.isEmpty) {
        return true;
      }
      return source.name.toLowerCase().contains(needle) ||
          source.cleanBaseUrl.toLowerCase().contains(needle) ||
          source.group.toLowerCase().contains(needle);
    }).toList();

    return Scaffold(
      appBar: AppBar(title: Text(l10n.bookSourceScreenTitle)),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(
                        DesignTokens.radiusButton,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 5),
                          child: VermilionSealDot(size: 7),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.bookSourceSummaryBanner(
                              controller.totalCount,
                              controller.executableCount,
                              controller.enabledExecutableCount,
                            ),
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _filterController,
                    decoration: InputDecoration(
                      hintText: l10n.bookSourceSearchHint,
                      prefixIcon: const Icon(Icons.search, size: 20),
                      suffixIcon: _keyword.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () {
                                _filterController.clear();
                                setState(() => _keyword = '');
                              },
                            ),
                    ),
                    onChanged: (value) => setState(() => _keyword = value),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        label: Text(l10n.bookSourceFilterExecutable),
                        selected: _filter == _BookSourceFilter.executable,
                        onSelected: (_) => setState(
                          () => _filter = _BookSourceFilter.executable,
                        ),
                      ),
                      ChoiceChip(
                        label: Text(l10n.bookSourceFilterEnabled),
                        selected: _filter == _BookSourceFilter.enabled,
                        onSelected: (_) =>
                            setState(() => _filter = _BookSourceFilter.enabled),
                      ),
                      ChoiceChip(
                        label: Text(l10n.bookSourceFilterAll),
                        selected: _filter == _BookSourceFilter.all,
                        onSelected: (_) =>
                            setState(() => _filter = _BookSourceFilter.all),
                      ),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: controller.executableCount == 0
                            ? null
                            : () => controller.enableAllExecutable(),
                        child: Text(l10n.bookSourceEnableAllAction),
                      ),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: controller.enabledExecutableCount == 0
                            ? null
                            : () => controller.disableAllSources(),
                        child: Text(l10n.bookSourceDisableAllAction),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (filtered.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    l10n.bookSourceEmptyFilter,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              sliver: SliverList.separated(
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final source = filtered[index];
                  final enabled =
                      source.isExecutable && controller.isSourceEnabled(source);
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  source.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  source.cleanBaseUrl,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: source.isExecutable
                                            ? scheme.secondaryContainer
                                            : scheme.surfaceContainerHighest,
                                        borderRadius: BorderRadius.circular(
                                          DesignTokens.radiusPill,
                                        ),
                                      ),
                                      child: Text(
                                        _compatLabel(
                                          l10n,
                                          source.compatibility,
                                        ),
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: source.isExecutable
                                                  ? scheme.onSecondaryContainer
                                                  : scheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Switch(
                            value: enabled,
                            onChanged: source.isExecutable
                                ? (value) => controller.setSourceEnabled(
                                    source.id,
                                    value,
                                  )
                                : null,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
