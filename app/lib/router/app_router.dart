import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/auth_providers.dart';
import '../providers/calendar_providers.dart';
import '../theme/taskara_metrics.dart';
import '../widgets/taskara/calendar/calendar_header.dart';
import '../widgets/taskara/status_bar_strip.dart';
import '../widgets/taskara/taskara_auth_widgets.dart';
import '../widgets/taskara/taskara_background.dart';
import '../widgets/taskara/taskara_bottom_nav.dart';
import '../widgets/taskara/taskara_fab.dart';

// ── Auth screens ──────────────────────────────────────────────────────────────
import '../screens/auth/splash_screen.dart';
import '../screens/auth/login_screen.dart';
import '../screens/auth/email_login_screen.dart';
import '../screens/auth/register_screen.dart';

// ── App screens ───────────────────────────────────────────────────────────────
import '../screens/dashboard/dashboard_screen.dart';
import '../screens/dashboard/dashboard_task_list_screen.dart';
import '../screens/calendar/calendar_day_view.dart';
import '../screens/calendar/calendar_month_view.dart';
import '../screens/calendar/calendar_week_view.dart';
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
  static const String loginEmail     = '/login/email';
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

  // Opened from the dashboard, outside the shell
  static const String overdueList = '/overdue';
  static const String needsAttentionList = '/needs-attention';
  static const String recurringList = '/recurring';

  // Task screens — modals, outside the shell
  static const String taskDetail = '/task/:id';
  static const String taskNew    = '/task/new';
  static const String taskEdit   = '/task/:id/edit';

  // Redesign preview — registered in debug builds only
  static const String designPreview = '/design-preview';

  // Helpers to build concrete paths
  static String taskDetailPath(String id) => '/task/$id';
  static String taskEditPath(String id)   => '/task/$id/edit';

  /// The new task form with [day] as its due date.
  static String taskNewDuePath(DateTime day) =>
      '$taskNew?due=${formatCalendarDate(day)}';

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

  // The calendar routes' optional `date=YYYY-MM-DD` sets the selected day. The
  // query is then dropped, so that nothing applies it a second time. A value
  // that is not a date leaves the day as it is.
  String? takeDateQuery(BuildContext context, GoRouterState state) {
    final query = state.uri.queryParameters;
    if (!query.containsKey('date')) return null;
    final day = parseCalendarDate(query['date']);
    if (day != null) {
      // A redirect can run while widgets build, when providers cannot change.
      Future.microtask(
        () => ref.read(calendarSelectedDayProvider.notifier).select(day),
      );
    }
    return state.matchedLocation;
  }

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
        pageBuilder: (context, state) => _authPage(
          TaskaraAuthScreen.welcome,
          _fadeTransition(state, const LoginScreen()),
        ),
      ),

      // The email form, opened from the welcome screen. Public like /login, as
      // the redirect matches routes by prefix.
      GoRoute(
        path: AppRoutes.loginEmail,
        pageBuilder: (context, state) => _authPage(
          TaskaraAuthScreen.signIn,
          _horizontalSlide(state, const EmailLoginScreen()),
        ),
      ),

      GoRoute(
        path: AppRoutes.register,
        pageBuilder: (context, state) => _authPage(
          TaskaraAuthScreen.createAccount,
          _slideUpModal(state, const RegisterScreen()),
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
            pageBuilder: (context, state) => _tabPage(
              state,
              const DashboardScreen(),
            ),
          ),

          // Calendar shell — nested shell for Day/Week/Month
          ShellRoute(
            pageBuilder: (context, state, child) => _tabPage(
              state,
              CalendarShell(child: child),
            ),
            routes: [
              GoRoute(
                path: AppRoutes.calendarDay,
                redirect: takeDateQuery,
                pageBuilder: (context, state) => _horizontalSlide(
                  state,
                  _underHeader(const CalendarDayView()),
                ),
              ),
              GoRoute(
                path: AppRoutes.calendarWeek,
                redirect: takeDateQuery,
                pageBuilder: (context, state) => _horizontalSlide(
                  state,
                  _underHeader(const CalendarWeekView()),
                ),
              ),
              GoRoute(
                path: AppRoutes.calendarMonth,
                redirect: takeDateQuery,
                // It scrolls as a whole, so it leaves the room itself.
                pageBuilder: (context, state) => _horizontalSlide(
                  state,
                  const CalendarMonthView(),
                ),
              ),
            ],
          ),

          // Redirect /calendar → /calendar/day, keeping a date query
          GoRoute(
            path: AppRoutes.calendar,
            redirect: (context, state) =>
                state.uri.replace(path: AppRoutes.calendarDay).toString(),
          ),

          // Search
          GoRoute(
            path: AppRoutes.search,
            pageBuilder: (context, state) => _tabPage(
              state,
              const SearchScreen(),
            ),
          ),

          // Settings
          GoRoute(
            path: AppRoutes.settings,
            pageBuilder: (context, state) => _tabPage(
              state,
              const SettingsScreen(),
            ),
          ),
        ],
      ),

      // ── Dashboard lists — pushed from the dashboard, no bottom nav ────────
      GoRoute(
        path: AppRoutes.overdueList,
        pageBuilder: (context, state) => _horizontalSlide(
          state,
          const DashboardTaskListScreen(list: DashboardTaskList.overdue),
        ),
      ),
      GoRoute(
        path: AppRoutes.needsAttentionList,
        pageBuilder: (context, state) => _horizontalSlide(
          state,
          const DashboardTaskListScreen(
            list: DashboardTaskList.needsAttention,
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.recurringList,
        pageBuilder: (context, state) => _horizontalSlide(
          state,
          const DashboardTaskListScreen(list: DashboardTaskList.recurring),
        ),
      ),

      // ── Task screens — modal slide-up, outside shell ──────────────────────

      // /task/new must come BEFORE /task/:id to prevent "new" matching as an id
      GoRoute(
        path: AppRoutes.taskNew,
        pageBuilder: (context, state) => _slideUpModal(
          state,
          TaskFormScreen(
            // Set by the Calendar's add button.
            initialDueDate: parseCalendarDate(state.uri.queryParameters['due']),
          ),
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

/// The page of an auth route. Between two auth screens it runs their own
/// transitions; over any other screen, and back to one, it moves as
/// [otherwise] does.
TaskaraAuthPage _authPage(
  TaskaraAuthScreen screen,
  CustomTransitionPage<void> otherwise,
) {
  return TaskaraAuthPage(
    key: otherwise.key,
    screen: screen,
    transitionDuration: otherwise.transitionDuration,
    reverseTransitionDuration: otherwise.reverseTransitionDuration,
    transitionsBuilder: otherwise.transitionsBuilder,
    fullscreenDialog: otherwise.fullscreenDialog,
    child: otherwise.child,
  );
}

/// A bottom nav tab's page. It appears at once, so the tab it replaces is
/// removed in the same frame and is never kept alive beside it.
NoTransitionPage<void> _tabPage(GoRouterState state, Widget child) {
  return NoTransitionPage<void>(key: state.pageKey, child: child);
}

/// Fade — used for the splash, welcome and deep-linked task detail screens.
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
    final bottomInset  = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBody: true,
      body: child,
      floatingActionButton: _showFab(currentIndex)
          ? TaskaraFab(
              // On the Calendar the new task is due on the selected day.
              onTap: () => context.push(
                currentIndex == 1
                    ? AppRoutes.taskNewDuePath(
                        ref.read(calendarSelectedDayProvider),
                      )
                    : AppRoutes.taskNew,
              ),
            )
          : null,
      floatingActionButtonLocation: const _FabLocation(),
      // In the Scaffold's nav slot, so the tab screens are told what it covers.
      bottomNavigationBar: MediaQuery.withClampedTextScaling(
        minScaleFactor: TaskaraMetrics.minTextScale,
        maxScaleFactor: TaskaraMetrics.maxTextScale,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            TaskaraMetrics.navBarInset,
            0,
            TaskaraMetrics.navBarInset,
            TaskaraMetrics.navBarInset + bottomInset,
          ),
          child: TaskaraBottomNav(
            currentIndex: currentIndex,
            onTap: (index) {
              switch (index) {
                case 0: context.go(AppRoutes.dashboard);
                case 1: context.go(AppRoutes.calendarDay);
                case 2: context.go(AppRoutes.search);
                case 3: context.go(AppRoutes.settings);
              }
            },
          ),
        ),
      ),
    );
  }
}

