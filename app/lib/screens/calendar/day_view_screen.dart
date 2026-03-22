// lib/screens/calendar/day_view_screen.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:taskara/models/task.dart';
import 'package:taskara/models/category.dart';
import 'package:taskara/providers/task_providers.dart';
import 'package:taskara/providers/category_providers.dart';
import 'package:taskara/theme/app_colors.dart';
import 'package:taskara/theme/glass_theme.dart';
import 'package:taskara/router/app_router.dart';
import 'package:taskara/widgets/overdue_banner.dart';
import 'package:taskara/widgets/status_badge.dart';
import 'package:taskara/widgets/glass_container.dart';

// ── Constants ─────────────────────────────────────────────────────────────────

const double _hourHeight    = 64.0; // px per hour on the timeline
const int    _startHour     = 6;    // 06:00
const int    _endHour       = 23;   // 23:00 (last label)
const double _timeColWidth  = 52.0;

// ─────────────────────────────────────────────────────────────────────────────
// Screen
// ─────────────────────────────────────────────────────────────────────────────

class DayViewScreen extends ConsumerStatefulWidget {
  const DayViewScreen({super.key});

  @override
  ConsumerState<DayViewScreen> createState() => _DayViewScreenState();
}

class _DayViewScreenState extends ConsumerState<DayViewScreen> {
  DateTime _selectedDay = DateTime.now();
  final _scrollCtrl = ScrollController();
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToNow());
    // Refresh current-time line every minute
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _ticker?.cancel();
    super.dispose();
  }

  void _scrollToNow() {
    final now    = DateTime.now();
    final offset = _timeToY(now.hour, now.minute) - 120;
    if (_scrollCtrl.hasClients) {
      _scrollCtrl.animateTo(
        offset.clamp(0.0, _scrollCtrl.position.maxScrollExtent),
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOut,
      );
    }
  }

  void _goTo(DateTime day) => setState(() => _selectedDay = day);

  void _prevDay() => _goTo(_selectedDay.subtract(const Duration(days: 1)));
  void _nextDay() => _goTo(_selectedDay.add(const Duration(days: 1)));

  @override
  Widget build(BuildContext context) {
    final isDark    = Theme.of(context).brightness == Brightness.dark;
    final primary   = isDark ? AppColors.textPrimaryDark   : AppColors.textPrimaryLight;
    final secondary = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final topPad    = MediaQuery.of(context).padding.top;

    final tasksAsync = ref.watch(tasksForDayProvider(_selectedDay));
    final catMap = <String, Category>{
      for (final c in ref.watch(categoriesProvider).valueOrNull ?? []) c.id: c,
    };

    final tasks     = tasksAsync.valueOrNull ?? [];
    final overdue   = ref.watch(overdueTasksProvider).valueOrNull ?? [];
    final allDay    = tasks.where((t) => t.startAt == null).toList();
    final timed     = tasks.where((t) => t.startAt != null).toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          SizedBox(height: topPad),
          // ── App bar ──────────────────────────────────────────────────────
          _DayAppBar(
            day: _selectedDay,
            onPrev: _prevDay,
            onNext: _nextDay,
            onToday: () => _goTo(DateTime.now()),
            onDateTap: () => _pickDate(context),
            primary: primary,
            secondary: secondary,
          ),

          // ── Overdue banner ───────────────────────────────────────────────
          OverdueBanner(count: overdue.length),

          // ── All-day strip ────────────────────────────────────────────────
          if (allDay.isNotEmpty)
            _AllDayStrip(tasks: allDay, catMap: catMap, secondary: secondary),

          // ── Timeline ─────────────────────────────────────────────────────
          Expanded(
            child: tasksAsync.when(
              loading: () => const Center(
                child: CircularProgressIndicator(color: AppColors.accent),
              ),
              error: (_, __) => const SizedBox.shrink(),
              data: (_) => _Timeline(
                scrollCtrl: _scrollCtrl,
                timedTasks: timed,
                catMap: catMap,
                selectedDay: _selectedDay,
                isDark: isDark,
                secondary: secondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickDate(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDay,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: ColorScheme.fromSeed(
            seedColor: AppColors.accent,
            brightness: Theme.of(ctx).brightness,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) _goTo(picked);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// App bar
// ─────────────────────────────────────────────────────────────────────────────

class _DayAppBar extends StatelessWidget {
  final DateTime day;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onToday;
  final VoidCallback onDateTap;
  final Color primary;
  final Color secondary;

  const _DayAppBar({
    required this.day,
    required this.onPrev,
    required this.onNext,
    required this.onToday,
    required this.onDateTap,
    required this.primary,
    required this.secondary,
  });

  static String _fmt(DateTime dt) {
    const days   = ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'];
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${days[dt.weekday - 1]}, ${dt.day} ${months[dt.month - 1]} ${dt.year}';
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
            child: GestureDetector(
              onTap: onDateTap,
              child: Text(
                _fmt(day),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: primary,
                ),
              ),
            ),
          ),
          IconButton(
            icon: Icon(Icons.chevron_right_rounded, color: primary, size: 26),
            onPressed: onNext,
          ),
          IconButton(
            icon: Icon(Icons.today_rounded, color: AppColors.accent, size: 22),
            tooltip: 'Today',
            onPressed: onToday,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// All-day strip
// ─────────────────────────────────────────────────────────────────────────────

class _AllDayStrip extends StatelessWidget {
  final List<Task> tasks;
  final Map<String, Category> catMap;
  final Color secondary;

  const _AllDayStrip({
    required this.tasks,
    required this.catMap,
    required this.secondary,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: _timeColWidth,
            child: Text(
              'All day',
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 11,
                color: secondary,
              ),
              textAlign: TextAlign.right,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: tasks.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, i) {
                final t   = tasks[i];
                final cat = catMap[t.categoryId];
                final clr = cat?.flutterColor ?? AppColors.accent;
                return GestureDetector(
                  onTap: () => context.push(AppRoutes.taskDetailPath(t.id)),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: clr.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: clr.withOpacity(0.5)),
                    ),
                    child: Text(
                      t.title,
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: clr,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Timeline
// ─────────────────────────────────────────────────────────────────────────────

double _timeToY(int hour, int minute) =>
    (hour - _startHour + minute / 60) * _hourHeight;

class _Timeline extends StatelessWidget {
  final ScrollController scrollCtrl;
  final List<Task> timedTasks;
  final Map<String, Category> catMap;
  final DateTime selectedDay;
  final bool isDark;
  final Color secondary;

  const _Timeline({
    required this.scrollCtrl,
    required this.timedTasks,
    required this.catMap,
    required this.selectedDay,
    required this.isDark,
    required this.secondary,
  });

  bool get _isToday {
    final now = DateTime.now();
    return selectedDay.year == now.year &&
        selectedDay.month == now.month &&
        selectedDay.day == now.day;
  }

  @override
  Widget build(BuildContext context) {
    final totalHours = _endHour - _startHour + 1;
    final totalH     = totalHours * _hourHeight + 40;
    final now        = DateTime.now();
    final nowY       = _isToday ? _timeToY(now.hour, now.minute) : -1.0;

    return SingleChildScrollView(
      controller: scrollCtrl,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 80),
      child: SizedBox(
        height: totalH,
        child: Stack(
          children: [
            // ── Hour lines & labels ────────────────────────────────────────
            ...List.generate(totalHours, (i) {
              final hour = _startHour + i;
              final y    = i * _hourHeight;
              return Positioned(
                top: y,
                left: 0,
                right: 0,
                child: _HourRow(
                  hour: hour,
                  secondary: secondary,
                  isDark: isDark,
                ),
              );
            }),

            // ── Task cards ─────────────────────────────────────────────────
            ...timedTasks.map((t) {
              final start  = t.startAt!;
              final dur    = t.durationMins ?? 60;
              final top    = _timeToY(start.hour, start.minute);
              final height = (dur / 60) * _hourHeight;

              return Positioned(
                top: top,
                left: _timeColWidth + 8,
                right: 16,
                height: height.clamp(48, double.infinity),
                child: _TimelineTaskCard(
                  task: t,
                  category: catMap[t.categoryId],
                  isDark: isDark,
                ),
              );
            }),

            // ── Current time line ──────────────────────────────────────────
            if (_isToday && nowY >= 0)
              Positioned(
                top: nowY - 1,
                left: _timeColWidth,
                right: 0,
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      margin: const EdgeInsets.only(right: 0),
                      decoration: const BoxDecoration(
                        color: AppColors.statusOverdue,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Expanded(
                      child: Container(
                        height: 1.5,
                        color: AppColors.statusOverdue,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HourRow extends StatelessWidget {
  final int hour;
  final Color secondary;
  final bool isDark;

  const _HourRow({
    required this.hour,
    required this.secondary,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final label = '${hour.toString().padLeft(2, '0')}:00';
    return SizedBox(
      height: _hourHeight,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: _timeColWidth,
            child: Padding(
              padding: const EdgeInsets.only(right: 8, top: 2),
              child: Text(
                label,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 11,
                  color: secondary.withOpacity(0.6),
                ),
              ),
            ),
          ),
          Expanded(
            child: Container(
              height: 1,
              color: secondary.withOpacity(0.12),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Timeline task card
// ─────────────────────────────────────────────────────────────────────────────

class _TimelineTaskCard extends ConsumerWidget {
  final Task task;
  final Category? category;
  final bool isDark;

  const _TimelineTaskCard({
    required this.task,
    required this.category,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clr    = category?.flutterColor ?? AppColors.accent;
    final primary = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final isOver  = task.isOverdue;

    return GestureDetector(
      onTap: () => context.push(AppRoutes.taskDetailPath(task.id)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            color: isOver
                ? AppColors.statusOverdue.withOpacity(0.10)
                : (isDark
                    ? Colors.white.withOpacity(0.07)
                    : Colors.white.withOpacity(0.55)),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isOver
                  ? AppColors.statusOverdue.withOpacity(0.35)
                  : Colors.white.withOpacity(isDark ? 0.12 : 0.6),
              width: 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Category colour bar
              Container(width: 4, color: clr),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.title,
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: primary,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (task.startAt != null && task.durationMins != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          _timeRange(task.startAt!, task.durationMins!),
                          style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 11,
                            color: primary.withOpacity(0.55),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 6, top: 6),
                child: StatusBadge(
                  status: TaskStatus.fromString(task.status),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _timeRange(DateTime start, int durationMins) {
    final end = start.add(Duration(minutes: durationMins));
    String fmt(DateTime dt) =>
        '${dt.hour.toString().padLeft(2,'0')}:${dt.minute.toString().padLeft(2,'0')}';
    return '${fmt(start)} – ${fmt(end)}';
  }
}