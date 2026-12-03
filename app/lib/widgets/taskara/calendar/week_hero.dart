import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../models/calendar_data.dart';
import '../../../theme/taskara_metrics.dart';
import '../../../theme/taskara_text.dart';
import '../../../theme/taskara_tokens.dart';
import '../hero/hero_carousel.dart' show heroGradientLine;
import '../taskara_shadow.dart';

/// The Week view's indigo hero: the week's dates and totals beside a bar for
/// each of its days. A swipe moves a week.
class WeekHero extends StatefulWidget {
  const WeekHero({
    super.key,
    required this.range,
    required this.days,
    required this.today,
    required this.onSwipe,
  });

  /// The week shown. Its dates are drawn before [days] has loaded.
  final CalendarRange range;

  /// The week's days with their entries, or null while they load.
  final List<CalendarDay>? days;

  final DateTime today;

  /// The hero was swiped: move by this many days, a week either way.
  final ValueChanged<int> onSwipe;

  @override
  State<WeekHero> createState() => _WeekHeroState();
}

class _WeekHeroState extends State<WeekHero> {
  /// The chart's height and the padding round it. The text beside it is lower.
  static final double _height = TaskaraMetrics.calendarWeekHeroPadding.vertical +
      TaskaraMetrics.calendarChartHeight;

  /// How far the current swipe has gone, leftwards negative.
  double _dragged = 0;

  void _endSwipe(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final fast = velocity.abs() >= TaskaraMetrics.calendarSwipeVelocity;
    final far = _dragged.abs() >= TaskaraMetrics.calendarSwipeDistance;
    if (!fast && !far) return;

    // A flick goes the way it was flicked, whatever the drag did before.
    final forward = (fast ? velocity : _dragged) < 0;
    widget.onSwipe(forward ? DateTime.daysPerWeek : -DateTime.daysPerWeek);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: TaskaraMetrics.screenMarginCard,
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => _dragged = 0,
        onHorizontalDragUpdate: (details) => _dragged += details.delta.dx,
        onHorizontalDragEnd: _endSwipe,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final (begin, end) = heroGradientLine(
              TaskaraTokens.heroGradientAngle,
              Size(constraints.maxWidth, _height),
            );

            return Container(
              height: _height,
              padding: TaskaraMetrics.calendarWeekHeroPadding,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(TaskaraMetrics.radiusHero),
                gradient: LinearGradient(
                  begin: begin,
                  end: end,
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
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Shrunk whole on a screen too narrow for it and the chart.
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: _summary(),
                    ),
                  ),
                  const SizedBox(width: TaskaraMetrics.calendarWeekHeroGap),
                  _chart(),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  /// "30 Nov – 6 Dec", "15 tasks" and "2 done, 13 to go". Projected entries
  /// count. The counts are blank while the week loads.
  Widget _summary() {
    final days = widget.days;
    final date = DateFormat('d MMM');
    final total = days?.fold(0, (sum, day) => sum + day.totalCount);
    final done = days?.fold(0, (sum, day) => sum + day.doneCount);

    final String count;
    final String progress;
    if (total == null || done == null) {
      count = '';
      progress = '';
    } else {
      count = total == 1 ? '1 task' : '$total tasks';
      progress = '$done done, ${total - done} to go';
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${date.format(widget.range.first)} – '
          '${date.format(widget.range.last)}',
          maxLines: 1,
          style: TaskaraText.calendarWeekRange.copyWith(
            color: TaskaraAccents.heroTextSecondary,
          ),
        ),
        const SizedBox(height: TaskaraMetrics.calendarWeekHeroLineGap),
        Text(
          count,
          maxLines: 1,
          style: TaskaraText.calendarWeekTotal.copyWith(
            color: TaskaraAccents.heroText,
          ),
        ),
        const SizedBox(height: TaskaraMetrics.calendarWeekHeroLineGap),
        Text(
          progress,
          maxLines: 1,
          style: TaskaraText.calendarWeekProgress.copyWith(
            color: TaskaraAccents.heroTextSecondary,
          ),
        ),
      ],
    );
  }

  Widget _chart() {
    final first = widget.range.first;
    final dates = [
      for (var i = 0; i < DateTime.daysPerWeek; i++)
        DateTime(first.year, first.month, first.day + i),
    ];
    final counts = [
      for (var i = 0; i < DateTime.daysPerWeek; i++)
        widget.days?[i].totalCount,
    ];

    final spoken = [
      for (var i = 0; i < DateTime.daysPerWeek; i++)
        if (counts[i] != null)
          '${DateFormat('EEEE').format(dates[i])} ${counts[i]}',
    ].join(', ');

    return Semantics(
      image: true,
      label: spoken.isEmpty
          ? 'Tasks per day this week'
          : 'Tasks per day this week: $spoken',
      child: CustomPaint(
        size: const Size(
          TaskaraMetrics.calendarChartWidth,
          TaskaraMetrics.calendarChartHeight,
        ),
        painter: _BarsPainter(
          counts: counts,
          letters: [for (final date in dates) DateFormat('EEEEE').format(date)],
          // -1 in a week without today: no bar stands out.
          today: dates.indexOf(widget.today),
        ),
      ),
    );
  }
}

