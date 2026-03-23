import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'theme/app_colors.dart';
import 'theme/app_theme.dart';
import 'router/app_router.dart';
import 'providers/notification_providers.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // SharedPreferences must be initialised before runApp so it can be
  // injected synchronously into NotificationPreferencesNotifier.
  final prefs = await SharedPreferences.getInstance();

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const TaskaraApp(),
    ),
  );
}

class TaskaraApp extends ConsumerWidget {
  const TaskaraApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router    = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: 'Taskara',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode, // driven by user preference, defaults to system
      routerConfig: router,
      builder: (context, child) {
        return GradientBackground(child: child ?? const SizedBox.shrink());
      },
    );
  }
}

/// Applies the full-screen gradient background behind every screen.
/// Both light and dark variants are defined in AppColors.
class GradientBackground extends StatelessWidget {
  final Widget child;

  const GradientBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        gradient: isDark
            ? AppColors.darkBackground
            : AppColors.lightBackground,
      ),
      child: child,
    );
  }
}