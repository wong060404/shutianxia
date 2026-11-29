import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/design_tokens.dart';
import '../../app/widgets/editorial_art.dart';
import '../../app/widgets/motion.dart';
import '../../core/locale_preference.dart';
import '../../data/remote/ai_client.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/audio_models.dart';
import '../../l10n/app_localizations.dart';
import '../../state/book_source_controller.dart';
import '../../state/locale_controller.dart';
import '../../state/settings_controller.dart';
import '../book_source/book_source_screen.dart';
import 'ai_settings_screen.dart';
import 'appearance_settings_screen.dart';
import 'audio_settings_screen.dart';
import 'privacy_settings_screen.dart';
import 'reading_settings_screen.dart';

/// Categorized Settings Hub arranged into clean Xuan-paper stationery groups.
/// Each row displays live configuration status and opens a focused sub-page.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  String _languageLabel(AppLocalizations l10n, AppLocalePreference pref) {
    return switch (pref) {
      AppLocalePreference.system => l10n.languageSystem,
      AppLocalePreference.zhHant => l10n.languageZhHant,
      AppLocalePreference.zhHans => l10n.languageZhHans,
    };
  }

  String _themeLabel(AppLocalizations l10n, AppThemeMode mode) {
    return switch (mode) {
      AppThemeMode.system => l10n.themeSystem,
      AppThemeMode.light => l10n.themeLight,
      AppThemeMode.dark => l10n.themeDark,
    };
  }

  String _readerThemeLabel(AppLocalizations l10n, ReaderTheme theme) {
    return switch (theme) {
      ReaderTheme.paper => l10n.readerThemePaper,
      ReaderTheme.sepia => l10n.readerThemeSepia,
      ReaderTheme.sage => l10n.readerThemeSage,
      ReaderTheme.night => l10n.readerThemeNight,
    };
  }

  String _pageTurnEffectLabel(
    AppLocalizations l10n,
    ReaderPageTurnEffect effect,
  ) {
    return switch (effect) {
      ReaderPageTurnEffect.simulation => l10n.readerEffectSimulation,
      ReaderPageTurnEffect.cover => l10n.readerEffectCover,
      ReaderPageTurnEffect.slide => l10n.readerEffectSlide,
      ReaderPageTurnEffect.fade => l10n.readerEffectFade,
      ReaderPageTurnEffect.none => l10n.readerEffectNone,
    };
  }

  String _webSearchProviderLabel(
    AppLocalizations l10n,
    WebSearchProvider provider,
  ) {
    return switch (provider) {
      WebSearchProvider.bocha => l10n.settingsWebSearchBocha,
      WebSearchProvider.zhipu => l10n.settingsWebSearchZhipu,
      WebSearchProvider.tavily => l10n.settingsWebSearchTavily,
      WebSearchProvider.brave => l10n.settingsWebSearchBrave,
      WebSearchProvider.none => l10n.settingsWebSearchNone,
    };
  }

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push<void>(FadeSlidePageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final localePref = context.select<LocaleController, AppLocalePreference>(
      (c) => c.preference,
    );
    final settings = context.select<SettingsController, AppSettings>(
      (c) => c.settings,
    );
    final aiSnapshot = context
        .select<
          SettingsController,
          ({
            bool hasApiKey,
            bool aiReady,
            bool hasApiKeyButDisabled,
            bool hasSearchApiKey,
          })
        >(
          (c) => (
            hasApiKey: c.hasApiKey,
            aiReady: c.aiReady,
            hasApiKeyButDisabled: c.hasApiKeyButDisabled,
            hasSearchApiKey: c.hasSearchApiKey,
          ),
        );
    final sourceSnapshot = context
        .select<BookSourceController, ({int enabled, int total})>(
          (c) => (enabled: c.enabledExecutableCount, total: c.totalCount),
        );

    final appearanceSubtitle =
        '${_languageLabel(l10n, localePref)} · ${_themeLabel(l10n, settings.themeMode)}';

    final readingSubtitle =
        '${_pageTurnEffectLabel(l10n, settings.readerPageTurnEffect)} · '
        '${_readerThemeLabel(l10n, settings.readerTheme)} · '
        '${settings.readerFontSize.round()} pt';

    final isNativeWeb = AiStructurer.supportsNativeWebSearch(
      baseUrl: settings.aiBaseUrl,
      model: settings.aiModel,
    );
    final String aiSubtitle;
    final _CategoryStatusTone aiTone;
    if (aiSnapshot.aiReady) {
      aiSubtitle = isNativeWeb
          ? l10n.settingsAiStatusReadyNativeWeb(settings.aiModel)
          : l10n.settingsAiStatusReady(settings.aiModel);
      aiTone = _CategoryStatusTone.active;
    } else if (aiSnapshot.hasApiKeyButDisabled) {
      aiSubtitle = l10n.settingsAiStatusKeyDisabled;
      aiTone = _CategoryStatusTone.warning;
    } else if (settings.aiEnabled && !aiSnapshot.hasApiKey) {
      aiSubtitle = l10n.settingsAiStatusMissingKey;
      aiTone = _CategoryStatusTone.warning;
    } else {
      aiSubtitle = l10n.settingsAiStatusNotConfigured;
      aiTone = _CategoryStatusTone.neutral;
    }

    final String webSearchSubtitle;
    final _CategoryStatusTone webSearchTone;
    if (settings.webSearchProvider == WebSearchProvider.none) {
      webSearchSubtitle = l10n.settingsWebSearchNone;
      webSearchTone = _CategoryStatusTone.neutral;
    } else {
      final providerName = _webSearchProviderLabel(
        l10n,
        settings.webSearchProvider,
      );
      if (aiSnapshot.hasSearchApiKey) {
        webSearchSubtitle = l10n.settingsWebSearchConfiguredBadge(providerName);
        webSearchTone = _CategoryStatusTone.active;
      } else {
        webSearchSubtitle = l10n.settingsWebSearchNeedsKeyBadge(providerName);
        webSearchTone = _CategoryStatusTone.warning;
      }
    }

    final rateText = settings.audioPlaybackRate
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0$'), '')
        .replaceFirst(RegExp(r'\.$'), '.0');
    final langLabel =
        settings.audioSpeechLanguage == AudioSpeechLanguage.cantonese
        ? l10n.audioLanguageCantonese
        : l10n.audioLanguageMandarin;
    final engineSummary = switch (settings.audioTtsEngine) {
      TtsEngineType.iosSystem => l10n.settingsCatAudioSubtitleSystem(rateText),
      TtsEngineType.localKokoro => l10n.settingsCatAudioSubtitleKokoro(
        rateText,
      ),
      TtsEngineType.cloudByok => l10n.settingsCatAudioSubtitleCloud(rateText),
    };
    final audioSubtitle = '$langLabel · $engineSummary';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
      children: [
        _SettingsSectionHeader(title: l10n.settingsGroupGeneral),
        const SizedBox(height: 8),
        _SettingsCategoryCard(
          children: [
            _SettingsCategoryRow(
              icon: Icons.palette_outlined,
              title: l10n.settingsCatAppearanceTitle,
              subtitle: appearanceSubtitle,
              onTap: () => _open(context, const AppearanceSettingsScreen()),
            ),
            _SettingsCategoryRow(
              icon: Icons.auto_stories_outlined,
              title: l10n.settingsCatReadingTitle,
              subtitle: readingSubtitle,
              onTap: () => _open(context, const ReadingSettingsScreen()),
            ),
            _SettingsCategoryRow(
              icon: Icons.headphones_outlined,
              title: l10n.settingsCatAudioTitle,
              subtitle: audioSubtitle,
              onTap: () => _open(context, const AudioSettingsScreen()),
            ),
          ],
        ),
        const SizedBox(height: 20),
        _SettingsSectionHeader(title: l10n.settingsGroupDiscovery),
        const SizedBox(height: 8),
        _SettingsCategoryCard(
          children: [
            _SettingsCategoryRow(
              icon: Icons.public_outlined,
              title: l10n.settingsCatBookSourcesTitle,
              subtitle: l10n.settingsBookSourcesSummary(
                sourceSnapshot.enabled,
                sourceSnapshot.total,
              ),
              tone: sourceSnapshot.enabled > 0
                  ? _CategoryStatusTone.active
                  : _CategoryStatusTone.neutral,
              onTap: () => _open(context, const BookSourceScreen()),
            ),
            _SettingsCategoryRow(
              icon: Icons.auto_awesome_outlined,
              title: l10n.settingsCatAiTitle,
              subtitle: aiSubtitle,
              tone: aiTone,
              onTap: () => _open(context, const AiSettingsScreen()),
            ),
            _SettingsCategoryRow(
              icon: Icons.travel_explore_outlined,
              title: l10n.settingsCatWebSearchTitle,
              subtitle: webSearchSubtitle,
              tone: webSearchTone,
              onTap: () => _open(context, const WebSearchSettingsScreen()),
            ),
          ],
        ),
        const SizedBox(height: 20),
        _SettingsSectionHeader(title: l10n.settingsGroupAbout),
        const SizedBox(height: 8),
        _SettingsCategoryCard(
          children: [
            _SettingsCategoryRow(
              icon: Icons.shield_outlined,
              title: l10n.settingsCatPrivacyTitle,
              subtitle: l10n.settingsCatPrivacySubtitle,
              onTap: () => _open(context, const PrivacySettingsScreen()),
            ),
          ],
        ),
      ],
    );
  }
}

