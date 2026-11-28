import '../domain/models/app_settings.dart';

/// Single source of truth for ShuTianXia's bundled Google Flow editorial art,
/// cloth book covers, and handmade paper textures.
abstract final class ArtAssets {
  // Brand & Launch
  static const String appIcon = 'assets/art/brand/app_icon.webp';
  static const String launchHeroLight =
      'assets/art/brand/launch_hero_light.webp';
  static const String launchHeroDark = 'assets/art/brand/launch_hero_dark.webp';

  // Onboarding
  static const String onboardingStudy =
      'assets/art/onboarding/onboarding_1_study.webp';
  static const String onboardingDiscovery =
      'assets/art/onboarding/onboarding_2_discovery.webp';
  static const String onboardingAudio =
      'assets/art/onboarding/onboarding_3_audio.webp';

  // Empty States & Feature Banners
  static const String emptyLibrary =
      'assets/art/illustrations/empty_library.webp';
  static const String emptyDiscover =
      'assets/art/illustrations/empty_discover.webp';
  static const String audioStageBanner =
      'assets/art/illustrations/audio_stage_banner.webp';
  static const String aiOrganizeBanner =
      'assets/art/illustrations/ai_organize_banner.webp';

  // 6 Woven Cloth Book Cover Textures (aligned 1-to-1 with DesignTokens.clothPalettes)
  static const List<String> clothCovers = [
    'assets/art/covers/cover_slate_indigo.webp',
    'assets/art/covers/cover_deep_pine.webp',
    'assets/art/covers/cover_antique_ochre.webp',
    'assets/art/covers/cover_charcoal_ink.webp',
    'assets/art/covers/cover_claret_umber.webp',
    'assets/art/covers/cover_muted_teal.webp',
  ];

  // Authentic Reader Paper Grain Textures
  static const String paperXuan = 'assets/art/textures/paper_xuan.webp';
  static const String paperSepia = 'assets/art/textures/paper_sepia.webp';
  static const String paperSage = 'assets/art/textures/paper_sage.webp';

  static String clothCoverForKey(String key) {
    var hash = 0;
    for (final unit in key.codeUnits) {
      hash = (hash * 31 + unit) & 0x7FFFFFFF;
    }
    return clothCovers[hash % clothCovers.length];
  }

  static String? paperTextureFor(ReaderTheme theme) {
    return switch (theme) {
      ReaderTheme.paper => paperXuan,
      ReaderTheme.sepia => paperSepia,
      ReaderTheme.sage => paperSage,
      ReaderTheme.night => null,
    };
  }
}
