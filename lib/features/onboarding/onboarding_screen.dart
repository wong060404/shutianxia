import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../state/settings_controller.dart';

/// Lightweight 3-step onboarding explaining ShuTianXia's local-first privacy,
/// deterministic legal sources, and optional remote BYOK AI + audiobook roadmap.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _controller = PageController();
  int _pageIndex = 0;

  static const _pages = [
    (
      icon: Icons.menu_book_outlined,
      title: '歡迎使用書天下',
      body: '純本地優先、零追蹤、免登入帳號的中文閱讀器。\n支援繁體中文與简体中文於 App 內即時切換。',
    ),
    (
      icon: Icons.verified_user_outlined,
      title: '合法來源與裝置私密儲存',
      body: '本應用不內建任何書籍，僅支援合法公版書目錄與您擁有閱讀權利的本地 EPUB / TXT / BookPack 檔案，且不破解任何 DRM。',
    ),
    (
      icon: Icons.auto_awesome_outlined,
      title: '可選 BYOK AI 與聽書預留',
      body: '可選接入您的遠端 HTTPS AI API Key 整理章節標題（不碰正文、傳送前必經明確同意）；底層亦已預留多角色有聲聽書架構。',
    ),
  ];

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
    final isLast = _pageIndex == _pages.length - 1;
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: _finish, child: const Text('略過')),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _pages.length,
                onPageChanged: (index) => setState(() => _pageIndex = index),
                itemBuilder: (_, index) {
                  final item = _pages[index];
                  return Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          item.icon,
                          size: 64,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(height: 24),
                        Text(
                          item.title,
                          style: theme.textTheme.headlineSmall,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          item.body,
                          style: theme.textTheme.bodyLarge,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('${_pageIndex + 1} / ${_pages.length}'),
                  FilledButton(
                    onPressed: () {
                      if (isLast) {
                        _finish();
                      } else {
                        _controller.nextPage(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOut,
                        );
                      }
                    },
                    child: Text(isLast ? '開始使用' : '下一步'),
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
