import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/locale_preference.dart';
import '../l10n/app_localizations.dart';
import '../state/locale_controller.dart';

class ShuTianXiaApp extends StatelessWidget {
  const ShuTianXiaApp({super.key});

  @override
  Widget build(BuildContext context) {
    final localePref = context.select<LocaleController, AppLocalePreference>(
      (controller) => controller.preference,
    );

    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF7A5337)),
      ),
      locale: localePref.toOverrideLocale(),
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
      localeResolutionCallback: (deviceLocale, _) {
        return AppLocalePreference.resolveSystemLocale(deviceLocale);
      },
      home: const _FoundationShell(),
    );
  }
}

class _FoundationShell extends StatefulWidget {
  const _FoundationShell();

  @override
  State<_FoundationShell> createState() => _FoundationShellState();
}

class _FoundationShellState extends State<_FoundationShell> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pages = <Widget>[
      _PlaceholderTab(
        icon: Icons.menu_book_outlined,
        title: l10n.libraryEmptyTitle,
        subtitle: l10n.libraryEmptySubtitle,
      ),
      _PlaceholderTab(
        icon: Icons.explore_outlined,
        title: l10n.discoverPlaceholderTitle,
        subtitle: l10n.discoverPlaceholderSubtitle,
      ),
      _PlaceholderTab(
        icon: Icons.headphones_outlined,
        title: l10n.audioReservedTitle,
        subtitle: l10n.audioReservedSubtitle,
      ),
      const _FoundationSettingsTab(),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(l10n.appTitle)),
      body: IndexedStack(index: _selectedIndex, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedIndex = index);
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.menu_book_outlined),
            label: l10n.tabLibrary,
          ),
          NavigationDestination(
            icon: const Icon(Icons.explore_outlined),
            label: l10n.tabDiscover,
          ),
          NavigationDestination(
            icon: const Icon(Icons.headphones_outlined),
            label: l10n.tabAudio,
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            label: l10n.tabSettings,
          ),
        ],
      ),
    );
  }
}

class _PlaceholderTab extends StatelessWidget {
  const _PlaceholderTab({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: theme.colorScheme.primary),
            const SizedBox(height: 16),
            Text(
              title,
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _FoundationSettingsTab extends StatelessWidget {
  const _FoundationSettingsTab();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final selected = context.select<LocaleController, AppLocalePreference>(
      (controller) => controller.preference,
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          l10n.settingsLanguageSection,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        Text(l10n.settingsLanguageLabel),
        const SizedBox(height: 12),
        SegmentedButton<AppLocalePreference>(
          segments: [
            ButtonSegment(
              value: AppLocalePreference.system,
              label: Text(l10n.languageSystem),
            ),
            ButtonSegment(
              value: AppLocalePreference.zhHant,
              label: Text(l10n.languageZhHant),
            ),
            ButtonSegment(
              value: AppLocalePreference.zhHans,
              label: Text(l10n.languageZhHans),
            ),
          ],
          selected: {selected},
          onSelectionChanged: (values) {
            if (values.isNotEmpty) {
              context.read<LocaleController>().setPreference(values.first);
            }
          },
        ),
        const Divider(height: 32),
        Text(
          l10n.settingsAiSection,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        Text(l10n.settingsAiNotice),
        const Divider(height: 32),
        Text(
          l10n.settingsLegalSection,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        Text(l10n.settingsLegalNotice),
      ],
    );
  }
}
