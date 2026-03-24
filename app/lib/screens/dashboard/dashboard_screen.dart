// dashboard_v1_obsidian.dart
// ══════════════════════════════════════════════════════════════════════════════
// DESIGN: "Obsidian"
// Character: Bold editorial glassmorphism. Status summary lives inside the
// hero app bar. Section cards use a strong 4dp left-accent border system
// instead of icon-circles. Typography is confident and oversized.
// ══════════════════════════════════════════════════════════════════════════════

import 'dart:math' as math;
import 'dart:ui';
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
import 'package:taskara/widgets/guest_nudge_sheet.dart';
import 'package:taskara/screens/task/task_detail_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Root screen
// ─────────────────────────────────────────────────────────────────────────────

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  static String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  static String _dateLabel() {
    final dt = DateTime.now();
    const days   = ['Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday'];
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${days[dt.weekday - 1]}, ${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    final overdue   = ref.watch(overdueTasksProvider);
    final priority  = ref.watch(priorityFlagTasksProvider);
    final today     = ref.watch(todayTasksProvider);
    final upcoming  = ref.watch(upcomingTasksProvider);
    final recurring = ref.watch(recurringDueSoonProvider);
    final syncState = ref.watch(syncStatusProvider);

    final catMap = <String, Category>{
      for (final c in ref.watch(categoriesProvider).value ?? []) c.id: c,
    };

    // Compute summary counts for the hero header
    final todayTasks = today.value ?? [];
    final pendingCount = todayTasks.where((t) => t.isPending).length;
    final ongoingCount = todayTasks.where((t) => t.isOngoing).length;
    final doneCount    = todayTasks.where((t) => t.isDone).length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: RefreshIndicator(
        onRefresh: () async {},
        color: AppColors.accent,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            // ── Hero app bar with integrated status pills ──────────────────
            _ObsidianAppBar(
              greeting:     _greeting(),
              dateLabel:    _dateLabel(),
              syncState:    syncState,
              isGuest:      authState.isGuest,
              pendingCount: pendingCount,
              ongoingCount: ongoingCount,
              doneCount:    doneCount,
              onPendingTap: () {
                ref.read(searchFiltersProvider.notifier).set(TaskFilters(status: 'pending'));
                context.go(AppRoutes.search);
              },
              onOngoingTap: () {
                ref.read(searchFiltersProvider.notifier).set(TaskFilters(status: 'ongoing'));
                context.go(AppRoutes.search);
              },
              onDoneTap: () {
                ref.read(searchFiltersProvider.notifier).set(TaskFilters(status: 'done'));
                context.go(AppRoutes.search);
              },
            ),

            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
              sliver: SliverList(
                delegate: SliverChildListDelegate([

                  // ── Guest nudge banner ─────────────────────────────────────
                  if (authState.showNudgeBanner) ...[
                    _GuestNudgeBanner(
                      onDismiss: () => ref.read(authProvider.notifier).dismissNudge(),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // ── Overdue ────────────────────────────────────────────────
                  overdue.when(
                    data: (tasks) => tasks.isEmpty
                        ? const SizedBox.shrink()
                        : Column(children: [
                            _AccentCard(
                              accentColor: AppColors.statusOverdue,
                              label: 'OVERDUE',
                              count: tasks.length,
                              children: tasks.map((t) => _TaskRow(task: t, category: catMap[t.categoryId])).toList(),
                            ),
                            const SizedBox(height: 12),
                          ]),
                    loading: () => const _ShimmerCard(),
                    error: (_, __) => const SizedBox.shrink(),
                  ),

                  // ── Priority flags ─────────────────────────────────────────
                  priority.when(
                    data: (tasks) => tasks.isEmpty
                        ? const SizedBox.shrink()
                        : Column(children: [
                            _AccentCard(
                              accentColor: AppColors.priorityHigh,
                              label: 'NEEDS ATTENTION',
                              count: tasks.length,
                              children: tasks.map((t) => _TaskRow(task: t, category: catMap[t.categoryId])).toList(),
                            ),
                            const SizedBox(height: 12),
                          ]),
                    loading: () => const SizedBox.shrink(),
                    error: (_, __) => const SizedBox.shrink(),
                  ),

                  // ── Today ──────────────────────────────────────────────────
                  today.when(
                    data: (tasks) {
                      final sorted = [
                        ...tasks.where((t) => t.isOngoing),
                        ...tasks.where((t) => t.isPending),
                        ...tasks.where((t) => t.isDone),
                      ];
                      return Column(children: [
                        _AccentCard(
                          accentColor: AppColors.accent,
                          label: 'TODAY',
                          count: tasks.isEmpty ? null : tasks.length,
                          children: sorted.isEmpty
                              ? [_EmptyRow(message: 'Nothing scheduled today')]
                              : sorted.map((t) => _TaskRow(task: t, category: catMap[t.categoryId])).toList(),
                        ),
                        const SizedBox(height: 12),
                      ]);
                    },
                    loading: () => const _ShimmerCard(),
                    error: (_, __) => const SizedBox.shrink(),
                  ),

                  // ── Recurring ──────────────────────────────────────────────
                  recurring.when(
                    data: (tasks) => tasks.isEmpty
                        ? const SizedBox.shrink()
                        : Column(children: [
                            _AccentCard(
                              accentColor: AppColors.statusOngoing,
                              label: 'RECURRING DUE SOON',
                              count: tasks.length,
                              children: tasks.map((t) => _TaskRow(task: t, category: catMap[t.categoryId])).toList(),
                            ),
                            const SizedBox(height: 12),
                          ]),
                    loading: () => const SizedBox.shrink(),
                    error: (_, __) => const SizedBox.shrink(),
                  ),

                  // ── Upcoming ───────────────────────────────────────────────
                  upcoming.when(
                    data: (tasks) => tasks.isEmpty
                        ? const SizedBox.shrink()
                        : _UpcomingAccentCard(tasks: tasks, catMap: catMap),
                    loading: () => const _ShimmerCard(),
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
// Hero app bar with integrated status summary
// ─────────────────────────────────────────────────────────────────────────────

class _ObsidianAppBar extends StatelessWidget {
  final String greeting;
  final String dateLabel;
  final SyncState syncState;
  final bool isGuest;
  final int pendingCount;
  final int ongoingCount;
  final int doneCount;
  final VoidCallback onPendingTap;
  final VoidCallback onOngoingTap;
  final VoidCallback onDoneTap;

  const _ObsidianAppBar({
    required this.greeting,
    required this.dateLabel,
    required this.syncState,
    required this.isGuest,
    required this.pendingCount,
    required this.ongoingCount,
    required this.doneCount,
    required this.onPendingTap,
    required this.onOngoingTap,
    required this.onDoneTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark    = Theme.of(context).brightness == Brightness.dark;
    final primary   = isDark ? AppColors.textPrimaryDark   : AppColors.textPrimaryLight;
    final secondary = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final topPad    = MediaQuery.of(context).padding.top;

    return SliverToBoxAdapter(
      child: Padding(
        padding: EdgeInsets.only(top: topPad + 16, left: 20, right: 20, bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Greeting row
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        greeting,
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          color: primary,
                          height: 1.1,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 3),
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
                const SizedBox(width: 12),
                // Sync / lock icon in a glass pill
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(isDark ? 0.06 : 0.20),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withOpacity(isDark ? 0.12 : 0.35),
                          width: 1,
                        ),
                      ),
                      child: isGuest
                          ? GestureDetector(
                              onTap: () => GuestNudgeSheet.show(context),
                              child: Icon(Icons.lock_outline_rounded, size: 18, color: secondary),
                            )
                          : _SyncIcon(state: syncState),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 20),

            // Status summary strip — horizontal pills
            Row(
              children: [
                _StatPill(
                  label: 'Pending',
                  count: pendingCount,
                  color: AppColors.statusPending,
                  onTap: onPendingTap,
                  isDark: isDark,
                ),
                const SizedBox(width: 8),
                _StatPill(
                  label: 'Ongoing',
                  count: ongoingCount,
                  color: AppColors.statusOngoing,
                  onTap: onOngoingTap,
                  isDark: isDark,
                ),
                const SizedBox(width: 8),
                _StatPill(
                  label: 'Done',
                  count: doneCount,
                  color: AppColors.statusDone,
                  onTap: onDoneTap,
                  isDark: isDark,
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Stat pill — a tappable metric chip
// ─────────────────────────────────────────────────────────────────────────────

class _StatPill extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  final VoidCallback onTap;
  final bool isDark;

  const _StatPill({
    required this.label,
    required this.count,
    required this.color,
    required this.onTap,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
              decoration: BoxDecoration(
                color: color.withOpacity(isDark ? 0.10 : 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: color.withOpacity(0.30), width: 1.5),
              ),
              child: Column(
                children: [
                  Text(
                    '$count',
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: color,
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    label,
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: color.withOpacity(0.8),
                      letterSpacing: 0.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Accent card — section container with left-edge colour bar
// ─────────────────────────────────────────────────────────────────────────────

class _AccentCard extends StatelessWidget {
  final Color accentColor;
  final String label;
  final int? count;
  final List<Widget> children;

  const _AccentCard({
    required this.accentColor,
    required this.label,
    required this.children,
    this.count,
  });

  @override
  Widget build(BuildContext context) {
    final isDark    = Theme.of(context).brightness == Brightness.dark;
    final primary   = isDark ? AppColors.textPrimaryDark   : AppColors.textPrimaryLight;
    final secondary = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(isDark ? 0.06 : 0.22),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: Colors.white.withOpacity(isDark ? 0.10 : 0.35),
              width: 1.5,
            ),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Left accent bar
                Container(
                  width: 4,
                  decoration: BoxDecoration(
                    color: accentColor,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(20),
                      bottomLeft: Radius.circular(20),
                    ),
                  ),
                ),
                // Content
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header row
                        Row(
                          children: [
                            Text(
                              label,
                              style: TextStyle(
                                fontFamily: 'Nunito',
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: accentColor,
                                letterSpacing: 1.2,
                              ),
                            ),
                            if (count != null) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: accentColor.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  '$count',
                                  style: TextStyle(
                                    fontFamily: 'Nunito',
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: accentColor,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 10),
                        // Children
                        ...children,
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Upcoming section — grouped by day
// ─────────────────────────────────────────────────────────────────────────────

class _UpcomingAccentCard extends StatelessWidget {
  final List<Task> tasks;
  final Map<String, Category> catMap;

  const _UpcomingAccentCard({required this.tasks, required this.catMap});

  Map<String, List<Task>> _groupByDay() {
    final now   = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final map   = <String, List<Task>>{};
    for (final t in tasks) {
      final raw = t.dueAt ?? t.startAt;
      if (raw == null) continue;
      final d    = DateTime(raw.year, raw.month, raw.day);
      final diff = d.difference(today).inDays;
      final key  = diff == 1 ? 'Tomorrow' : _fmt(raw);
      (map[key] ??= []).add(t);
    }
    return map;
  }

  static String _fmt(DateTime dt) {
    const d = ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'];
    const m = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${d[dt.weekday - 1]} ${dt.day} ${m[dt.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    final isDark   = Theme.of(context).brightness == Brightness.dark;
    final subColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final grouped  = _groupByDay();
    if (grouped.isEmpty) return const SizedBox.shrink();

    final children = <Widget>[];
    grouped.forEach((label, dayTasks) {
      children.add(Padding(
        padding: const EdgeInsets.only(top: 2, bottom: 6),
        child: Row(
          children: [
            Container(
              width: 6, height: 6,
              decoration: BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Nunito', fontSize: 11, fontWeight: FontWeight.w700,
                color: subColor, letterSpacing: 0.3,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(child: Divider(color: subColor.withOpacity(0.2), height: 1, thickness: 1)),
          ],
        ),
      ));
      for (final t in dayTasks.take(3)) {
        children.add(_TaskRow(task: t, category: catMap[t.categoryId]));
        children.add(const SizedBox(height: 6));
      }
      if (dayTasks.length > 3) {
        children.add(Text(
          '+${dayTasks.length - 3} more',
          style: const TextStyle(
            fontFamily: 'Nunito', fontSize: 11, fontWeight: FontWeight.w700,
            color: AppColors.accent,
          ),
        ));
      }
    });

    return _AccentCard(
      accentColor: AppColors.accent,
      label: 'NEXT 3 DAYS',
      children: children,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Task row — compact two-line item
// ─────────────────────────────────────────────────────────────────────────────

class _TaskRow extends ConsumerWidget {
  final Task task;
  final Category? category;

  const _TaskRow({required this.task, this.category});

  Color _statusColor() {
    if (task.isDone)    return AppColors.statusDone;
    if (task.isOngoing) return AppColors.statusOngoing;
    if (task.isOverdue) return AppColors.statusOverdue;
    return AppColors.statusPending;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark    = Theme.of(context).brightness == Brightness.dark;
    final primary   = isDark ? AppColors.textPrimaryDark   : AppColors.textPrimaryLight;
    final secondary = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final statusClr = _statusColor();
    final catColor  = category?.flutterColor ?? AppColors.accent;

    return GestureDetector(
      onTap: () => TaskDetailScreen.show(context, task.id),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            // Status dot
            Container(
              width: 8, height: 8,
              decoration: BoxDecoration(color: statusClr, shape: BoxShape.circle),
            ),
            const SizedBox(width: 10),
            // Title + meta
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: task.isDone ? primary.withOpacity(0.4) : primary,
                      decoration: task.isDone ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  if (category != null || task.dueAt != null)
                    const SizedBox(height: 2),
                  if (category != null || task.dueAt != null)
                    Row(
                      children: [
                        if (category != null) ...[
                          Container(
                            width: 6, height: 6,
                            decoration: BoxDecoration(color: catColor, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            category!.name,
                            style: TextStyle(
                              fontFamily: 'Nunito', fontSize: 10, fontWeight: FontWeight.w600,
                              color: catColor,
                            ),
                          ),
                        ],
                        if (category != null && task.dueAt != null)
                          Text(' · ', style: TextStyle(fontSize: 10, color: secondary)),
                        if (task.dueAt != null)
                          Text(
                            _fmtDue(task.dueAt!),
                            style: TextStyle(
                              fontFamily: 'Nunito', fontSize: 10, fontWeight: FontWeight.w500,
                              color: task.isOverdue ? AppColors.statusOverdue : secondary,
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // Priority badge
            _PriorityDot(priority: task.priority),
          ],
        ),
      ),
    );
  }

  static String _fmtDue(DateTime dt) {
    const m = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${dt.day} ${m[dt.month - 1]}';
  }
}

class _PriorityDot extends StatelessWidget {
  final String priority;
  const _PriorityDot({required this.priority});

  Color get _color {
    switch (priority) {
      case 'urgent': return AppColors.priorityUrgent;
      case 'high':   return AppColors.priorityHigh;
      case 'medium': return AppColors.priorityMedium;
      default:       return AppColors.priorityLow;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 7, height: 7,
      decoration: BoxDecoration(color: _color, shape: BoxShape.circle),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Empty row
// ─────────────────────────────────────────────────────────────────────────────

class _EmptyRow extends StatelessWidget {
  final String message;
  const _EmptyRow({required this.message});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color  = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.check_circle_outline_rounded, size: 16, color: color.withOpacity(0.5)),
          const SizedBox(width: 6),
          Text(message, style: TextStyle(fontFamily: 'Nunito', fontSize: 13, color: color)),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Guest nudge banner
// ─────────────────────────────────────────────────────────────────────────────

class _GuestNudgeBanner extends StatelessWidget {
  final VoidCallback onDismiss;
  const _GuestNudgeBanner({required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.accent.withOpacity(isDark ? 0.10 : 0.07),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.accent.withOpacity(0.25), width: 1.5),
          ),
          child: Row(
            children: [
              Container(
                width: 34, height: 34,
                decoration: BoxDecoration(
                  color: AppColors.accent.withOpacity(0.15), shape: BoxShape.circle,
                ),
                child: const Icon(Icons.cloud_upload_outlined, size: 16, color: AppColors.accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Back up your tasks',
                      style: TextStyle(
                        fontFamily: 'Nunito', fontSize: 13, fontWeight: FontWeight.w700,
                        color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                      ),
                    ),
                    GestureDetector(
                      onTap: () => GuestNudgeSheet.show(context),
                      child: const Text(
                        'Sign up to sync to the cloud →',
                        style: TextStyle(
                          fontFamily: 'Nunito', fontSize: 12, fontWeight: FontWeight.w600,
                          color: AppColors.accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: onDismiss,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.close_rounded, size: 16,
                    color: (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight).withOpacity(0.6),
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

// ─────────────────────────────────────────────────────────────────────────────
// Sync icon
// ─────────────────────────────────────────────────────────────────────────────

class _SyncIcon extends StatefulWidget {
  final SyncState state;
  const _SyncIcon({required this.state});

  @override
  State<_SyncIcon> createState() => _SyncIconState();
}

class _SyncIconState extends State<_SyncIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _spin;

  @override
  void initState() {
    super.initState();
    _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
    _update(widget.state.status);
  }

  @override
  void didUpdateWidget(_SyncIcon old) {
    super.didUpdateWidget(old);
    if (old.state.status != widget.state.status) _update(widget.state.status);
  }

  void _update(SyncStatus s) {
    s == SyncStatus.syncing ? _spin.repeat() : (_spin..stop()..reset());
  }

  @override
  void dispose() { _spin.dispose(); super.dispose(); }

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
            child: const Icon(Icons.sync_rounded, size: 18, color: AppColors.accent),
          ),
        );
      case SyncStatus.offline:
        return Icon(Icons.cloud_off_outlined, size: 18, color: mutedClr);
      case SyncStatus.error:
        return const Icon(Icons.cloud_outlined, size: 18, color: AppColors.statusOverdue);
      case SyncStatus.idle:
        return Icon(Icons.cloud_done_outlined, size: 18, color: mutedClr);
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Shimmer skeleton card
// ─────────────────────────────────────────────────────────────────────────────

class _ShimmerCard extends StatefulWidget {
  final double height;
  const _ShimmerCard({this.height = 120});

  @override
  State<_ShimmerCard> createState() => _ShimmerCardState();
}

class _ShimmerCardState extends State<_ShimmerCard> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat(reverse: true);
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, __) => ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Container(
          height: widget.height,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? [Colors.white.withOpacity(0.03), Colors.white.withOpacity(0.07 + _anim.value * 0.04), Colors.white.withOpacity(0.03)]
                  : [Colors.white.withOpacity(0.15), Colors.white.withOpacity(0.30 + _anim.value * 0.12), Colors.white.withOpacity(0.15)],
              stops: const [0.0, 0.5, 1.0],
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withOpacity(isDark ? 0.08 : 0.25), width: 1.5),
          ),
        ),
      ),
    );
  }
}