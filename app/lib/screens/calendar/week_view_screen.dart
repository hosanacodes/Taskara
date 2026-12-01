// lib/screens/calendar/week_view_screen.dart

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
import 'package:taskara/widgets/task_chip.dart';
import 'package:taskara/widgets/status_badge.dart';
import 'package:taskara/screens/task/task_detail_screen.dart';
// ─────────────────────────────────────────────────────────────────────────────
// Screen
// ─────────────────────────────────────────────────────────────────────────────

class WeekViewScreen extends ConsumerStatefulWidget {
  const WeekViewScreen({super.key});

  @override
  ConsumerState<WeekViewScreen> createState() => _WeekViewScreenState();
}

class _WeekViewScreenState extends ConsumerState<WeekViewScreen> {
  // Monday of the currently displayed week
  DateTime _weekStart = _mondayOf(DateTime.now());

  static DateTime _mondayOf(DateTime dt) =>
      dt.subtract(Duration(days: dt.weekday - 1));

  List<DateTime> get _days =>
      List.generate(7, (i) => _weekStart.add(Duration(days: i)));

  void _prevWeek() =>
      setState(() => _weekStart = _weekStart.subtract(const Duration(days: 7)));
  void _nextWeek() =>
      setState(() => _weekStart = _weekStart.add(const Duration(days: 7)));
  void _goToday() =>
      setState(() => _weekStart = _mondayOf(DateTime.now()));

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
          _WeekAppBar(
            weekStart: _weekStart,
            onPrev: _prevWeek,
            onNext: _nextWeek,
            onToday: _goToday,
            primary: primary,
            secondary: secondary,
          ),
          // ── Day headers ──────────────────────────────────────────────────
          _DayHeaders(days: _days, isDark: isDark, secondary: secondary),
          const SizedBox(height: 4),
          // ── Day columns ──────────────────────────────────────────────────
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                bottom: TaskaraMetrics.fabClearance(context),
              ),
              child: _WeekGrid(
                days: _days,
                catMap: catMap,
                isDark: isDark,
                secondary: secondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// App bar
// ─────────────────────────────────────────────────────────────────────────────

class _WeekAppBar extends StatelessWidget {
  final DateTime weekStart;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onToday;
  final Color primary;
  final Color secondary;

  const _WeekAppBar({
    required this.weekStart,
    required this.onPrev,
    required this.onNext,
    required this.onToday,
    required this.primary,
    required this.secondary,
  });

  static String _rangeLabel(DateTime start) {
    final end     = start.add(const Duration(days: 6));
    const months  = ['Jan','Feb','Mar','Apr','May','Jun',
                     'Jul','Aug','Sep','Oct','Nov','Dec'];
    if (start.month == end.month) {
      return '${months[start.month - 1]} ${start.day} – ${end.day}, ${start.year}';
    }
    return '${months[start.month - 1]} ${start.day} – ${months[end.month - 1]} ${end.day}';
  }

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
              _rangeLabel(weekStart),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 15,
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
// Day headers row — Mon/10  Tue/11 …
// ─────────────────────────────────────────────────────────────────────────────

class _DayHeaders extends StatelessWidget {
  final List<DateTime> days;
  final bool isDark;
  final Color secondary;

  const _DayHeaders({
    required this.days,
    required this.isDark,
    required this.secondary,
  });

  static const _abbr = ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'];

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: days.map((day) {
          final isToday = day.year == now.year &&
              day.month == now.month &&
              day.day == now.day;
          return Expanded(
            child: Column(
              children: [
                Text(
                  _abbr[day.weekday - 1],
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isToday ? AppColors.accent : secondary,
                  ),
                ),
                const SizedBox(height: 2),
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: isToday ? AppColors.accent : Colors.transparent,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      '${day.day}',
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isToday
                            ? Colors.white
                            : (isDark
                                ? AppColors.textPrimaryDark
                                : AppColors.textPrimaryLight),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Week grid — 7 columns, each loaded independently
// ─────────────────────────────────────────────────────────────────────────────

class _WeekGrid extends StatelessWidget {
  final List<DateTime> days;
  final Map<String, Category> catMap;
  final bool isDark;
  final Color secondary;

  const _WeekGrid({
    required this.days,
    required this.catMap,
    required this.isDark,
    required this.secondary,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: days.map((day) {
        return Expanded(
          child: _DayColumn(
            day: day,
            catMap: catMap,
            isDark: isDark,
            secondary: secondary,
          ),
        );
      }).toList(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Single day column
// ─────────────────────────────────────────────────────────────────────────────

class _DayColumn extends ConsumerWidget {
  final DateTime day;
  final Map<String, Category> catMap;
  final bool isDark;
  final Color secondary;

  const _DayColumn({
    required this.day,
    required this.catMap,
    required this.isDark,
    required this.secondary,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasksAsync = ref.watch(tasksForDayProvider(day));
    final tasks = tasksAsync.value ?? [];
    final now   = DateTime.now();
    final isToday = day.year == now.year &&
        day.month == now.month &&
        day.day == now.day;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 1),
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(
            color: secondary.withOpacity(0.1),
            width: 0.5,
          ),
        ),
      ),
      child: Column(
        children: [
          // Column top accent for today
          Container(
            height: 2,
            color: isToday ? AppColors.accent.withOpacity(0.5) : Colors.transparent,
          ),
          const SizedBox(height: 4),

          if (tasks.isEmpty)
            const SizedBox(height: 8)
          else
            ...tasks.take(3).map((t) {
              final cat = catMap[t.categoryId];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                child: TaskChip(
                  title: t.title,
                  categoryColor: cat?.flutterColor ?? AppColors.accent,
                  status: TaskStatus.values.firstWhere(
                    (s) => s.name == t.status,
                    orElse: () => TaskStatus.pending,
                  ),
                  onTap: () => TaskDetailScreen.show(context, t.id),
                ),
              );
            }),

          if (tasks.length > 3)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
              child: MoreTasksChip(count: tasks.length - 3),
            ),
        ],
      ),
    );
  }
}