enum _CategoryStatusTone { neutral, active, warning }

class _SettingsSectionHeader extends StatelessWidget {
  const _SettingsSectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        children: [
          const VermilionSealDot(size: 7),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
                letterSpacing: 0.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsCategoryCard extends StatelessWidget {
  const _SettingsCategoryCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 0.8,
                indent: 64,
                endIndent: 16,
                color: scheme.outlineVariant.withValues(alpha: 0.7),
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _SettingsCategoryRow extends StatelessWidget {
  const _SettingsCategoryRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.tone = _CategoryStatusTone.neutral,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final _CategoryStatusTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final Color badgeBg;
    final Color badgeFg;
    final Color subtitleColor;
    switch (tone) {
      case _CategoryStatusTone.active:
        badgeBg = scheme.primaryContainer.withValues(alpha: 0.75);
        badgeFg = scheme.onPrimaryContainer;
        subtitleColor = scheme.primary;
      case _CategoryStatusTone.warning:
        badgeBg = scheme.errorContainer.withValues(alpha: 0.85);
        badgeFg = scheme.onErrorContainer;
        subtitleColor = scheme.error;
      case _CategoryStatusTone.neutral:
        badgeBg = scheme.surfaceContainerHighest.withValues(alpha: 0.75);
        badgeFg = scheme.onSurfaceVariant;
        subtitleColor = scheme.onSurfaceVariant;
    }

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: badgeBg,
                borderRadius: BorderRadius.circular(DesignTokens.radiusButton),
              ),
              child: Icon(icon, size: 20, color: badgeFg),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: subtitleColor,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
