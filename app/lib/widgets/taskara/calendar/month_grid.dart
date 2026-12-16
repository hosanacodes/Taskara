import 'package:flutter/material.dart';
// Only the formatter: intl has a TextDirection of its own.
import 'package:intl/intl.dart' show DateFormat;

import '../../../models/calendar_data.dart';
import '../../../theme/taskara_metrics.dart';
import '../../../theme/taskara_text.dart';
import '../../../theme/taskara_tokens.dart';
import 'calendar_morph.dart';

/// The Month view's indigo grid: the weekdays over a row of days for each week
/// of the month, each day with labels for its tasks and events. A tap selects a
/// day, and a swipe moves a month.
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
      child: CalendarMorphCard(
        child: Padding(
          padding: TaskaraMetrics.calendarMonthHeroPadding,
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
                _week(week),
              ],
              if (widget.emptyState != null) widget.emptyState!,
            ],
          ),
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

  /// One row of days, with the events over several days as bars across them.
  Widget _week(int week) {
    final first = week * DateTime.daysPerWeek;
    final days = widget.days;
    final labels = days == null || widget.emptyState != null
        ? null
        : calendarWeekLabels(
            days.sublist(first, first + DateTime.daysPerWeek),
            slots: TaskaraMetrics.calendarMonthMaxLabels,
          );

    final cells = Row(
      children: [
        for (var i = 0; i < DateTime.daysPerWeek; i++) ...[
          if (i > 0)
            const SizedBox(width: TaskaraMetrics.calendarMonthCellSpacing),
          Expanded(child: _day(first + i, labels?[i])),
        ],
      ],
    );
    final bars = [
      if (labels != null)
        for (final (i, cell) in labels.indexed)
          for (final (slot, entry) in cell.slots.indexed)
            // Where the event starts, or the row does.
            if (entry != null &&
                entry.spanDays > 1 &&
                (i == 0 || entry.spanDay == 1))
              (slot: slot, from: i, entry: entry),
    ];

    return Stack(
      children: [
        cells,
        // The cells under the bars take the taps, and are read out.
        if (bars.isNotEmpty)
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: LayoutBuilder(
                  builder: (context, box) => Stack(
                    children: [
                      for (final bar in bars)
                        _bar(
                          box.maxWidth,
                          slot: bar.slot,
                          from: bar.from,
                          entry: bar.entry,
                          // An event from before the grid starts in its first
                          // cell, as far as the grid shows.
                          titled: bar.entry.spanDay == 1 || week == 0,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// The bar of [entry]'s event, from cell [from] to its last day or the end of
  /// a row that is [width] wide, level with the labels in [slot].
  Widget _bar(
    double width, {
    required int slot,
    required int from,
    required CalendarEntry entry,
    required bool titled,
  }) {
    const spacing = TaskaraMetrics.calendarMonthCellSpacing;
    const padding = TaskaraMetrics.calendarMonthCellPadding;
    final step = (width + spacing) / DateTime.daysPerWeek;
    final left = entry.spanDays - entry.spanDay + 1;
    final room = DateTime.daysPerWeek - from;
    final ends = left <= room;

    return Positioned(
      left: from * step + padding.left,
      width: (ends ? left : room) * step - spacing - padding.horizontal,
      top: padding.top +
          TaskaraMetrics.calendarMonthNumberSize +
          TaskaraMetrics.calendarMonthCellGap +
          slot *
              (TaskaraMetrics.calendarMonthLabelHeight +
                  TaskaraMetrics.calendarMonthCellGap),
      child: _EventLabel(
        entry: entry,
        titled: titled,
        roundStart: entry.spanDay == 1,
        roundEnd: ends,
      ),
    );
  }

  Widget _day(int index, CalendarCellLabels? labels) {
    final date = _date(index);
    final selected = widget.selected;
    final inMonth =
        date.year == selected.year && date.month == selected.month;

    return _MonthCell(
      date: date,
      count: widget.days?[index].totalCount ?? 0,
      labels: labels,
      selected: date == selected,
      today: date == widget.today,
      inMonth: inMonth,
      afterMonth: !inMonth && date.isAfter(selected),
      bare: widget.emptyState != null,
      onTap: () => widget.onSelect(date),
    );
  }
}

/// One day: its number over its labels, and a count of the rest. A [bare] one
/// is the number alone.
class _MonthCell extends StatelessWidget {
  const _MonthCell({
    required this.date,
    required this.count,
    required this.labels,
    required this.selected,
    required this.today,
    required this.inMonth,
    required this.afterMonth,
    required this.bare,
    required this.onTap,
  });

  final DateTime date;

  /// How many tasks and events the day has.
  final int count;

  /// Null for none, and while they load.
  final CalendarCellLabels? labels;
  final bool selected;
  final bool today;
  final bool inMonth;
  final bool afterMonth;
  final bool bare;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final more = labels?.more ?? 0;
    final tasks = switch (count) {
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
          for (final entry in labels?.slots ?? const <CalendarEntry?>[]) ...[
            const SizedBox(height: TaskaraMetrics.calendarMonthCellGap),
            // The row draws a bar over the room a longer event leaves.
            if (entry == null || entry.spanDays > 1)
              const SizedBox(height: TaskaraMetrics.calendarMonthLabelHeight)
            else if (entry.isEvent)
              _EventLabel(entry: entry, onToday: today)
            else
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

/// An event's title in a thin white outline with no fill: a label in one cell,
/// or a bar over several.
class _EventLabel extends StatelessWidget {
  const _EventLabel({
    required this.entry,
    this.onToday = false,
    this.titled = true,
    this.roundStart = true,
    this.roundEnd = true,
  });

  final CalendarEntry entry;

  /// On today's cell the line is solid.
  final bool onToday;

  final bool titled;

  /// Whether the event starts, or ends, at that end of the label. Where it goes
  /// on in another row the end is square.
  final bool roundStart;
  final bool roundEnd;

  @override
  Widget build(BuildContext context) {
    const line = TaskaraMetrics.calendarMonthEventLine;

    // The corners of the label, or of what is inside its line.
    BorderRadius corners({double inset = 0}) {
      Radius corner(bool round) => Radius.circular(
            round ? TaskaraMetrics.calendarMonthLabelRadius - inset : 0,
          );
      return BorderRadius.horizontal(
        left: corner(roundStart),
        right: corner(roundEnd),
      );
    }

    final label = Container(
      height: TaskaraMetrics.calendarMonthLabelHeight,
      decoration: BoxDecoration(
        borderRadius: corners(),
        border: Border.all(
          color: TaskaraAccents.heroText.withValues(
            alpha: onToday ? 1 : TaskaraMetrics.calendarMonthEventLineOpacity,
          ),
          width: line,
        ),
      ),
      child: titled
          // The title runs on to the line, as a task's does to its edge.
          ? ClipRRect(
              borderRadius: corners(inset: line),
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
                    entry.task.title,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    style: TaskaraText.calendarMonthLabel.copyWith(
                      color: TaskaraAccents.heroText,
                    ),
                  ),
                ),
              ),
            )
          : null,
    );

    return entry.isEnded
        ? Opacity(
            opacity: TaskaraMetrics.calendarMonthDoneOpacity,
            child: label,
          )
        : label;
  }
}