/// Puts the add button where the mockup does: a set distance from the right
/// edge, and from the bottom edge above the system inset.
class _FabLocation extends FloatingActionButtonLocation {
  const _FabLocation();

  @override
  Offset getOffset(ScaffoldPrelayoutGeometry geometry) {
    final button = geometry.floatingActionButtonSize;
    return Offset(
      geometry.scaffoldSize.width - button.width - TaskaraMetrics.fabRight,
      geometry.scaffoldSize.height -
          button.height -
          TaskaraMetrics.fabBottom -
          geometry.minViewPadding.bottom,
    );
  }
}

// ── Calendar shell ────────────────────────────────────────────────────────────

/// A calendar view that starts under the header: its page begins level with
/// it, as every page in [CalendarShell] does.
Widget _underHeader(Widget view) => Padding(
      padding: const EdgeInsets.only(top: TaskaraMetrics.calendarViewTop),
      child: view,
    );

/// The page every calendar view sits in: the background, the header with the
/// month and the view switch, and the view under it.
///
/// A view's page starts level with the header and is painted over it, so that
/// nothing cuts the shadow its hero casts upwards. The view itself starts
/// [TaskaraMetrics.calendarViewTop] further down, or about there. The header's
/// own shadow falls under the view, and the header still takes its touches.
class CalendarShell extends StatelessWidget {
  final Widget child;

