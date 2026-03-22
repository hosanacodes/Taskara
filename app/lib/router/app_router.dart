import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

// ── Route paths ───────────────────────────────────────────────────────────────

abstract class AppRoutes {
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

  // Helpers to build concrete paths
  static String taskDetailPath(String id)  => '/task/$id';
  static String taskEditPath(String id)    => '/task/$id/edit';
}

// ── Router provider ───────────────────────────────────────────────────────────

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.dashboard,
    debugLogDiagnostics: true,
    routes: [

      // ── Outer shell — bottom nav persists across all 4 tabs ───────────────
      ShellRoute(
        builder: (context, state, child) => MainShell(child: child),
        routes: [

          // Dashboard
          GoRoute(
            path: AppRoutes.dashboard,
            pageBuilder: (context, state) => _fadeTransition(
              state,
              const PlaceholderScreen(label: 'Dashboard'),
            ),
          ),

          // Calendar shell — has its own nested shell for Day/Week/Month
          ShellRoute(
            builder: (context, state, child) => CalendarShell(child: child),
            routes: [
              GoRoute(
                path: AppRoutes.calendarDay,
                pageBuilder: (context, state) => _horizontalSlide(
                  state,
                  const PlaceholderScreen(label: 'Day View'),
                ),
              ),
              GoRoute(
                path: AppRoutes.calendarWeek,
                pageBuilder: (context, state) => _horizontalSlide(
                  state,
                  const PlaceholderScreen(label: 'Week View'),
                ),
              ),
              GoRoute(
                path: AppRoutes.calendarMonth,
                pageBuilder: (context, state) => _horizontalSlide(
                  state,
                  const PlaceholderScreen(label: 'Month View'),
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
              const PlaceholderScreen(label: 'Search'),
            ),
          ),

          // Settings
          GoRoute(
            path: AppRoutes.settings,
            pageBuilder: (context, state) => _fadeTransition(
              state,
              const PlaceholderScreen(label: 'Settings'),
            ),
          ),
        ],
      ),

      // ── Task Detail — modal slide-up, outside shell ───────────────────────
      GoRoute(
        path: AppRoutes.taskDetail,
        pageBuilder: (context, state) {
          final taskId = state.pathParameters['id']!;
          return _slideUpModal(
            state,
            PlaceholderScreen(label: 'Task Detail — $taskId'),
          );
        },
      ),

      // ── New Task — modal slide-up, outside shell ──────────────────────────
      GoRoute(
        path: AppRoutes.taskNew,
        pageBuilder: (context, state) => _slideUpModal(
          state,
          const PlaceholderScreen(label: 'Add Task'),
        ),
      ),

      // ── Edit Task — modal slide-up, outside shell ─────────────────────────
      GoRoute(
        path: AppRoutes.taskEdit,
        pageBuilder: (context, state) {
          final taskId = state.pathParameters['id']!;
          return _slideUpModal(
            state,
            PlaceholderScreen(label: 'Edit Task — $taskId'),
          );
        },
      ),
    ],
  );
});

// ── Page transition helpers ───────────────────────────────────────────────────

/// Fade — used for bottom nav tab switching.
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

/// Slide up from bottom — used for task detail and task form modals.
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

  /// FAB is visible on Dashboard (index 0) and Calendar (index 1) only.
  bool _showFab(int index) => index == 0 || index == 1;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location     = GoRouterState.of(context).matchedLocation;
    final currentIndex = _locationToIndex(location);
    final isDark       = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBody: true, // lets content flow under the glass nav bar
      body: child,

      // ── Glass FAB ──────────────────────────────────────────────────────────
      floatingActionButton: _showFab(currentIndex)
          ? _GlassFab(
              onTap: () => context.push(AppRoutes.taskNew),
            )
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,

      // ── Glass bottom nav bar ───────────────────────────────────────────────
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

// ── Glass bottom nav bar widget ───────────────────────────────────────────────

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
    _NavTab(label: 'Dashboard', icon: Icons.dashboard_outlined,      activeIcon: Icons.dashboard),
    _NavTab(label: 'Calendar',  icon: Icons.calendar_month_outlined,  activeIcon: Icons.calendar_month),
    _NavTab(label: 'Search',    icon: Icons.search_outlined,           activeIcon: Icons.search),
    _NavTab(label: 'Settings',  icon: Icons.settings_outlined,         activeIcon: Icons.settings),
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
          padding: EdgeInsets.only(
            top: 8,
            bottom: bottomPad + 8,
          ),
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

// ── Calendar shell — nested shell with Day / Week / Month top tabs ────────────

class CalendarShell extends StatelessWidget {
  final Widget child;

  const CalendarShell({super.key, required this.child});

  int _pathToIndex(String location) {
    if (location.startsWith('/calendar/week'))  return 1;
    if (location.startsWith('/calendar/month')) return 2;
    return 0; // day is default
  }

  @override
  Widget build(BuildContext context) {
    final location     = GoRouterState.of(context).matchedLocation;
    final currentIndex = _pathToIndex(location);
    final isDark       = Theme.of(context).brightness == Brightness.dark;

    return Column(
      children: [
        // ── Calendar top tab strip ─────────────────────────────────────────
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
        // ── Sub-view content ───────────────────────────────────────────────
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
                  color: isActive
                      ? _accent.withOpacity(0.15)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isActive
                        ? _accent.withOpacity(0.6)
                        : Colors.transparent,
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

// ── Placeholder screen — replaced as each screen is built ────────────────────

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