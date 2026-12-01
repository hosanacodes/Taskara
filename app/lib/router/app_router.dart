import 'dart:ui';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/auth_providers.dart';

// ── Auth screens ──────────────────────────────────────────────────────────────
import '../screens/auth/splash_screen.dart';
import '../screens/auth/login_screen.dart';
import '../screens/auth/register_screen.dart';

// ── App screens ───────────────────────────────────────────────────────────────
import '../screens/dashboard/dashboard_screen.dart';
import '../screens/calendar/day_view_screen.dart';
import '../screens/calendar/week_view_screen.dart';
import '../screens/calendar/month_view_screen.dart';
import '../screens/task/task_detail_screen.dart';
import '../screens/task/task_form_screen.dart';
import '../screens/search/search_screen.dart';
import '../screens/settings/settings_screen.dart';

// ── Debug-only screens ────────────────────────────────────────────────────────
import '../screens/dev/design_preview_screen.dart';

// ── Route paths ───────────────────────────────────────────────────────────────

abstract class AppRoutes {
  // Auth screens — outside the shell, no bottom nav
  static const String splash         = '/splash';
  static const String login          = '/login';
  static const String register       = '/register';
  static const String forgotPassword = '/forgot-password';

  // Bottom nav tabs
  static const String dashboard  = '/';
  static const String calendar   = '/calendar';
  static const String search     = '/search';
  static const String settings   = '/settings';

  // Calendar sub-views (nested under /calendar)
  static const String calendarDay   = '/calendar/day';
  static const String calendarWeek  = '/calendar/week';
  static const String calendarMonth = '/calendar/month';

  // Task screens — modals, outside the shell
  static const String taskDetail = '/task/:id';
  static const String taskNew    = '/task/new';
  static const String taskEdit   = '/task/:id/edit';

  // Redesign preview — registered in debug builds only
  static const String designPreview = '/design-preview';

  // Helpers to build concrete paths
  static String taskDetailPath(String id) => '/task/$id';
  static String taskEditPath(String id)   => '/task/$id/edit';

  // Routes that don't require authentication
  static const List<String> publicRoutes = [
    splash,
    login,
    register,
    forgotPassword,
  ];
}

// ── Router notifier — bridges Riverpod auth state → GoRouter refresh ─────────
//
// Extends ChangeNotifier so GoRouter's refreshListenable can trigger a
// redirect re-evaluation whenever auth state changes.

class _RouterNotifier extends ChangeNotifier {
  final Ref _ref;

  _RouterNotifier(this._ref) {
    // Re-run redirect every time auth state changes
    _ref.listen<AuthState>(authStateProvider, (_, __) {
      notifyListeners();
    });
  }

  /// Called by GoRouter on every navigation attempt and on every notifyListeners().
  String? redirect(BuildContext context, GoRouterState state) {
    // The debug-only preview is exempt from the auth guard
    if (kDebugMode && state.matchedLocation == AppRoutes.designPreview) {
      return null;
    }

    final authState = _ref.read(authStateProvider);
    final location  = state.matchedLocation;

    final isLoading          = authState.status == AuthStatus.loading;
    final isFullyAuthed      = authState.status == AuthStatus.authenticated;
    final isGuestOrAuthed    = isFullyAuthed || authState.status == AuthStatus.guest;
    final isOnPublicRoute    = AppRoutes.publicRoutes.any(
      (r) => location.startsWith(r),
    );

    // 1. Auth still resolving — hold on splash unless already there
    if (isLoading && location != AppRoutes.splash) {
      return AppRoutes.splash;
    }

    // 2. Fully authenticated users have no reason to be on login/register
    //    → push to dashboard. Guests are allowed through so they can sign up.
    //    Splash handles its own navigation so we skip it to avoid a redirect loop.
    if (isFullyAuthed && isOnPublicRoute && location != AppRoutes.splash) {
      return AppRoutes.dashboard;
    }

    // 3. Unauthenticated user on a protected route → send to login
    if (!isGuestOrAuthed && !isLoading && !isOnPublicRoute) {
      return AppRoutes.login;
    }

    // No redirect needed
    return null;
  }
}

// ── Router provider ───────────────────────────────────────────────────────────

