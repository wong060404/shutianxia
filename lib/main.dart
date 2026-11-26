import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app/app.dart';
import 'app/app_container.dart';
import 'app/theme.dart';
import 'app/widgets/editorial_art.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _BootstrapApp());
}

/// Ensures startup failures surface a recoverable retry UI rather than leaving
/// a blank screen, while matching iOS LaunchScreen Xuan Paper / Pine Ink themes.
class _BootstrapApp extends StatefulWidget {
  const _BootstrapApp();

  @override
  State<_BootstrapApp> createState() => _BootstrapAppState();
}

class _BootstrapAppState extends State<_BootstrapApp> {
  AppContainer? _container;
  Object? _startupError;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    setState(() {
      _loading = true;
      _startupError = null;
    });
    try {
      final container = await AppContainer.create();
      if (!mounted) {
        container.dispose();
        return;
      }
      setState(() {
        _container = container;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _startupError = error;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _container?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final container = _container;
    if (container != null) {
      return MultiProvider(
        providers: container.providers,
        child: const ShuTianXiaApp(),
      );
    }

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(Brightness.light),
      darkTheme: buildAppTheme(Brightness.dark),
      themeMode: ThemeMode.system,
      home: Scaffold(
        body: Center(
          child: _loading
              ? const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    BrandEmblem(size: 112),
                    SizedBox(height: 20),
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    ),
                  ],
                )
              : Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline, size: 48),
                      const SizedBox(height: 12),
                      const Text('初始化本地書庫失敗'),
                      const SizedBox(height: 8),
                      Text(
                        '$_startupError',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(onPressed: _init, child: const Text('重試')),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
