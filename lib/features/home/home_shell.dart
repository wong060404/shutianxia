import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/widgets/editorial_art.dart';
import '../../l10n/app_localizations.dart';
import '../../state/library_controller.dart';
import '../audio/audio_tab_screen.dart';
import '../audio/mini_audio_bar.dart';
import '../discover/discover_screen.dart';
import '../library/library_screen.dart';
import '../settings/settings_screen.dart';

/// Four-tab IndexedStack root navigation shell styled in ShuTianXia's
/// Contemporary Eastern Literary Studio aesthetic.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;

  void _switchTab(int index) {
    if (_selectedIndex != index) {
      setState(() => _selectedIndex = index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final pages = <Widget>[
      LibraryScreen(onGoDiscover: () => _switchTab(1)),
      DiscoverScreen(
        onImported: () {
          context.read<LibraryController>().clearError();
          _switchTab(0);
        },
        onOpenSettings: () => _switchTab(3),
      ),
      const AudioTabScreen(),
      const SettingsScreen(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const VermilionSealDot(size: 11),
            const SizedBox(width: 10),
            Text(l10n.appTitle),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: scheme.outlineVariant),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: IndexedStack(index: _selectedIndex, children: pages),
          ),
          MiniAudioBar(
            visible: _selectedIndex != 2,
            onOpenAudioTab: () => _switchTab(2),
          ),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: scheme.outlineVariant)),
        ),
        child: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: _switchTab,
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.menu_book_outlined),
              selectedIcon: const Icon(Icons.menu_book),
              label: l10n.tabLibrary,
            ),
            NavigationDestination(
              icon: const Icon(Icons.explore_outlined),
              selectedIcon: const Icon(Icons.explore),
              label: l10n.tabDiscover,
            ),
            NavigationDestination(
              icon: const Icon(Icons.headphones_outlined),
              selectedIcon: const Icon(Icons.headphones),
              label: l10n.tabAudio,
            ),
            NavigationDestination(
              icon: const Icon(Icons.settings_outlined),
              selectedIcon: const Icon(Icons.settings),
              label: l10n.tabSettings,
            ),
          ],
        ),
      ),
    );
  }
}