  const CalendarShell({super.key, required this.child});

  CalendarView _viewAt(String location) {
    if (location.startsWith(AppRoutes.calendarWeek))  return CalendarView.week;
    if (location.startsWith(AppRoutes.calendarMonth)) return CalendarView.month;
    return CalendarView.day;
  }

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    final top = headerTopSpace(context);

    return TaskaraBackground(
      child: Material(
        type: MaterialType.transparency,
        child: StatusBarStrip(
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: top,
                right: 0,
                child: CalendarHeader(
                  view: _viewAt(location),
                  onViewSelected: (view) => context.go(switch (view) {
                    CalendarView.day => AppRoutes.calendarDay,
                    CalendarView.week => AppRoutes.calendarWeek,
                    CalendarView.month => AppRoutes.calendarMonth,
                  }),
                ),
              ),
              Positioned.fill(
                top: top,
                // Nothing is cut off when painting. The clip is for touches:
                // beside the header they pass through the view's page, which
                // would otherwise take them all.
                child: ClipRect(
                  clipper: const _BelowCalendarHeader(),
                  clipBehavior: Clip.none,
                  // A node of its own: the barrier of a view's page would
                  // otherwise hide the header from screen readers.
                  child: Semantics(
                    container: true,
                    // The space above has taken the top inset.
                    child: MediaQuery.removePadding(
                      context: context,
                      removeTop: true,
                      // A view scrolls under the header, never under the status
                      // bar, so its scrolling must not bring in the strip.
                      child: NotificationListener<ScrollNotification>(
                        onNotification: (_) => true,
                        child: NotificationListener<ScrollMetricsNotification>(
                          onNotification: (_) => true,
                          child: child,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Where a view's page takes touches: everywhere below the header.
class _BelowCalendarHeader extends CustomClipper<Rect> {
  const _BelowCalendarHeader();

  @override
  Rect getClip(Size size) => Rect.fromLTRB(
        0,
        TaskaraMetrics.calendarHeaderHeight,
        size.width,
        size.height,
      );

  @override
  bool shouldReclip(_BelowCalendarHeader old) => false;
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