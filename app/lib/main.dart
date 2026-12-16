import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart' show GoRouter;
import 'package:shared_preferences/shared_preferences.dart';
import 'theme/app_colors.dart';
import 'theme/app_theme.dart';
import 'router/app_router.dart';
import 'providers/notification_permission_providers.dart';
import 'providers/notification_providers.dart';
import 'providers/auth_providers.dart';
import 'providers/sync_providers.dart';
import 'providers/task_providers.dart'
    show dashboardClockProvider, eventSeriesRunnerProvider;
import 'screens/task/task_detail_screen.dart';
import 'screens/task/task_form_sheet.dart' show readTaskNow;
import 'services/notification_service.dart';
import 'services/reminder_scheduler.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();

  // Initialise notifications before runApp so channels are registered
  // before any notification is scheduled.
  final notificationService = NotificationService();
  await notificationService.initialise();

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

/// Listens to auth state changes and initialises the backend-dependent service
/// (sync) the moment the user becomes authenticated.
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

  StreamSubscription<String>? _tapSubscription;
  late final GoRouter _router = ref.read(appRouterProvider);

  /// The task a tapped reminder named, until the app can show it.
  String? _pendingTaskId;

  /// The last tap taken up, since the app's start and the tap stream can both
  /// report one tap.
  ({String id, DateTime at})? _lastTap;

  @override
  void initState() {
    super.initState();
    _tapSubscription = NotificationService.onTap.listen(_onNotificationTap);
    _router.routerDelegate.addListener(_onRouteChanged);
    _router.routerDelegate.addListener(_askPastSignIn);
    _readLaunchNotification();
    // The owner may be known already.
    _syncReminders(null, ref.read(authProvider));
  }

  @override
  void dispose() {
    _tapSubscription?.cancel();
    _router.routerDelegate.removeListener(_onRouteChanged);
    _router.routerDelegate.removeListener(_askPastSignIn);
    super.dispose();
  }

  // ── Reminders ─────────────────────────────────────────────────────────────

  /// Reminder notifications follow whose tasks the app shows: scheduled for the
  /// owner once there is one (start, sign-in, sign-up, guest), cancelled on
  /// sign-out.
  /// The owner's repeating events move on then too.
  void _syncReminders(AuthState? previous, AuthState next) {
    bool known(AuthState? state) =>
        state != null && (state.isAuthenticated || state.isGuest);

    final scheduler = ref.read(reminderSchedulerProvider);
    if (known(next) && (!known(previous) || previous?.userId != next.userId)) {
      unawaited(scheduler.rescheduleAll());
      _createNextEvents();
    } else if (next.status == AuthStatus.unauthenticated && known(previous)) {
      unawaited(scheduler.cancelAll());
    }
  }

  // ── Repeating events ──────────────────────────────────────────────────────

  void _createNextEvents() =>
      unawaited(ref.read(eventSeriesRunnerProvider).run());

  // ── Notification permission ───────────────────────────────────────────────

  bool _permissionChecked = false;

  /// Asks for the notification permission, if it never has, the first time in
  /// this run that the app is past its splash and sign-in screens.
  void _askPastSignIn() {
    if (_permissionChecked) return;
    // The router tells of a change while it builds.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _permissionChecked || !_pastSignIn) return;
      _permissionChecked = true;
      unawaited(ref.read(notificationPermissionProvider.notifier).askOnce());
    });
  }

  // ── Taps ──────────────────────────────────────────────────────────────────

  /// A tap that started the app arrives as launch details, not on the stream.
  Future<void> _readLaunchNotification() async {
    try {
      final payload = await ref.read(notificationServiceProvider).launchPayload();
      // The app opens on the dashboard by itself.
      if (payload == null || payload == _digestPayload) return;
      _onNotificationTap(payload);
    } catch (_) {
      // The app opens as it would have without the notification.
    }
  }

  static const _digestPayload = 'digest';

  /// "task:<id>" and "overdue:<id>" open that task once the app is ready, and
  /// "digest" shows the dashboard; any other payload does nothing here.
  void _onNotificationTap(String payload) {
    if (payload == _digestPayload) {
      if (_pastSignIn) _router.go(AppRoutes.dashboard);
      return;
    }
    final prefix =
        ['task:', 'overdue:'].where(payload.startsWith).firstOrNull;
    if (prefix == null) return;
    final id = payload.substring(prefix.length);
    if (id.isEmpty) return;

    final now = DateTime.now();
    final last = _lastTap;
    if (last != null &&
        last.id == id &&
        now.difference(last.at) < const Duration(seconds: 3)) {
      return;
    }
    _lastTap = (id: id, at: now);
    _pendingTaskId = id;
    _openPendingTask();
  }

  /// Whether someone is signed in or a guest, and the app is past its splash and
  /// sign-in screens.
  bool get _pastSignIn {
    final auth = ref.read(authProvider);
    if (!auth.isAuthenticated && !auth.isGuest) return false;
    final location = _router.routerDelegate.currentConfiguration.uri.path;
    return !AppRoutes.publicRoutes.any(location.startsWith);
  }

  void _onRouteChanged() {
    // The router tells of a change while it builds, when nothing may be pushed.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _openPendingTask();
    });
  }

  /// Opens the pending task's sheet once the navigator exists and the app is
  /// past its splash and sign-in screens, which is when the dashboard shows.
  void _openPendingTask() {
    final taskId = _pendingTaskId;
    if (taskId == null) return;

    final context = ref.read(rootNavigatorKeyProvider).currentContext;
    if (context == null) return;
    if (!_pastSignIn) return;

    _pendingTaskId = null;
    unawaited(_openTask(context, taskId));
  }

  /// A task that no longer exists opens nothing.
  Future<void> _openTask(BuildContext context, String taskId) async {
    try {
      final task = await readTaskNow(context, taskId);
      if (task == null || !context.mounted) return;
      await TaskDetailScreen.show(context, taskId);
    } catch (_) {
      // Nothing to show; the app stays where it is.
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthState>(authProvider, _syncReminders);

    // Every minute while the app is open, and when it returns to the
    // foreground.
    ref.listen<DateTime>(
      dashboardClockProvider,
      (previous, next) => _createNextEvents(),
    );
    // A sync that has finished may have brought an event that is over.
    ref.listen<SyncState>(syncStatusProvider, (previous, next) {
      if (previous?.status == SyncStatus.syncing &&
          next.status != SyncStatus.syncing) {
        _createNextEvents();
      }
    });

    // Watch auth state — whenever it becomes authenticated, kick off services
    ref.listen<AuthState>(authProvider, (previous, next) async {
      if (next.isAuthenticated && !_servicesStarted) {
        _servicesStarted = true;
        // Kick off sync — pulls delta from backend + processes queue
        await ref.read(syncStatusProvider.notifier).initialise();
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