final appRouterProvider = Provider<GoRouter>((ref) {
  final notifier = _RouterNotifier(ref);

  return GoRouter(
    // Start on splash — it resolves auth and navigates from there
    initialLocation: AppRoutes.splash,
    debugLogDiagnostics: true,

    // Refresh router whenever auth state changes
    refreshListenable: notifier,

    // Auth guard
    redirect: notifier.redirect,

    routes: [

      // ── Debug only — redesign preview ─────────────────────────────────────
      if (kDebugMode)
        GoRoute(
          path: AppRoutes.designPreview,
          pageBuilder: (context, state) => _fadeTransition(
            state,
            const DesignPreviewScreen(),
          ),
        ),

      // ── Auth screens — no shell, no bottom nav ────────────────────────────

      GoRoute(
        path: AppRoutes.splash,
        pageBuilder: (context, state) => _fadeTransition(
          state,
          const SplashScreen(),
        ),
      ),

      GoRoute(
        path: AppRoutes.login,
        pageBuilder: (context, state) => _fadeTransition(
          state,
          const LoginScreen(),
        ),
      ),

      GoRoute(
        path: AppRoutes.register,
        pageBuilder: (context, state) => _slideUpModal(
          state,
          const RegisterScreen(),
        ),
      ),

      // Forgot password — implement in Step 10
      GoRoute(
        path: AppRoutes.forgotPassword,
        pageBuilder: (context, state) => _slideUpModal(
          state,
          const PlaceholderScreen(label: 'Forgot Password'),
        ),
      ),

      // ── Outer shell — bottom nav persists across all 4 tabs ───────────────
      ShellRoute(
        builder: (context, state, child) => MainShell(child: child),
        routes: [

          // Dashboard
          GoRoute(
            path: AppRoutes.dashboard,
            pageBuilder: (context, state) => _fadeTransition(
              state,
              const DashboardScreen(),
            ),
          ),

          // Calendar shell — nested shell for Day/Week/Month
          ShellRoute(
            builder: (context, state, child) => CalendarShell(child: child),
            routes: [
              GoRoute(
                path: AppRoutes.calendarDay,
                pageBuilder: (context, state) => _horizontalSlide(
                  state,
                  const DayViewScreen(),
                ),
              ),
              GoRoute(
                path: AppRoutes.calendarWeek,
                pageBuilder: (context, state) => _horizontalSlide(
                  state,
                  const WeekViewScreen(),
                ),
              ),
              GoRoute(
                path: AppRoutes.calendarMonth,
                pageBuilder: (context, state) => _horizontalSlide(
                  state,
                  const MonthViewScreen(),
                ),
              ),
            ],
          ),

          // Redirect /calendar → /calendar/day
          GoRoute(
            path: AppRoutes.calendar,
            redirect: (context, state) => AppRoutes.calendarDay,
          ),

          // Search
          GoRoute(
            path: AppRoutes.search,
            pageBuilder: (context, state) => _fadeTransition(
              state,
              const SearchScreen(),
            ),
          ),

          // Settings
          GoRoute(
            path: AppRoutes.settings,
            pageBuilder: (context, state) => _fadeTransition(
              state,
              const SettingsScreen(),
            ),
          ),
        ],
      ),

      // ── Task screens — modal slide-up, outside shell ──────────────────────

      // /task/new must come BEFORE /task/:id to prevent "new" matching as an id
      GoRoute(
        path: AppRoutes.taskNew,
        pageBuilder: (context, state) => _slideUpModal(
          state,
          const TaskFormScreen(),
        ),
      ),

      // Task detail is primarily opened via TaskDetailScreen.show(context, id)
      // as a draggable bottom sheet. This route is kept only as a deep-link
      // fallback — it renders the full-screen variant.
      GoRoute(
        path: AppRoutes.taskDetail,
        pageBuilder: (context, state) {
          final taskId = state.pathParameters['id']!;
          return _fadeTransition(
            state,
            TaskDetailScreen(taskId: taskId),
          );
        },
      ),

      GoRoute(
        path: AppRoutes.taskEdit,
        pageBuilder: (context, state) {
          final taskId = state.pathParameters['id']!;
          return _slideUpModal(
            state,
            TaskFormScreen(taskId: taskId),
          );
        },
      ),
    ],
  );
});

// ── Page transition helpers ───────────────────────────────────────────────────

/// Fade — used for bottom nav tab switching and auth screen transitions.
CustomTransitionPage<void> _fadeTransition(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 200),
    transitionsBuilder: (context, animation, _, child) {
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeIn),
        child: child,
      );
    },
  );
}

/// Horizontal slide — used for Day / Week / Month switching inside Calendar.
CustomTransitionPage<void> _horizontalSlide(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 250),
    transitionsBuilder: (context, animation, _, child) {
      return SlideTransition(
        position: Tween(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
        child: child,
      );
    },
  );
}

/// Slide up from bottom — used for task modals and register/forgot-password.
CustomTransitionPage<void> _slideUpModal(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    fullscreenDialog: true,
    child: child,
    transitionDuration: const Duration(milliseconds: 350),
    transitionsBuilder: (context, animation, _, child) {
      return SlideTransition(
        position: Tween(
          begin: const Offset(0, 1),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
        child: child,
      );
    },
  );
}

// ── Main shell — bottom nav + FAB ─────────────────────────────────────────────

class MainShell extends ConsumerWidget {
  final Widget child;

  const MainShell({super.key, required this.child});

  int _locationToIndex(String location) {
    if (location.startsWith('/calendar')) return 1;
    if (location.startsWith('/search'))   return 2;
    if (location.startsWith('/settings')) return 3;
    return 0;
  }

