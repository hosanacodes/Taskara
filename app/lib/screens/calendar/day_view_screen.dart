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
import 'package:taskara/theme/taskara_metrics.dart';
import 'package:taskara/theme/glass_theme.dart';
import 'package:taskara/router/app_router.dart';
import 'package:taskara/widgets/overdue_banner.dart';
import 'package:taskara/widgets/status_badge.dart';
import 'package:taskara/widgets/glass_container.dart';
import 'package:taskara/screens/task/task_detail_screen.dart';

// ── Constants ─────────────────────────────────────────────────────────────────

const double _hourHeight   = 64.0;
const int    _startHour    = 6;
const int    _endHour      = 23;
const double _timeColWidth = 52.0;

// ── Colours used for state indicators ────────────────────────────────────────

/// Amber used for ongoing-past-due — distinct from the red overdue colour.
const Color _ongoingPastDueColor  = Color(0xFFF59E0B);
/// Subtle tint applied to rollover card backgrounds.
const Color _rolloverTintColor    = Color(0xFF6C63FF); // same as accent, low opacity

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
      for (final c in ref.watch(categoriesProvider).value ?? []) c.id: c,
    };

    final tasks   = tasksAsync.value ?? [];
    final overdue = ref.watch(overdueTasksProvider).value ?? [];
    final allDay  = tasks.where((t) => t.startAt == null && !t.isDone).toList();
    final timed   = tasks.where((t) => t.startAt != null).toList();
    // Done tasks without a startAt go into the all-day strip too
    final doneAllDay = tasks.where((t) => t.isDone && t.startAt == null).toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          SizedBox(height: topPad),
          _DayAppBar(
            day: _selectedDay,
            onPrev: _prevDay,
            onNext: _nextDay,
            onToday: () => _goTo(DateTime.now()),
            onDateTap: () => _pickDate(context),
            primary: primary,
            secondary: secondary,
          ),
          OverdueBanner(count: overdue.length),
          if (allDay.isNotEmpty || doneAllDay.isNotEmpty)
            _AllDayStrip(
              tasks: [...allDay, ...doneAllDay],
              catMap: catMap,
              secondary: secondary,
              selectedDay: _selectedDay,
            ),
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
    const months = ['Jan','Feb','Mar','Apr','May','Jun',
                    'Jul','Aug','Sep','Oct','Nov','Dec'];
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
// All-day strip — tasks with no startAt (undated/rolling + done)
// ─────────────────────────────────────────────────────────────────────────────

class _AllDayStrip extends StatelessWidget {
  final List<Task> tasks;
  final Map<String, Category> catMap;
  final Color secondary;
  final DateTime selectedDay;

