import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

// ── Route paths ───────────────────────────────────────────────────────────────

abstract class AppRoutes {
  static const String dashboard = '/';
  static const String calendar  = '/calendar';
  static const String search    = '/search';
  static const String settings  = '/settings';
  static const String taskDetail = '/task/:id';
  static const String taskNew    = '/task/new';
}

// ── Router provider ───────────────────────────────────────────────────────────

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.dashboard,
    debugLogDiagnostics: true,
    routes: [
      // Shell route — wraps all main tabs with bottom nav
      ShellRoute(
        builder: (context, state, child) {
          return MainShell(child: child);
        },
        routes: [
          GoRoute(
            path: AppRoutes.dashboard,
            builder: (context, state) => const PlaceholderScreen(label: 'Dashboard'),
          ),
          GoRoute(
            path: AppRoutes.calendar,
            builder: (context, state) => const PlaceholderScreen(label: 'Calendar'),
          ),
          GoRoute(
            path: AppRoutes.search,
            builder: (context, state) => const PlaceholderScreen(label: 'Search'),
          ),
          GoRoute(
            path: AppRoutes.settings,
            builder: (context, state) => const PlaceholderScreen(label: 'Settings'),
          ),
        ],
      ),

      // Task detail — modal, outside shell
      GoRoute(
        path: AppRoutes.taskDetail,
        pageBuilder: (context, state) => CustomTransitionPage(
          child: const PlaceholderScreen(label: 'Task Detail'),
          transitionsBuilder: (context, animation, _, child) {
            return SlideTransition(
              position: Tween(
                begin: const Offset(0, 1),
                end: Offset.zero,
              ).animate(CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
              )),
              child: child,
            );
          },
        ),
      ),

      // New task — modal, outside shell
      GoRoute(
        path: AppRoutes.taskNew,
        pageBuilder: (context, state) => CustomTransitionPage(
          child: const PlaceholderScreen(label: 'Add Task'),
          transitionsBuilder: (context, animation, _, child) {
            return SlideTransition(
              position: Tween(
                begin: const Offset(0, 1),
                end: Offset.zero,
              ).animate(CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
              )),
              child: child,
            );
          },
        ),
      ),
    ],
  );
});

// ── Main shell with bottom nav ────────────────────────────────────────────────

class MainShell extends StatelessWidget {
  final Widget child;

  const MainShell({super.key, required this.child});

  int _locationToIndex(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    if (location.startsWith(AppRoutes.calendar)) return 1;
    if (location.startsWith(AppRoutes.search))   return 2;
    if (location.startsWith(AppRoutes.settings)) return 3;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final currentIndex = _locationToIndex(context);

    return Scaffold(
      body: child,
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: currentIndex,
        onTap: (index) {
          switch (index) {
            case 0: context.go(AppRoutes.dashboard);
            case 1: context.go(AppRoutes.calendar);
            case 2: context.go(AppRoutes.search);
            case 3: context.go(AppRoutes.settings);
          }
        },
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.dashboard_outlined),
            activeIcon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.calendar_month_outlined),
            activeIcon: Icon(Icons.calendar_month),
            label: 'Calendar',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.search_outlined),
            activeIcon: Icon(Icons.search),
            label: 'Search',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.settings_outlined),
            activeIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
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
      body: Center(
        child: Text(
          label,
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ),
    );
  }
}