// lib/screens/dashboard/dashboard_screen.dart
//
// WIDGET CONSTRUCTOR ASSUMPTIONS (adjust if Step 7 signatures differ):
//   TaskCard({ required Task task, Category? category, VoidCallback? onTap,
//              void Function(String)? onStatusChanged, VoidCallback? onDelete })
//   DashboardCard({ required IconData icon, required Color iconColor,
//                   required String title, int? count, List<Widget> items,
//                   Widget? emptyState, VoidCallback? onSeeAll })
//   GlassCard({ required Widget child, EdgeInsetsGeometry? padding })

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:taskara/models/task.dart';
import 'package:taskara/models/category.dart';
import 'package:taskara/providers/auth_providers.dart';
import 'package:taskara/providers/task_providers.dart';
import 'package:taskara/providers/category_providers.dart';
import 'package:taskara/providers/sync_providers.dart';
import 'package:taskara/theme/app_colors.dart';
import 'package:taskara/router/app_router.dart';
import 'package:taskara/widgets/task_card.dart';
import 'package:taskara/widgets/status_badge.dart';
import 'package:taskara/widgets/priority_badge.dart';
import 'package:taskara/widgets/dashboard_card.dart';
import 'package:taskara/widgets/glass_container.dart';
import 'package:taskara/widgets/guest_nudge_sheet.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Main screen
// ─────────────────────────────────────────────────────────────────────────────

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  static String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning 👋';
    if (h < 17) return 'Good afternoon 👋';
    return 'Good evening 👋';
  }

  static String _dateLabel() {
    final dt = DateTime.now();
    const days = [
      'Monday', 'Tuesday', 'Wednesday', 'Thursday',
      'Friday', 'Saturday', 'Sunday',
    ];
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    return '${days[dt.weekday - 1]}, ${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState  = ref.watch(authProvider);
    final overdue    = ref.watch(overdueTasksProvider);
    final priority   = ref.watch(priorityFlagTasksProvider);
    final today      = ref.watch(todayTasksProvider);
    final upcoming   = ref.watch(upcomingTasksProvider);
    final recurring  = ref.watch(recurringDueSoonProvider);
    final syncState  = ref.watch(syncStatusProvider);

    // Build O(1) category lookup map
    final catMap = <String, Category>{
      for (final c in ref.watch(categoriesProvider).value ?? []) c.id: c,
    };

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: RefreshIndicator(
        // Step 10 — wire to SyncService.manualSync()
        onRefresh: () async {},
        color: AppColors.accent,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            _DashboardAppBar(
              greeting:   _greeting(),
              dateLabel:  _dateLabel(),
              syncState:  syncState,
              isGuest:    authState.isGuest,
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 120),
              sliver: SliverList(
                delegate: SliverChildListDelegate([

                  // ── Guest nudge banner (7-day soft prompt) ───────────────
                  if (authState.showNudgeBanner) ...[
                    _GuestNudgeBanner(
                      onDismiss: () =>
                          ref.read(authProvider.notifier).dismissNudge(),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // ── Overdue ───────────────────────────────────────────────
                  overdue.when(
                    data: (tasks) => tasks.isEmpty
                        ? const SizedBox.shrink()
                        : _OverdueSection(tasks: tasks, catMap: catMap),
                    loading: () => const _SkeletonCard(),
                    error: (_, __) => const SizedBox.shrink(),
                  ),
                  const SizedBox(height: 12),

                  // ── Priority flags ────────────────────────────────────────
                  priority.when(
                    data: (tasks) => tasks.isEmpty
                        ? const SizedBox.shrink()
                        : _PrioritySection(tasks: tasks, catMap: catMap),
                    loading: () => const SizedBox.shrink(),
                    error: (_, __) => const SizedBox.shrink(),
                  ),
                  const SizedBox(height: 12),

                  // ── Today ─────────────────────────────────────────────────
                  today.when(
                    data: (tasks) => _TodaySection(tasks: tasks, catMap: catMap),
                    loading: () => const _SkeletonCard(),
                    error: (_, __) => const SizedBox.shrink(),
                  ),
                  const SizedBox(height: 12),

                  // ── Status summary ────────────────────────────────────────
                  today.when(
                    data: (tasks) => _StatusSummaryCard(tasks: tasks),
                    loading: () => const _SkeletonCard(height: 72),
                    error: (_, __) => const SizedBox.shrink(),
                  ),
                  const SizedBox(height: 12),

                  // ── Recurring due soon ────────────────────────────────────
                  recurring.when(
                    data: (tasks) => tasks.isEmpty
                        ? const SizedBox.shrink()
                        : Column(children: [
                            _RecurringSection(tasks: tasks, catMap: catMap),
                            const SizedBox(height: 12),
                          ]),
                    loading: () => const SizedBox.shrink(),
                    error: (_, __) => const SizedBox.shrink(),
                  ),

                  // ── Upcoming ──────────────────────────────────────────────
                  upcoming.when(
                    data: (tasks) => tasks.isEmpty
                        ? const SizedBox.shrink()
                        : _UpcomingSection(tasks: tasks, catMap: catMap),
                    loading: () => const _SkeletonCard(),
                    error: (_, __) => const SizedBox.shrink(),
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// App bar
// ─────────────────────────────────────────────────────────────────────────────

class _DashboardAppBar extends StatelessWidget {
  final String greeting;
  final String dateLabel;
  final SyncState syncState;
  final bool isGuest;

  const _DashboardAppBar({
    required this.greeting,
    required this.dateLabel,
    required this.syncState,
    required this.isGuest,
  });

  @override
  Widget build(BuildContext context) {
    final isDark    = Theme.of(context).brightness == Brightness.dark;
    final primary   = isDark ? AppColors.textPrimaryDark   : AppColors.textPrimaryLight;
    final secondary = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final topPad    = MediaQuery.of(context).padding.top;

    return SliverAppBar(
      floating: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      expandedHeight: topPad + 76,
      collapsedHeight: topPad + 76,
      flexibleSpace: Padding(
        padding: EdgeInsets.only(
          top: topPad + 12,
          left: 20,
          right: 20,
          bottom: 12,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    greeting,
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: primary,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dateLabel,
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: secondary,
                    ),
                  ),
                ],
              ),
            ),
            // Guest: tappable lock icon → nudge sheet
            // Authenticated: live sync status icon
            isGuest
                ? GestureDetector(
                    onTap: () => GuestNudgeSheet.show(context),
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        Icons.lock_outline_rounded,
                        size: 22,
                        color: secondary,
                      ),
                    ),
                  )
                : _SyncIcon(state: syncState),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Sync icon — rotates while syncing
// ─────────────────────────────────────────────────────────────────────────────

class _SyncIcon extends StatefulWidget {
  final SyncState state;
  const _SyncIcon({required this.state});

  @override
  State<_SyncIcon> createState() => _SyncIconState();
}

class _SyncIconState extends State<_SyncIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin;

  @override
  void initState() {
    super.initState();
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _syncAnimation(widget.state.status);
  }

  @override
  void didUpdateWidget(_SyncIcon old) {
    super.didUpdateWidget(old);
    if (old.state.status != widget.state.status) {
      _syncAnimation(widget.state.status);
    }
  }

  void _syncAnimation(SyncStatus s) {
    if (s == SyncStatus.syncing) {
      _spin.repeat();
    } else {
      _spin.stop();
      _spin.reset();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark   = Theme.of(context).brightness == Brightness.dark;
    final mutedClr = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    switch (widget.state.status) {
      case SyncStatus.syncing:
        return AnimatedBuilder(
          animation: _spin,
          builder: (_, __) => Transform.rotate(
            angle: _spin.value * 2 * math.pi,
            child: const Icon(Icons.sync_rounded, size: 22, color: AppColors.accent),
          ),
        );
      case SyncStatus.offline:
        return Tooltip(
          message: "Offline — changes sync when connected",
          child: Icon(Icons.cloud_off_outlined, size: 22, color: mutedClr),
        );
      case SyncStatus.error:
        return Tooltip(
          message: widget.state.errorMessage ?? 'Sync failed — tap to retry',
          child: const Icon(
            Icons.cloud_outlined,
            size: 22,
            color: AppColors.statusOverdue,
          ),
        );
      case SyncStatus.idle:
        return Icon(Icons.cloud_done_outlined, size: 22, color: mutedClr);
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Guest nudge banner — shown after 7 days in guest mode
// ─────────────────────────────────────────────────────────────────────────────

class _GuestNudgeBanner extends StatelessWidget {
  final VoidCallback onDismiss;

  const _GuestNudgeBanner({required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    final isDark    = Theme.of(context).brightness == Brightness.dark;
    final primary   = isDark ? AppColors.textPrimaryDark   : AppColors.textPrimaryLight;
    final secondary = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.accent.withOpacity(isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.accent.withOpacity(0.25),
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          // Icon
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.accent.withOpacity(0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.cloud_upload_outlined,
              size: 18,
              color: AppColors.accent,
            ),
          ),
          const SizedBox(width: 12),

          // Text + CTA
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Back up your tasks',
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: primary,
                  ),
                ),
                const SizedBox(height: 2),
                GestureDetector(
                  onTap: () => GuestNudgeSheet.show(context),
                  child: Text(
                    'Sign up to sync to the cloud →',
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.accent,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Dismiss button
          GestureDetector(
            onTap: onDismiss,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.close_rounded,
                size: 18,
                color: secondary.withOpacity(0.6),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Reusable task item — handles navigation + status changes
// ─────────────────────────────────────────────────────────────────────────────

class _TaskItem extends ConsumerWidget {
  final Task task;
  final Category? category;

  const _TaskItem({required this.task, this.category});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return TaskCard(
      taskId: task.id,
      title: task.title,
      status: TaskStatus.values.firstWhere(
        (s) => s.name == task.status,
        orElse: () => TaskStatus.pending,
      ),
      priority: TaskPriority.values.firstWhere(
        (p) => p.name == task.priority,
        orElse: () => TaskPriority.medium,
      ),
      categoryName: category?.name,
      categoryColor: category?.flutterColor,
      dueAt: task.dueAt,
      isOverdue: task.isOverdue,
      isDone: task.isDone,
      onTap: () => context.push(AppRoutes.taskDetailPath(task.id)),
      onMarkDone: () =>
          ref.read(taskNotifierProvider.notifier).updateStatus(task.id, 'done'),
      onDelete: () =>
          ref.read(taskNotifierProvider.notifier).deleteTask(task.id),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Overdue section
// ─────────────────────────────────────────────────────────────────────────────

class _OverdueSection extends StatelessWidget {
  final List<Task> tasks;
  final Map<String, Category> catMap;

  const _OverdueSection({required this.tasks, required this.catMap});

  @override
  Widget build(BuildContext context) {
    return DashboardCard(
      icon: Icons.warning_amber_rounded,
      iconColor: AppColors.statusOverdue,
      title: 'Overdue',
      count: tasks.length,
      children: tasks
          .map((t) => _TaskItem(task: t, category: catMap[t.categoryId]))
          .toList(),
      emptyState: const SizedBox.shrink(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Priority flags section
// ─────────────────────────────────────────────────────────────────────────────

class _PrioritySection extends StatelessWidget {
  final List<Task> tasks;
  final Map<String, Category> catMap;

  const _PrioritySection({required this.tasks, required this.catMap});

  @override
  Widget build(BuildContext context) {
    return DashboardCard(
      icon: Icons.flag_rounded,
      iconColor: AppColors.priorityHigh,
      title: 'Needs Attention',
      count: tasks.length,
      children: tasks
          .map((t) => _TaskItem(task: t, category: catMap[t.categoryId]))
          .toList(),
      emptyState: const SizedBox.shrink(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Today section
// ─────────────────────────────────────────────────────────────────────────────

class _TodaySection extends StatelessWidget {
  final List<Task> tasks;
  final Map<String, Category> catMap;

  const _TodaySection({required this.tasks, required this.catMap});

  static String _todayLabel() {
    final dt = DateTime.now();
    const days = ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'];
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return 'Today, ${days[dt.weekday - 1]} ${dt.day} ${months[dt.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    // Sort: Ongoing → Pending → Done
    final sorted = [
      ...tasks.where((t) => t.isOngoing),
      ...tasks.where((t) => t.isPending),
      ...tasks.where((t) => t.isDone),
    ];

    return DashboardCard(
      icon: Icons.calendar_today_rounded,
      iconColor: AppColors.accent,
      title: _todayLabel(),
      count: tasks.isEmpty ? null : tasks.length,
      children: sorted
          .map((t) => _TaskItem(task: t, category: catMap[t.categoryId]))
          .toList(),
      emptyState: _EmptyState(
        icon: Icons.calendar_today_outlined,
        message: 'Nothing scheduled today',
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Status summary card — 3 tappable count chips
// ─────────────────────────────────────────────────────────────────────────────

class _StatusSummaryCard extends ConsumerWidget {
  final List<Task> tasks;
  const _StatusSummaryCard({required this.tasks});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = tasks.where((t) => t.isPending).length;
    final ongoing = tasks.where((t) => t.isOngoing).length;
    final done    = tasks.where((t) => t.isDone).length;

    void applyFilter(String status) {
      ref.read(searchFiltersProvider.notifier).set(
          TaskFilters(status: status));
      context.go(AppRoutes.search);
    }

    return GlassCard(
      child: Row(
        children: [
          _StatusChip(
            label: 'Pending',
            count: pending,
            color: AppColors.statusPending,
            onTap: () => applyFilter('pending'),
          ),
          const SizedBox(width: 8),
          _StatusChip(
            label: 'Ongoing',
            count: ongoing,
            color: AppColors.statusOngoing,
            onTap: () => applyFilter('ongoing'),
          ),
          const SizedBox(width: 8),
          _StatusChip(
            label: 'Done',
            count: done,
            color: AppColors.statusDone,
            onTap: () => applyFilter('done'),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  final VoidCallback onTap;

  const _StatusChip({
    required this.label,
    required this.count,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withOpacity(0.3), width: 1),
          ),
          child: Column(
            children: [
              Text(
                '$count',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: color,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: color,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Recurring due soon section
// ─────────────────────────────────────────────────────────────────────────────

class _RecurringSection extends StatelessWidget {
  final List<Task> tasks;
  final Map<String, Category> catMap;

  const _RecurringSection({required this.tasks, required this.catMap});

  @override
  Widget build(BuildContext context) {
    return DashboardCard(
      icon: Icons.repeat_rounded,
      iconColor: AppColors.accent,
      title: 'Recurring Due Soon',
      count: tasks.length,
      children: tasks
          .map((t) => _TaskItem(task: t, category: catMap[t.categoryId]))
          .toList(),
      emptyState: const SizedBox.shrink(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Upcoming section — grouped by day with dividers
// ─────────────────────────────────────────────────────────────────────────────

class _UpcomingSection extends StatelessWidget {
  final List<Task> tasks;
  final Map<String, Category> catMap;

  const _UpcomingSection({required this.tasks, required this.catMap});

  /// Group tasks by their due/start date.
  Map<String, List<Task>> _groupByDay() {
    final now   = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final map   = <String, List<Task>>{};

    for (final t in tasks) {
      final raw = t.dueAt ?? t.startAt;
      if (raw == null) continue;
      final d    = DateTime(raw.year, raw.month, raw.day);
      final diff = d.difference(today).inDays;
      final key  = _labelFor(diff, raw);
      (map[key] ??= []).add(t);
    }
    return map;
  }

  static String _labelFor(int diffDays, DateTime dt) {
    if (diffDays == 1) return 'Tomorrow';
    const days   = ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'];
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${days[dt.weekday - 1]} ${dt.day} ${months[dt.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    final isDark  = Theme.of(context).brightness == Brightness.dark;
    final subClr  = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final grouped = _groupByDay();
    if (grouped.isEmpty) return const SizedBox.shrink();

    final children = <Widget>[];
    grouped.forEach((label, dayTasks) {
      // Day label + divider
      children.add(Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 6),
        child: Row(
          children: [
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: subClr,
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(child: Divider(color: subClr.withOpacity(0.3), height: 1)),
          ],
        ),
      ));
      // Tasks (max 3 per day)
      for (final t in dayTasks.take(3)) {
        children.add(_TaskItem(task: t, category: catMap[t.categoryId]));
        children.add(const SizedBox(height: 6));
      }
      if (dayTasks.length > 3) {
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            '+${dayTasks.length - 3} more',
            style: const TextStyle(
              fontFamily: 'Nunito',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.accent,
            ),
          ),
        ));
      }
    });

    return DashboardCard(
      icon: Icons.date_range_rounded,
      iconColor: AppColors.accent,
      title: 'Next 3 Days',
      children: children,
      emptyState: _EmptyState(
        icon: Icons.wb_sunny_outlined,
        message: 'Clear skies ahead ☀️',
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Generic empty state
// ─────────────────────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;

  const _EmptyState({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color  = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        children: [
          Icon(icon, size: 28, color: color.withOpacity(0.6)),
          const SizedBox(height: 8),
          Text(
            message,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 14,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Loading skeleton with shimmer
// ─────────────────────────────────────────────────────────────────────────────

class _SkeletonCard extends StatefulWidget {
  final double height;
  const _SkeletonCard({this.height = 140});

  @override
  State<_SkeletonCard> createState() => _SkeletonCardState();
}

class _SkeletonCardState extends State<_SkeletonCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, __) => GlassCard(
        child: Container(
          height: widget.height,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? [
                      Colors.white.withOpacity(0.03),
                      Colors.white.withOpacity(0.07 + _anim.value * 0.04),
                      Colors.white.withOpacity(0.03),
                    ]
                  : [
                      Colors.white.withOpacity(0.15),
                      Colors.white.withOpacity(0.30 + _anim.value * 0.12),
                      Colors.white.withOpacity(0.15),
                    ],
              stops: const [0.0, 0.5, 1.0],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }
}