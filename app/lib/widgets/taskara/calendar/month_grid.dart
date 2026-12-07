import 'package:flutter/material.dart';
// Only the formatter: intl has a TextDirection of its own.
import 'package:intl/intl.dart' show DateFormat;

import '../../../models/calendar_data.dart';
import '../../../theme/taskara_metrics.dart';
import '../../../theme/taskara_text.dart';
import '../../../theme/taskara_tokens.dart';
import '../hero/hero_carousel.dart' show heroGradientLine;
import '../taskara_shadow.dart';

/// The Month view's indigo grid: the weekdays over a row of days for each week
/// of the month, each day with labels for its tasks. A tap selects a day, and a
/// swipe moves a month.
class MonthGrid extends StatefulWidget {
  const MonthGrid({
    super.key,
    required this.range,
    required this.days,
    required this.selected,
    required this.today,
    required this.onSelect,
    required this.onSwipe,
    this.emptyState,
  });

  /// The whole Monday to Sunday weeks that cover the selected day's month. Its
  /// numbers are drawn before [days] has loaded.
  final CalendarRange range;

  /// The range's days with their entries, or null while they load.
  final List<CalendarDay>? days;

  final DateTime selected;
  final DateTime today;

  /// A day was tapped.
  final ValueChanged<DateTime> onSelect;

  /// The grid was swiped: move by this many months, one either way.
  final ValueChanged<int> onSwipe;

  /// For a month without entries: shown under the days, in the same block. The
  /// cells are then shorter and have no labels, other months' days included.
  final Widget? emptyState;

  @override
  State<MonthGrid> createState() => _MonthGridState();
}

class _MonthGridState extends State<MonthGrid> {
  /// How far the current swipe has gone, leftwards negative.
  double _dragged = 0;

  void _endSwipe(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final fast = velocity.abs() >= TaskaraMetrics.calendarSwipeVelocity;
    final far = _dragged.abs() >= TaskaraMetrics.calendarSwipeDistance;
    if (!fast && !far) return;

    // A flick goes the way it was flicked, whatever the drag did before.
    final forward = (fast ? velocity : _dragged) < 0;
    widget.onSwipe(forward ? 1 : -1);
  }

  /// The day [index] places after the grid's first.
  DateTime _date(int index) {
    final first = widget.range.first;
    return DateTime(first.year, first.month, first.day + index);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final first = widget.range.first;
    final last = widget.range.last;
    // Counted in UTC, where no day is an hour short or long.
    final weeks = (DateTime.utc(last.year, last.month, last.day)
                .difference(
                  DateTime.utc(first.year, first.month, first.day),
                )
                .inDays +
            1) ~/
        DateTime.daysPerWeek;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => _dragged = 0,
      onHorizontalDragUpdate: (details) => _dragged += details.delta.dx,
      onHorizontalDragEnd: _endSwipe,
      child: Container(
        padding: TaskaraMetrics.calendarMonthHeroPadding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(TaskaraMetrics.radiusHero),
          gradient: _HeroGradient(
            colors: [tokens.heroTop, tokens.heroBottom],
          ),
          boxShadow: [
            for (final shadow in TaskaraMetrics.calendarWeekHeroShadow)
              taskaraShadow(
                x: shadow.offset.dx,
                y: shadow.offset.dy,
                blur: shadow.blurRadius, // the CSS blur value
                color: shadow.color,
              ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _weekdays(),
            const SizedBox(height: TaskaraMetrics.calendarMonthWeekdayGap),
            for (var week = 0; week < weeks; week++) ...[
              if (week > 0)
                const SizedBox(
                  height: TaskaraMetrics.calendarMonthCellSpacing,
                ),
              Row(
                children: [
                  for (var i = 0; i < DateTime.daysPerWeek; i++) ...[
                    if (i > 0)
                      const SizedBox(
                        width: TaskaraMetrics.calendarMonthCellSpacing,
                      ),
                    Expanded(child: _day(week * DateTime.daysPerWeek + i)),
                  ],
                ],
              ),
            ],
            if (widget.emptyState != null) widget.emptyState!,
          ],
        ),
      ),
    );
  }

  /// Seven equal columns with no space between them, unlike the cells.
  Widget _weekdays() {
    final style = TaskaraText.calendarMonthWeekday.copyWith(
      color: TaskaraAccents.heroTextFaint,
    );

    // Each day is read out with its weekday.
    return ExcludeSemantics(
      child: Row(
        children: [
          for (var i = 0; i < DateTime.daysPerWeek; i++)
            Expanded(
              child: Text(
                DateFormat('EEE').format(_date(i)),
                textAlign: TextAlign.center,
                maxLines: 1,
                softWrap: false,
                style: style,
              ),
            ),
        ],
      ),
    );
  }

  Widget _day(int index) {
    final date = _date(index);
    final selected = widget.selected;
    final inMonth =
        date.year == selected.year && date.month == selected.month;

    return _MonthCell(
      date: date,
      entries: widget.days?[index].entries ?? const [],
      selected: date == selected,
      today: date == widget.today,
      inMonth: inMonth,
      afterMonth: !inMonth && date.isAfter(selected),
      bare: widget.emptyState != null,
      onTap: () => widget.onSelect(date),
    );
  }
}

/// The hero's gradient: as in CSS, its line depends on the shape it fills.
class _HeroGradient extends LinearGradient {
  const _HeroGradient({required super.colors});

