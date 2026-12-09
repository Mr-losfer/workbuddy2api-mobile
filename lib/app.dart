import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'state/app_state.dart';
import 'ui/pages/onboarding_page.dart';
import 'ui/pages/shell_page.dart';
import 'ui/theme/app_theme.dart';
import 'ui/widgets/brand.dart';

class WbApp extends StatefulWidget {
  const WbApp({super.key});

  @override
  State<WbApp> createState() => _WbAppState();
}

class _WbAppState extends State<WbApp> {
  final AppState _state = AppState();

  @override
  void initState() {
    super.initState();
    _state.bootstrap();
  }

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<AppState>.value(
      value: _state,
      child: Consumer<AppState>(
        builder: (context, state, _) {
          return MaterialApp(
            title: 'WorkBuddy 面板',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: state.themeMode,
            home: _resolveHome(state),
          );
        },
      ),
    );
  }

  Widget _resolveHome(AppState state) {
    if (!state.booted) return const SplashPage();
    if (state.sites.isEmpty) return const OnboardingPage();
    if (state.authFailed && !state.hasData) return const AuthPage();
    return const ShellPage();
  }
}

class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.55),
            radius: 1.25,
            colors: [
              scheme.primary.withOpacity(0.16),
              Theme.of(context).scaffoldBackgroundColor,
            ],
          ),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BrandMark(size: 64),
              const SizedBox(height: 20),
              Text('WorkBuddy 面板', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 6),
              Text('正在读取本地配置…', style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 28),
              SizedBox(
                width: 90,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: const LinearProgressIndicator(minHeight: 3),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
