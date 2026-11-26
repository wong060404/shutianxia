import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/design_tokens.dart';
import '../../app/widgets/book_cover.dart';
import '../../app/widgets/editorial_art.dart';
import '../../l10n/app_localizations.dart';
import '../../state/settings_controller.dart';

/// Polished 3-step editorial onboarding introducing ShuTianXia's local-first
/// privacy, legal sources, and reserved multi-role audiobook experience.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _controller = PageController();
  int _pageIndex = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await context.read<SettingsController>().completeOnboarding();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final disableMotion = MediaQuery.of(context).disableAnimations;

    final pages = [
      (
        visual: const BrandEmblem(size: 136),
        title: l10n.onboardingTitle1,
        body: l10n.onboardingBody1,
      ),
      (
        visual: SizedBox(
          height: 136,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Transform.rotate(
                angle: -0.07,
                alignment: Alignment.bottomRight,
                child: BookCover(
                  bookKey: 'onboarding-1',
                  title: l10n.onboardingSampleBook1,
                  width: 64,
                  height: 92,
                ),
              ),
              const SizedBox(width: 8),
              BookCover(
                bookKey: 'onboarding-2',
                title: l10n.onboardingSampleBook2,
                width: 76,
                height: 110,
              ),
              const SizedBox(width: 8),
              Transform.rotate(
                angle: 0.07,
                alignment: Alignment.bottomLeft,
                child: BookCover(
                  bookKey: 'onboarding-3',
                  title: l10n.onboardingSampleBook3,
                  width: 64,
                  height: 92,
                ),
              ),
            ],
          ),
        ),
        title: l10n.onboardingTitle2,
        body: l10n.onboardingBody2,
      ),
      (
        visual: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BrandEmblem(size: 86),
              const SizedBox(height: 8),
              const AudiobookWaveArt(height: 44),
            ],
          ),
        ),
        title: l10n.onboardingTitle3,
        body: l10n.onboardingBody3,
      ),
    ];

    final isLast = _pageIndex == pages.length - 1;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 8, top: 4),
                child: TextButton(
                  onPressed: _finish,
                  child: Text(l10n.actionSkip),
                ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: pages.length,
                onPageChanged: (index) => setState(() => _pageIndex = index),
                itemBuilder: (_, index) {
                  final item = pages[index];
                  return LayoutBuilder(
                    builder: (context, constraints) {
                      return SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 32,
                          vertical: 12,
                        ),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: (constraints.maxHeight - 24).clamp(
                              0.0,
                              double.infinity,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              item.visual,
                              const SizedBox(height: 28),
                              Text(
                                item.title,
                                style: theme.textTheme.headlineSmall,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 14),
                              Text(
                                item.body,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: List.generate(pages.length, (i) {
                      final active = i == _pageIndex;
                      return AnimatedContainer(
                        duration: disableMotion
                            ? Duration.zero
                            : DesignTokens.motionStandard,
                        curve: DesignTokens.motionCurve,
                        margin: const EdgeInsets.only(right: 6),
                        width: active ? 24 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: active ? scheme.primary : scheme.outline,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      );
                    }),
                  ),
                  FilledButton(
                    onPressed: () {
                      if (isLast) {
                        _finish();
                      } else {
                        _controller.nextPage(
                          duration: disableMotion
                              ? Duration.zero
                              : DesignTokens.motionStandard,
                          curve: DesignTokens.motionCurve,
                        );
                      }
                    },
                    child: AnimatedSwitcher(
                      duration: disableMotion
                          ? Duration.zero
                          : DesignTokens.motionFast,
                      child: Text(
                        isLast ? l10n.actionGetStarted : l10n.actionNext,
                        key: ValueKey(isLast),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