  const _AllDayStrip({
    required this.tasks,
    required this.catMap,
    required this.secondary,
    required this.selectedDay,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: secondary.withOpacity(0.1), width: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'All day',
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 11,
              color: secondary.withOpacity(0.6),
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: tasks.map((t) {
              final cat        = catMap[t.categoryId];
              final isRolled   = t.isRolledOver(selectedDay);
              final isPastDue  = t.isOngoingPastDue;
              final clr        = isPastDue
                  ? _ongoingPastDueColor
                  : isRolled
                      ? _rolloverTintColor.withOpacity(0.7)
                      : (cat?.flutterColor ?? AppColors.accent);

              return GestureDetector(
                onTap: () => TaskDetailScreen.show(context, t.id),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: clr.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: clr.withOpacity(0.4), width: 0.8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isRolled)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Icon(
                            Icons.replay_rounded,
                            size: 11,
                            color: _rolloverTintColor.withOpacity(0.8),
                          ),
                        ),
                      if (isPastDue)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Icon(
                            Icons.warning_amber_rounded,
                            size: 11,
                            color: _ongoingPastDueColor,
                          ),
                        ),
                      Text(
                        t.title,
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: clr,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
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
    (hour - _startHour) * _hourHeight + (minute / 60) * _hourHeight;

// ── Column layout helpers ─────────────────────────────────────────────────────

class _TaskLayout {
  final Task task;
  final int column;
  final int totalColumns;
  const _TaskLayout({
    required this.task,
    required this.column,
    required this.totalColumns,
  });
}

/// Assigns each task to a column so that overlapping tasks sit side-by-side
/// (Google Calendar style). Returns a [_TaskLayout] for every task.
List<_TaskLayout> _computeColumnLayout(List<Task> tasks) {
  if (tasks.isEmpty) return [];

  // Sort by start time so we process tasks in chronological order.
  final sorted = [...tasks]..sort((a, b) => a.startAt!.compareTo(b.startAt!));

  // columns[c] = the last task placed in column c (used to check overlap).
  final columns = <Task>[];
  final taskColumn = <String, int>{}; // task.id → column index

  for (final task in sorted) {
    final start = task.startAt!;
    // Find the first column whose last task ends at or before this task starts.
    int col = 0;
    while (col < columns.length) {
      final prev    = columns[col];
      final prevEnd = prev.startAt!.add(Duration(minutes: prev.durationMins ?? 60));
      if (!start.isBefore(prevEnd)) break; // no overlap — slot is free
      col++;
    }
    if (col == columns.length) { columns.add(task); } else { columns[col] = task; }
    taskColumn[task.id] = col;
  }

  // For each task, totalColumns = number of concurrent columns during its span.
  return sorted.map((task) {
    final tStart = task.startAt!;
    final tEnd   = tStart.add(Duration(minutes: task.durationMins ?? 60));

    // Collect the highest column index of any task that overlaps this one.
    int maxCol = 0;
    for (final other in sorted) {
      final oStart = other.startAt!;
      final oEnd   = oStart.add(Duration(minutes: other.durationMins ?? 60));
      final overlaps = tStart.isBefore(oEnd) && tEnd.isAfter(oStart);
      if (overlaps) {
        final c = taskColumn[other.id]!;
        if (c > maxCol) maxCol = c;
      }
    }

    return _TaskLayout(
      task: task,
      column: taskColumn[task.id]!,
      totalColumns: maxCol + 1,
    );
  }).toList();
}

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
      padding: EdgeInsets.only(bottom: TaskaraMetrics.fabClearance(context)),
      child: SizedBox(
        height: totalH,
        child: Stack(
          children: [
            // Hour lines & labels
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

            // Task cards — side-by-side columns for overlapping tasks
            ..._computeColumnLayout(timedTasks).map((layout) {
              final t          = layout.task;
              final start      = t.startAt!;
              final dur        = t.durationMins ?? 60;
              final cardTop    = _timeToY(start.hour, start.minute);
              final cardHeight = (dur / 60) * _hourHeight;
              // Min height: 48px baseline + 20px extra when a state indicator
              // row (Rolled over / Past due) is present to prevent overflow.
              final hasIndicator = t.isRolledOver(selectedDay) || t.isOngoingPastDue;
              final minHeight    = hasIndicator ? 72.0 : 48.0;

              // Available width for the task area (excluding time column + margins)
              const double rightMargin  = 16.0;
              const double colGap       = 4.0;
              final double available    = MediaQuery.of(context).size.width
                  - _timeColWidth - 8 - rightMargin;
              final double colWidth     = (available - colGap * (layout.totalColumns - 1))
                  / layout.totalColumns;
              final double cardLeft     = _timeColWidth + 8
                  + layout.column * (colWidth + colGap);

              return Positioned(
                top: cardTop,
                left: cardLeft,
                width: colWidth,
                height: cardHeight.clamp(minHeight, double.infinity),
                child: _TimelineTaskCard(
                  task: t,
                  category: catMap[t.categoryId],
                  selectedDay: selectedDay,
                  isDark: isDark,
                ),
              );
            }),

            // Current time line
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
  final DateTime selectedDay;
  final bool isDark;

  const _TimelineTaskCard({
    required this.task,
    required this.category,
    required this.selectedDay,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isRolled      = task.isRolledOver(selectedDay);
    final isPastDue     = task.isOngoingPastDue;
    final isOverdue     = task.isOverdue;
    final primary       = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;

    // Determine left-bar and accent colour based on state priority:
    // ongoing-past-due (amber) > overdue (red) > rollover (accent dim) > category
    final Color accentClr;
    if (isPastDue) {
      accentClr = _ongoingPastDueColor;
    } else if (isOverdue) {
      accentClr = AppColors.statusOverdue;
    } else if (isRolled) {
      accentClr = _rolloverTintColor;
    } else {
      accentClr = category?.flutterColor ?? AppColors.accent;
    }

    // Card background
    final Color bgColor;
    if (isPastDue) {
      bgColor = _ongoingPastDueColor.withOpacity(isDark ? 0.10 : 0.08);
    } else if (isOverdue) {
      bgColor = AppColors.statusOverdue.withOpacity(0.10);
    } else if (isRolled) {
      bgColor = _rolloverTintColor.withOpacity(isDark ? 0.08 : 0.06);
    } else {
      bgColor = isDark
          ? Colors.white.withOpacity(0.07)
          : Colors.white.withOpacity(0.55);
    }

    // Border colour
    final Color borderClr;
    if (isPastDue) {
      borderClr = _ongoingPastDueColor.withOpacity(0.40);
    } else if (isOverdue) {
      borderClr = AppColors.statusOverdue.withOpacity(0.35);
    } else if (isRolled) {
      borderClr = _rolloverTintColor.withOpacity(0.30);
    } else {
      borderClr = Colors.white.withOpacity(isDark ? 0.12 : 0.6);
    }

    return GestureDetector(
      onTap: () => TaskDetailScreen.show(context, task.id),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderClr, width: 1),
          ),
          child: Row(
            // FIX: was CrossAxisAlignment.stretch which caused the badge pill
            // to expand to the full card height and overflow its clip rect.
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Category / state colour bar
              Container(width: 4, color: accentClr),
              const SizedBox(width: 8),

              // Title + time range
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // State indicator row — rollover or ongoing-past-due icon
                      if (isRolled || isPastDue)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isPastDue
                                    ? Icons.warning_amber_rounded
                                    : Icons.replay_rounded,
                                size: 12,
                                color: isPastDue
                                    ? _ongoingPastDueColor
                                    : _rolloverTintColor.withOpacity(0.7),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                isPastDue ? 'Past due' : 'Rolled over',
                                style: TextStyle(
                                  fontFamily: 'Nunito',
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: isPastDue
                                      ? _ongoingPastDueColor
                                      : _rolloverTintColor.withOpacity(0.7),
                                ),
                              ),
                            ],
                          ),
                        ),

                      // Task title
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

                      // Time range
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

              // Status badge — top-aligned so it doesn't stretch to card height
              Padding(
                padding: const EdgeInsets.only(right: 8, top: 8),
                child: StatusBadge.fromString(task.status),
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
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    return '${fmt(start)} – ${fmt(end)}';
  }
}