  bool _showFab(int index) => index == 0 || index == 1;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location     = GoRouterState.of(context).matchedLocation;
    final currentIndex = _locationToIndex(location);
    final isDark       = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBody: true,
      body: child,
      floatingActionButton: _showFab(currentIndex)
          ? _GlassFab(onTap: () => context.push(AppRoutes.taskNew))
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      bottomNavigationBar: _GlassBottomNav(
        currentIndex: currentIndex,
        isDark: isDark,
        onTap: (index) {
          switch (index) {
            case 0: context.go(AppRoutes.dashboard);
            case 1: context.go(AppRoutes.calendarDay);
            case 2: context.go(AppRoutes.search);
            case 3: context.go(AppRoutes.settings);
          }
        },
      ),
    );
  }
}

// ── Glass bottom nav bar ──────────────────────────────────────────────────────

class _GlassBottomNav extends StatelessWidget {
  final int currentIndex;
  final bool isDark;
  final ValueChanged<int> onTap;

  const _GlassBottomNav({
    required this.currentIndex,
    required this.isDark,
    required this.onTap,
  });

  static const _tabs = [
    _NavTab(label: 'Dashboard', icon: Icons.dashboard_outlined,     activeIcon: Icons.dashboard),
    _NavTab(label: 'Calendar',  icon: Icons.calendar_month_outlined, activeIcon: Icons.calendar_month),
    _NavTab(label: 'Search',    icon: Icons.search_outlined,          activeIcon: Icons.search),
    _NavTab(label: 'Settings',  icon: Icons.settings_outlined,        activeIcon: Icons.settings),
  ];

  static const _accent = Color(0xFF7C4DFF);

  @override
  Widget build(BuildContext context) {
    final fillOpacity   = isDark ? 0.08 : 0.25;
    final borderOpacity = isDark ? 0.15 : 0.40;
    final bottomPad     = MediaQuery.of(context).padding.bottom;

    return ClipRRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(fillOpacity),
            border: Border(
              top: BorderSide(
                color: Colors.white.withOpacity(borderOpacity),
                width: 1.5,
              ),
            ),
          ),
          padding: EdgeInsets.only(top: 8, bottom: bottomPad + 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: List.generate(_tabs.length, (i) {
              final tab      = _tabs[i];
              final isActive = i == currentIndex;

              return GestureDetector(
                onTap: () => onTap(i),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isActive ? tab.activeIcon : tab.icon,
                        color: isActive ? _accent : Colors.grey,
                        size: 24,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tab.label,
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5,
                          color: isActive ? _accent : Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _NavTab {
  final String label;
  final IconData icon;
  final IconData activeIcon;

  const _NavTab({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });
}

// ── Glass FAB ─────────────────────────────────────────────────────────────────

class _GlassFab extends StatelessWidget {
  final VoidCallback onTap;

  const _GlassFab({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: const Color(0xFF7C4DFF),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF7C4DFF).withOpacity(0.4),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: const Icon(Icons.add, color: Colors.white, size: 28),
      ),
    );
  }
}

// ── Calendar shell ────────────────────────────────────────────────────────────

class CalendarShell extends StatelessWidget {
  final Widget child;

  const CalendarShell({super.key, required this.child});

  int _pathToIndex(String location) {
    if (location.startsWith('/calendar/week'))  return 1;
    if (location.startsWith('/calendar/month')) return 2;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final location     = GoRouterState.of(context).matchedLocation;
    final currentIndex = _pathToIndex(location);
    final isDark       = Theme.of(context).brightness == Brightness.dark;

    return Column(
      children: [
        _CalendarTabStrip(
          currentIndex: currentIndex,
          isDark: isDark,
          onTap: (index) {
            switch (index) {
              case 0: context.go(AppRoutes.calendarDay);
              case 1: context.go(AppRoutes.calendarWeek);
              case 2: context.go(AppRoutes.calendarMonth);
            }
          },
        ),
        Expanded(child: child),
      ],
    );
  }
}

// ── Calendar top tab strip ────────────────────────────────────────────────────

class _CalendarTabStrip extends StatelessWidget {
  final int currentIndex;
  final bool isDark;
  final ValueChanged<int> onTap;

  const _CalendarTabStrip({
    required this.currentIndex,
    required this.isDark,
    required this.onTap,
  });

  static const _labels = ['Day', 'Week', 'Month'];
  static const _accent  = Color(0xFF7C4DFF);

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;

    return Padding(
      padding: EdgeInsets.only(top: topPad + 8, left: 20, right: 20, bottom: 4),
      child: Row(
        children: List.generate(_labels.length, (i) {
          final isActive = i == currentIndex;
          return Expanded(
            child: GestureDetector(
              onTap: () => onTap(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 4),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: isActive ? _accent.withOpacity(0.15) : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isActive ? _accent.withOpacity(0.6) : Colors.transparent,
                    width: 1.5,
                  ),
                ),
                child: Text(
                  _labels[i],
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: isActive
                        ? _accent
                        : (isDark ? Colors.white60 : Colors.black54),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

// ── Placeholder screen — only Forgot Password remains until Step 10 ───────────

class PlaceholderScreen extends StatelessWidget {
  final String label;

  const PlaceholderScreen({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Center(
        child: Text(
          label,
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ),
    );
  }
}