/// Seven bars on a dashed line, with their day letters under it.
class _BarsPainter extends CustomPainter {
  const _BarsPainter({
    required this.counts,
    required this.letters,
    required this.today,
  });

  /// Tasks per day, Monday first. Null draws no bar.
  final List<int?> counts;

  final List<String> letters;

  /// Today's index, or -1.
  final int today;

  @override
  void paint(Canvas canvas, Size size) {
    _paintBaseLine(canvas);

    const base = TaskaraMetrics.calendarChartBarBase;
    double heightFor(int tasks) =>
        base + TaskaraMetrics.calendarChartBarPerTask * tasks;

    final most = counts.fold(0, (most, count) => math.max(most, count ?? 0));
    // A day past the full height scales every bar down to fit it there.
    final scale = most > TaskaraMetrics.calendarChartFullTasks
        ? heightFor(TaskaraMetrics.calendarChartFullTasks) / heightFor(most)
        : 1.0;

    for (var i = 0; i < counts.length; i++) {
      final left = TaskaraMetrics.calendarChartFirstBar +
          TaskaraMetrics.calendarChartBarSpacing * i;
      final count = counts[i];

      if (count != null) {
        // A day without tasks has the faint stub, today's too.
        final height = count == 0 ? base : heightFor(count) * scale;
        final color = count == 0
            ? TaskaraAccents.heroSoftFill
            : i == today
                ? TaskaraAccents.amber
                : TaskaraAccents.heroLine;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              left,
              TaskaraMetrics.calendarChartBarBottom - height,
              TaskaraMetrics.calendarChartBarWidth,
              height,
            ),
            // As SVG rounds a bar lower than its corners.
            Radius.elliptical(
              TaskaraMetrics.calendarChartBarRadius,
              math.min(TaskaraMetrics.calendarChartBarRadius, height / 2),
            ),
          ),
          Paint()..color = color,
        );
      }

      _paintLetter(
        canvas,
        letters[i],
        center: left + TaskaraMetrics.calendarChartBarWidth / 2,
        isToday: i == today,
      );
    }
  }

  void _paintBaseLine(Canvas canvas) {
    const start = TaskaraMetrics.calendarChartBaseInset;
    const end = TaskaraMetrics.calendarChartWidth - start;
    const y = TaskaraMetrics.calendarChartBaseY;
    final paint = Paint()
      ..color = TaskaraAccents.heroLine
      ..strokeWidth = TaskaraMetrics.calendarChartBaseStroke
      ..strokeCap = StrokeCap.round;

    for (var x = start;
        x < end;
        x += TaskaraMetrics.calendarChartBaseDash +
            TaskaraMetrics.calendarChartBaseSpace) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + TaskaraMetrics.calendarChartBaseDash, end), y),
        paint,
      );
    }
  }

  /// The chart keeps its size, so its letters do not follow the system's text
  /// size.
  void _paintLetter(
    Canvas canvas,
    String letter, {
    required double center,
    required bool isToday,
  }) {
    final style = isToday
        ? TaskaraText.calendarChartLetterToday.copyWith(
            color: TaskaraAccents.heroText,
          )
        : TaskaraText.calendarCaption.copyWith(
            color: TaskaraAccents.heroTextFaint,
          );
    final painter = TextPainter(
      text: TextSpan(text: letter, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    final baseline = painter.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    painter
      ..paint(
        canvas,
        Offset(
          center - painter.width / 2,
          TaskaraMetrics.calendarChartLetterBaseline - baseline,
        ),
      )
      ..dispose();
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.today != today ||
      !_same(old.counts, counts) ||
      !_same(old.letters, letters);

  static bool _same(List<Object?> a, List<Object?> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
