import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../models/calendar_data.dart';
import '../../../models/category.dart';
import '../../../theme/taskara_metrics.dart';
import '../../../theme/taskara_text.dart';
import '../../../theme/taskara_tokens.dart';
import '../taskara_shadow.dart';

/// Monday to Sunday of the selected day's week: each day's name, number and
/// task dots. A tap selects a day, and a swipe moves a week.
class WeekStrip extends StatefulWidget {
  const WeekStrip({
    super.key,
    required this.range,
    required this.days,
    required this.selected,
    required this.today,
    required this.categories,
    required this.onSelect,
  });

  /// The week shown. Its numbers are drawn before [days] has loaded.
  final CalendarRange range;

  /// The week's days with their entries, or null while they load.
  final List<CalendarDay>? days;

  final DateTime selected;
  final DateTime today;

  /// The live categories, by id.
  final Map<String, Category> categories;

  /// A day was tapped, or the strip swiped to the same day a week away.
  final ValueChanged<DateTime> onSelect;

  @override
  State<WeekStrip> createState() => _WeekStripState();
}

class _WeekStripState extends State<WeekStrip> {
  /// How far the current swipe has gone, leftwards negative.
  double _dragged = 0;

  void _endSwipe(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final fast = velocity.abs() >= TaskaraMetrics.calendarSwipeVelocity;
    final far = _dragged.abs() >= TaskaraMetrics.calendarSwipeDistance;
    if (!fast && !far) return;

    // A flick goes the way it was flicked, whatever the drag did before.
    final forward = (fast ? velocity : _dragged) < 0;
    final day = widget.selected;
    widget.onSelect(
      DateTime(day.year, day.month, day.day + (forward ? 7 : -7)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final first = widget.range.first;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => _dragged = 0,
      onHorizontalDragUpdate: (details) => _dragged += details.delta.dx,
      onHorizontalDragEnd: _endSwipe,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: TaskaraMetrics.screenMarginCard,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < DateTime.daysPerWeek; i++)
              // Loose, so a screen too narrow for seven columns narrows them.
              Flexible(
                child: _day(DateTime(first.year, first.month, first.day + i), i),
              ),
          ],
        ),
      ),
    );
  }

  Widget _day(DateTime date, int index) {
    return _StripDay(
      date: date,
      entries: widget.days?[index].entries ?? const [],
      selected: date == widget.selected,
      today: date == widget.today,
      // The month the header names is the selected day's.
      inMonth: date.month == widget.selected.month,
      categories: widget.categories,
      onTap: () => widget.onSelect(date),
    );
  }
}

class _StripDay extends StatelessWidget {
  const _StripDay({
    required this.date,
    required this.entries,
    required this.selected,
    required this.today,
    required this.inMonth,
    required this.categories,
    required this.onTap,
  });

  final DateTime date;
  final List<CalendarEntry> entries;
  final bool selected;
  final bool today;
  final bool inMonth;
  final Map<String, Category> categories;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final tasks = switch (entries.length) {
      0 => 'no tasks',
      1 => '1 task',
      final n => '$n tasks',
    };

    final Color number;
    if (selected) {
      number = TaskaraAccents.heroText;
    } else if (today) {
      number = tokens.indt;
    } else if (!inMonth) {
      number = tokens.mut2;
    } else {
      number = tokens.ink;
    }

    return Semantics(
      button: true,
      selected: selected,
      label: '${DateFormat('EEEE, d MMMM').format(date)}, $tasks',
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: TaskaraMetrics.calendarStripDayWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                DateFormat('EEE').format(date),
                maxLines: 1,
                softWrap: false,
                style: selected
                    ? TaskaraText.calendarWeekdaySelected
                        .copyWith(color: tokens.indt)
                    : TaskaraText.calendarWeekday.copyWith(color: tokens.mut2),
              ),
              const SizedBox(height: TaskaraMetrics.calendarStripGap),
              Container(
                width: TaskaraMetrics.calendarDayCircleSize,
                height: TaskaraMetrics.calendarDayCircleSize,
                alignment: Alignment.center,
                decoration: selected
                    ? BoxDecoration(
                        color: tokens.ind,
                        shape: BoxShape.circle,
                        boxShadow: [
                          for (final shadow
                              in TaskaraMetrics.calendarDayShadow)
                            taskaraShadow(
                              x: shadow.offset.dx,
                              y: shadow.offset.dy,
                              blur: shadow.blurRadius, // the CSS blur value
                              color: shadow.color,
                            ),
                        ],
                      )
                    : null,
                child: Text(
                  '${date.day}',
                  style: (selected
                          ? TaskaraText.calendarDayNumberSelected
                          : TaskaraText.calendarDayNumber)
                      .copyWith(color: number),
                ),
              ),
              const SizedBox(height: TaskaraMetrics.calendarStripGap),
              _dots(tokens),
            ],
          ),
        ),
      ),
    );
  }

  /// One dot per entry in order, up to the limit: coral when it is overdue,
  /// otherwise its category's colour.
  Widget _dots(TaskaraTokens tokens) {
    Color color(CalendarEntry entry) => entry.isOverdue
        ? TaskaraAccents.coralDot
        : categories[entry.task.categoryId]?.flutterColor ?? tokens.indt;

    return SizedBox(
      height: TaskaraMetrics.calendarDotSize,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final (i, entry)
              in entries.take(TaskaraMetrics.calendarMaxDots).indexed) ...[
            if (i > 0) const SizedBox(width: TaskaraMetrics.calendarDotGap),
            Container(
              width: TaskaraMetrics.calendarDotSize,
              height: TaskaraMetrics.calendarDotSize,
              decoration: BoxDecoration(
                color: color(entry),
                shape: BoxShape.circle,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
