import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'theme/app_colors.dart';
import 'theme/app_theme.dart';
import 'router/app_router.dart';
import 'providers/notification_providers.dart';
import 'providers/auth_providers.dart';
import 'providers/sync_providers.dart';
import 'services/notification_service.dart';
import 'services/rollover_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();

  // Initialise notifications before runApp so channels are registered
  // before any notification is scheduled.
  final notificationService = NotificationService(prefs: prefs);
  await notificationService.initialise();
  await notificationService.requestPermission();

  runApp(
    ProviderScope(
      overrides: [
        // Both notification_providers.dart and services use this same provider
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
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) {
        return _ServiceStartupListener(
          child: GradientBackground(child: child ?? const SizedBox.shrink()),
        );
      },
    );
  }
}

/// Listens to auth state changes and initialises backend-dependent services
/// (sync, rollover) the moment the user becomes authenticated.
/// Runs as a transparent wrapper — no visual output.
class _ServiceStartupListener extends ConsumerStatefulWidget {
  final Widget child;
  const _ServiceStartupListener({required this.child});

  @override
  ConsumerState<_ServiceStartupListener> createState() =>
      _ServiceStartupListenerState();
}

class _ServiceStartupListenerState
    extends ConsumerState<_ServiceStartupListener> {
  bool _servicesStarted = false;

  @override
  Widget build(BuildContext context) {
    // Watch auth state — whenever it becomes authenticated, kick off services
    ref.listen<AuthState>(authProvider, (previous, next) async {
      if (next.isAuthenticated && !_servicesStarted) {
        _servicesStarted = true;
        // Kick off sync — pulls delta from backend + processes queue
        await ref.read(syncStatusProvider.notifier).initialise();
        // Kick off rollover — runs once today if not already done, then schedules tomorrow
        await ref.read(rolloverServiceProvider).initialise();
      }
      // Reset flag on sign-out so services restart on next login
      if (!next.isAuthenticated && !next.isGuest) {
        _servicesStarted = false;
      }
    });

    return widget.child;
  }
}

/// Full-screen gradient background behind every screen.
class GradientBackground extends StatelessWidget {
  final Widget child;
  const GradientBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        gradient: isDark ? AppColors.darkBackground : AppColors.lightBackground,
      ),
      child: child,
    );
  }
}