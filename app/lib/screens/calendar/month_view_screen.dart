// lib/screens/calendar/month_view_screen.dart

import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:taskara/models/task.dart';
import 'package:taskara/models/category.dart';
import 'package:taskara/providers/task_providers.dart';
import 'package:taskara/providers/category_providers.dart';
import 'package:taskara/theme/app_colors.dart';
import 'package:taskara/theme/taskara_metrics.dart';
import 'package:taskara/router/app_router.dart';
import 'package:taskara/widgets/task_card.dart';
import 'package:taskara/widgets/status_badge.dart';
import 'package:taskara/widgets/priority_badge.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Screen
// ─────────────────────────────────────────────────────────────────────────────

class MonthViewScreen extends ConsumerStatefulWidget {
  const MonthViewScreen({super.key});

  @override
  ConsumerState<MonthViewScreen> createState() => _MonthViewScreenState();
}

class _MonthViewScreenState extends ConsumerState<MonthViewScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  void _prevMonth() => setState(() =>
      _month = DateTime(_month.year, _month.month - 1));
  void _nextMonth() => setState(() =>
      _month = DateTime(_month.year, _month.month + 1));
  void _goToday() => setState(() =>
      _month = DateTime(DateTime.now().year, DateTime.now().month));

  @override
  Widget build(BuildContext context) {
    final isDark    = Theme.of(context).brightness == Brightness.dark;
    final primary   = isDark ? AppColors.textPrimaryDark   : AppColors.textPrimaryLight;
    final secondary = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final topPad    = MediaQuery.of(context).padding.top;

    final catMap = <String, Category>{
      for (final c in ref.watch(categoriesProvider).value ?? []) c.id: c,
    };

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          SizedBox(height: topPad),
          // ── App bar ──────────────────────────────────────────────────────
          _MonthAppBar(
            month: _month,
            onPrev: _prevMonth,
            onNext: _nextMonth,
            onToday: _goToday,
            primary: primary,
          ),
          // ── Weekday labels ───────────────────────────────────────────────
          _WeekdayRow(secondary: secondary),
          const SizedBox(height: 4),
          // ── Calendar grid ────────────────────────────────────────────────
          // The grid does not scroll, so it ends above the nav and the add
          // button, which sits over the last row's weekend cells otherwise.
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                bottom: TaskaraMetrics.fabClearance(context),
              ),
              child: _MonthGrid(
                month: _month,
                catMap: catMap,
                isDark: isDark,
                secondary: secondary,
                onDayTap: (day) => _showDaySheet(context, day, catMap),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showDaySheet(
    BuildContext ctx,
    DateTime day,
    Map<String, Category> catMap,
  ) {
    showModalBottomSheet(
      context: ctx,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      // On the root navigator so the sheet sits above the shell's nav bar and
      // add button instead of behind them.
      useRootNavigator: true,
      builder: (_) => _DaySheet(day: day, catMap: catMap),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// App bar
// ─────────────────────────────────────────────────────────────────────────────

class _MonthAppBar extends StatelessWidget {
  final DateTime month;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onToday;
  final Color primary;

  const _MonthAppBar({
    required this.month,
    required this.onPrev,
    required this.onNext,
    required this.onToday,
    required this.primary,
  });

  static const _months = [
    'January','February','March','April','May','June',
    'July','August','September','October','November','December',
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.chevron_left_rounded, color: primary, size: 26),
            onPressed: onPrev,
          ),
          Expanded(
            child: Text(
              '${_months[month.month - 1]} ${month.year}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: primary,
              ),
            ),
          ),
          IconButton(
            icon: Icon(Icons.chevron_right_rounded, color: primary, size: 26),
            onPressed: onNext,
          ),
          IconButton(
            icon: const Icon(Icons.today_rounded, color: AppColors.accent, size: 22),
            tooltip: 'Today',
            onPressed: onToday,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Weekday header row
// ─────────────────────────────────────────────────────────────────────────────

class _WeekdayRow extends StatelessWidget {
  final Color secondary;
  const _WeekdayRow({required this.secondary});

  static const _labels = ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: _labels
            .map((l) => Expanded(
                  child: Text(
                    l,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: secondary,
                    ),
                  ),
                ))
            .toList(),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Month grid
// ─────────────────────────────────────────────────────────────────────────────

class _MonthGrid extends ConsumerWidget {
  final DateTime month;
  final Map<String, Category> catMap;
  final bool isDark;
  final Color secondary;
  final void Function(DateTime) onDayTap;

  const _MonthGrid({
    required this.month,
    required this.catMap,
    required this.isDark,
    required this.secondary,
    required this.onDayTap,
  });

  /// Returns all days that appear in the grid (including leading/trailing
  /// days from adjacent months to fill complete weeks).
  List<DateTime?> _buildGridDays() {
    final firstOfMonth  = DateTime(month.year, month.month, 1);
    final lastOfMonth   = DateTime(month.year, month.month + 1, 0);
    // weekday: 1=Mon … 7=Sun → leading blanks = weekday-1
    final leadingBlanks = firstOfMonth.weekday - 1;
    final days          = <DateTime?>[];

    for (int i = 0; i < leadingBlanks; i++) days.add(null);
    for (int d = 1; d <= lastOfMonth.day; d++) {
      days.add(DateTime(month.year, month.month, d));
    }
    // Pad to complete last row
    while (days.length % 7 != 0) days.add(null);
    return days;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gridDays   = _buildGridDays();
    final weekCount  = gridDays.length ~/ 7;

    return LayoutBuilder(
      builder: (ctx, constraints) {
        final cellH = constraints.maxHeight / weekCount;

        return Column(
          children: List.generate(weekCount, (row) {
            return SizedBox(
              height: cellH,
              child: Row(
                children: List.generate(7, (col) {
                  final day = gridDays[row * 7 + col];
                  if (day == null) {
                    return Expanded(child: const SizedBox.shrink());
                  }
                  final tasksAsync = ref.watch(tasksForDayProvider(day));
                  final tasks = tasksAsync.value ?? [];
                  return Expanded(
                    child: _DayCell(
                      day: day,
                      month: month,
                      tasks: tasks,
                      catMap: catMap,
                      isDark: isDark,
                      secondary: secondary,
                      onTap: () => onDayTap(day),
                    ),
                  );
                }),
              ),
            );
          }),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Individual day cell
// ─────────────────────────────────────────────────────────────────────────────

class _DayCell extends StatelessWidget {
  final DateTime day;
  final DateTime month;
  final List<Task> tasks;
  final Map<String, Category> catMap;
  final bool isDark;
  final Color secondary;
  final VoidCallback onTap;

  const _DayCell({
    required this.day,
    required this.month,
    required this.tasks,
    required this.catMap,
    required this.isDark,
    required this.secondary,
    required this.onTap,
  });

  bool get _isCurrentMonth => day.month == month.month;
  bool get _isToday {
    final now = DateTime.now();
    return day.year == now.year && day.month == now.month && day.day == now.day;
  }
  bool get _hasOverdue => tasks.any((t) => t.isOverdue);

  @override
  Widget build(BuildContext context) {
    final textOpacity = _isCurrentMonth ? 1.0 : 0.35;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.all(1),
        decoration: BoxDecoration(
          border: Border.all(
            color: _isToday
                ? AppColors.accent.withOpacity(0.4)
                : secondary.withOpacity(0.08),
            width: _isToday ? 1.5 : 0.5,
          ),
          borderRadius: BorderRadius.circular(8),
          color: _isToday
              ? AppColors.accent.withOpacity(0.06)
              : Colors.transparent,
        ),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Date number
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: _isToday ? AppColors.accent : Colors.transparent,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    '${day.day}',
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 11,
                      fontWeight:
                          _isToday ? FontWeight.w800 : FontWeight.w600,
                      color: _isToday
                          ? Colors.white
                          : (isDark
                                  ? AppColors.textPrimaryDark
                                  : AppColors.textPrimaryLight)
                              .withOpacity(textOpacity),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 3),
              // Dots
              if (tasks.isNotEmpty)
                Wrap(
                  spacing: 2,
                  runSpacing: 2,
                  alignment: WrapAlignment.center,
                  children: [
                    ...tasks.take(3).map((t) {
                      final clr = _hasOverdue && t.isOverdue
                          ? AppColors.statusOverdue
                          : (catMap[t.categoryId]?.flutterColor ??
                              AppColors.accent);
                      return Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: clr.withOpacity(textOpacity),
                          shape: BoxShape.circle,
                        ),
                      );
                    }),
                    if (tasks.length > 3)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 3, vertical: 1),
                        decoration: BoxDecoration(
                          color: secondary.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '+${tasks.length - 3}',
                          style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 8,
                            fontWeight: FontWeight.w700,
                            color: secondary.withOpacity(textOpacity),
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Day bottom sheet — slides up on cell tap
// ─────────────────────────────────────────────────────────────────────────────

class _DaySheet extends ConsumerWidget {
  final DateTime day;
  final Map<String, Category> catMap;

  const _DaySheet({required this.day, required this.catMap});

  static String _label(DateTime dt) {
    const days   = ['Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday'];
    const months = ['January','February','March','April','May','June',
                    'July','August','September','October','November','December'];
    return '${days[dt.weekday - 1]}, ${dt.day} ${months[dt.month - 1]}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark    = Theme.of(context).brightness == Brightness.dark;
    final primary   = isDark ? AppColors.textPrimaryDark   : AppColors.textPrimaryLight;
    final secondary = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final bottomPad = MediaQuery.of(context).padding.bottom;

    final tasksAsync = ref.watch(tasksForDayProvider(day));
    final tasks = tasksAsync.value ?? [];

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.6,
          ),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withOpacity(0.08)
                : Colors.white.withOpacity(0.75),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(
              top: BorderSide(
                color: Colors.white.withOpacity(isDark ? 0.12 : 0.5),
                width: 1.5,
              ),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag handle
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: primary.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                child: Row(
                  children: [
                    Text(
                      _label(day),
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: primary,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${tasks.length} task${tasks.length == 1 ? '' : 's'}',
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 13,
                        color: secondary,
                      ),
                    ),
                  ],
                ),
              ),
              // Task list
              Flexible(
                child: tasks.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Nothing scheduled',
                          style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 14,
                            color: secondary,
                          ),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: tasks.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (ctx, i) {
                          final t = tasks[i];
                          final cat = catMap[t.categoryId];
                          return TaskCard(
                            taskId: t.id,
                            title: t.title,
                            status: TaskStatus.values.firstWhere(
                              (s) => s.name == t.status,
                              orElse: () => TaskStatus.pending,
                            ),
                            priority: TaskPriority.values.firstWhere(
                              (p) => p.name == t.priority,
                              orElse: () => TaskPriority.medium,
                            ),
                            categoryName: cat?.name,
                            categoryColor: cat?.flutterColor,
                            dueAt: t.dueAt,
                            isOverdue: t.isOverdue,
                            isDone: t.isDone,
                            onTap: () {
                              Navigator.pop(ctx);
                              ctx.push(AppRoutes.taskDetailPath(t.id));
                            },
                          );
                        },
                      ),
              ),
              // Add task button
              Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + bottomPad),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      context.push(AppRoutes.taskNew);
                    },
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text(
                      'Add task for this day',
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.accent,
                      side: BorderSide(
                          color: AppColors.accent.withOpacity(0.5)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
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