  @override
  Shader createShader(Rect rect, {TextDirection? textDirection}) {
    final (begin, end) = heroGradientLine(
      TaskaraTokens.heroGradientAngle,
      rect.size,
    );
    return LinearGradient(begin: begin, end: end, colors: colors)
        .createShader(rect, textDirection: textDirection);
  }
}

/// One day: its number over labels for its first tasks, the open ones before
/// the done, and a count of the rest. A [bare] one is the number alone.
class _MonthCell extends StatelessWidget {
  const _MonthCell({
    required this.date,
    required this.entries,
    required this.selected,
    required this.today,
    required this.inMonth,
    required this.afterMonth,
    required this.bare,
    required this.onTap,
  });

  final DateTime date;
  final List<CalendarEntry> entries;
  final bool selected;
  final bool today;
  final bool inMonth;
  final bool afterMonth;
  final bool bare;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Both halves keep the day's own order: all day first, then by time.
    final ordered = [
      ...entries.where((entry) => !entry.isDone),
      ...entries.where((entry) => entry.isDone),
    ];
    final shown =
        ordered.take(bare ? 0 : TaskaraMetrics.calendarMonthMaxLabels);
    final more = bare ? 0 : ordered.length - shown.length;
    final tasks = switch (entries.length) {
      0 => 'no tasks',
      1 => '1 task',
      final n => '$n tasks',
    };

    Widget cell = Container(
      height: bare
          ? TaskaraMetrics.calendarEmptyMonthCellHeight
          : TaskaraMetrics.calendarMonthCellHeight,
      padding: TaskaraMetrics.calendarMonthCellPadding,
      decoration: selected
          ? BoxDecoration(
              color: TaskaraAccents.monthSelectedFill,
              borderRadius: BorderRadius.circular(
                TaskaraMetrics.calendarMonthCellRadius,
              ),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: _number()),
          for (final entry in shown) ...[
            const SizedBox(height: TaskaraMetrics.calendarMonthCellGap),
            _label(entry),
          ],
          if (more > 0) ...[
            const SizedBox(height: TaskaraMetrics.calendarMonthCellGap),
            _line(
              height: TaskaraMetrics.calendarMonthMoreHeight,
              text: '+$more more',
              style: TaskaraText.calendarMonthMore.copyWith(
                color: TaskaraAccents.monthMoreText,
              ),
            ),
          ],
        ],
      ),
    );
    if (afterMonth) {
      cell = Opacity(
        opacity: TaskaraMetrics.calendarMonthNextOpacity,
        child: cell,
      );
    }

    return Semantics(
      button: true,
      selected: selected,
      label: '${DateFormat('EEEE, d MMMM').format(date)}, '
          '${today ? 'today, ' : ''}$tasks',
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: cell,
      ),
    );
  }

  /// The day's number, in a white circle when it is today.
  Widget _number() {
    return Container(
      width: TaskaraMetrics.calendarMonthNumberSize,
      height: TaskaraMetrics.calendarMonthNumberSize,
      alignment: Alignment.center,
      decoration: today
          ? const BoxDecoration(
              color: TaskaraAccents.heroText,
              shape: BoxShape.circle,
            )
          : null,
      child: Text(
        '${date.day}',
        maxLines: 1,
        softWrap: false,
        style: today
            ? TaskaraText.calendarMonthNumberToday.copyWith(
                color: TaskaraAccents.heroButtonText,
              )
            : TaskaraText.calendarMonthNumber.copyWith(
                color: inMonth
                    ? TaskaraAccents.heroText
                    : TaskaraAccents.monthOutsideDay,
              ),
      ),
    );
  }

  /// A task's title on a frosted label: white on today's cell, and coral text
  /// on the frosted one for an overdue task wherever it is.
  Widget _label(CalendarEntry entry) {
    final solid = today && !entry.isOverdue;
    final Color text;
    if (entry.isOverdue) {
      text = TaskaraAccents.monthOverdueLabelText;
    } else if (solid) {
      text = TaskaraAccents.monthTodayLabelText;
    } else {
      text = TaskaraAccents.monthLabelText;
    }

    // The clip is the label's own edge, so the title runs on to it.
    final label = ClipRRect(
      borderRadius: BorderRadius.circular(
        TaskaraMetrics.calendarMonthLabelRadius,
      ),
      child: ColoredBox(
        color:
            solid ? TaskaraAccents.heroText : TaskaraAccents.monthLabelFill,
        child: _line(
          height: TaskaraMetrics.calendarMonthLabelHeight,
          text: entry.task.title,
          style: TaskaraText.calendarMonthLabel.copyWith(color: text),
        ),
      ),
    );

    return entry.isDone
        ? Opacity(
            opacity: TaskaraMetrics.calendarMonthDoneOpacity,
            child: label,
          )
        : label;
  }

  /// One line of small text in a box of a fixed height, cut off without an
  /// ellipsis. The box keeps its height at a larger font size.
  Widget _line({
    required double height,
    required String text,
    required TextStyle style,
  }) {
    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.only(
          left: TaskaraMetrics.calendarMonthLabelInset,
        ),
        child: OverflowBox(
          alignment: Alignment.centerLeft,
          minWidth: 0,
          maxWidth: double.infinity,
          minHeight: 0,
          maxHeight: double.infinity,
          child: Text(
            text,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.visible,
            style: style,
          ),
        ),
      ),
    );
  }
}
