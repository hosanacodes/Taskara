import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../models/calendar_data.dart';
import '../../../theme/taskara_metrics.dart';
import '../../../theme/taskara_text.dart';
import '../../../theme/taskara_tokens.dart';
import '../motion/taskara_motion.dart';
import 'calendar_morph.dart';

/// The Week view's indigo hero: the week's dates and totals beside a bar for
/// each of its days. A swipe moves a week.
///
/// The bars grow from the base line, Monday first, when the Week view becomes
/// the view on screen. After that they only move from one height to another,
/// when the week or a count changes. Under a [DashboardMotionScope] the hero
/// remembers what it last showed, so opening the Calendar on the same week
/// again grows nothing.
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

class _WeekHeroState extends State<WeekHero>
    with SingleTickerProviderStateMixin {
  /// The chart's height and the padding round it. The text beside it is lower.
  static final double _height = TaskaraMetrics.calendarWeekHeroPadding.vertical +
      TaskaraMetrics.calendarChartHeight;

  /// Key in [DashboardMotionMemory]: the week and the heights last shown.
  static const String _motionId = 'calendar.weekBars';

  /// How far the current swipe has gone, leftwards negative.
  double _dragged = 0;

  /// Runs [_move] from its start to its end.
  late final AnimationController _bars = AnimationController(
    vsync: this,
    value: 1,
  );

  /// What the bars are doing, or have done. Nothing is drawn before the first.
  _BarMove _move = _BarMove.none;

  /// Whether the bars have been shown, by growing or at once.
  bool _started = false;

  /// Whether the hero came in through the card morph, from Day or Month.
  bool? _viaMorph;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncBars();
  }

  @override
  void didUpdateWidget(WeekHero old) {
    super.didUpdateWidget(old);
    _syncBars();
  }

  @override
  void dispose() {
    _bars.dispose();
    super.dispose();
  }

  /// Decides what the bars do with the days there are now. In order:
  /// - Remove animations on: full height at once.
  /// - First shown through the card morph: grow from the base line, once the
  ///   card's new content begins to fade in.
  /// - First shown otherwise: grow, unless this week was shown before in this
  ///   app run. Then rest at once, or move from the heights it had.
  /// - After that: move from the heights on screen when they change.
  void _syncBars() {
    final scope = CalendarMorphScope.maybeOf(context);
    final arriving =
        scope != null && scope.moving && scope.morph.view == scope.view;
    _viaMorph ??= arriving;
    final reduce = MediaQuery.disableAnimationsOf(context);

    final days = widget.days;
    if (days == null) return;

    final target = _barHeights(days);
    final memory = DashboardMotionScope.maybeOf(context);
    final values = <Object?>[widget.range.first, ...target];
    final last = memory?.artValues(_motionId);
    memory?.rememberArt(_motionId, values);

    if (reduce) {
      _started = true;
      _rest(target);
      return;
    }

    if (!_started) {
      _started = true;
      if (_viaMorph!) {
        // Days that load late may find the content already fading in.
        final waits = arriving && scope.morph.opacityOf(scope.view) <= 0;
        _grow(
          target,
          delayMs: waits ? TaskaraMetrics.motionWeekBarMorphDelayMs : 0,
        );
      } else if (last == null || last.first != widget.range.first) {
        _grow(target, delayMs: 0);
      } else if (!listEquals(last, values)) {
        _play(
          _BarMove(
            from: [for (final height in last.skip(1)) height! as double],
            to: target,
          ),
        );
      } else {
        _rest(target);
      }
      return;
    }

    if (!listEquals(_move.to, target)) {
      _play(_BarMove(from: _move.heightsAt(_bars.value), to: target));
    }
  }

  void _grow(List<double> target, {required int delayMs}) {
    _play(
      _BarMove(
        from: List.filled(target.length, 0),
        to: target,
        delayMs: delayMs,
        stepMs: TaskaraMetrics.motionWeekBarStep,
      ),
    );
  }

  void _play(_BarMove move) {
    setState(() => _move = move);
    _bars
      ..duration = Duration(milliseconds: move.totalMs)
      ..forward(from: 0);
  }

  void _rest(List<double> target) {
    if (!listEquals(_move.to, target)) {
      setState(() => _move = _BarMove(from: target, to: target));
    }
    _bars
      ..stop()
      ..value = 1;
  }

  /// [day]'s entries that are tasks: events are in no count.
  static Iterable<CalendarEntry> _tasksOf(CalendarDay day) =>
      day.entries.where((entry) => !entry.isEvent);

  /// Each day's bar height at rest, Monday first.
  static List<double> _barHeights(List<CalendarDay> days) {
    const base = TaskaraMetrics.calendarChartBarBase;
    double heightFor(int tasks) =>
        base + TaskaraMetrics.calendarChartBarPerTask * tasks;

    final counts = [for (final day in days) _tasksOf(day).length];
    final most = counts.fold(0, math.max<int>);
    // A day past the full height scales every bar down to fit it there.
    final scale = most > TaskaraMetrics.calendarChartFullTasks
        ? heightFor(TaskaraMetrics.calendarChartFullTasks) / heightFor(most)
        : 1.0;

    return [
      for (final count in counts)
        // A day without tasks has the faint stub, today's too.
        count == 0 ? base : heightFor(count) * scale,
    ];
  }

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
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: TaskaraMetrics.screenMarginCard,
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => _dragged = 0,
        onHorizontalDragUpdate: (details) => _dragged += details.delta.dx,
        onHorizontalDragEnd: _endSwipe,
        child: CalendarMorphCard(
          child: SizedBox(
            height: _height,
            child: Padding(
              padding: TaskaraMetrics.calendarWeekHeroPadding,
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
            ),
          ),
        ),
      ),
    );
  }

  /// "30 Nov – 6 Dec", "15 tasks" and "2 done, 13 to go". Projected entries
  /// count. The counts are blank while the week loads.
  Widget _summary() {
    final days = widget.days;
    final date = DateFormat('d MMM');
    final total = days?.fold(0, (sum, day) => sum + _tasksOf(day).length);
    final done = days?.fold(
      0,
      (sum, day) => sum + _tasksOf(day).where((entry) => entry.isDone).length,
    );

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
        if (widget.days?[i] case final day?) _tasksOf(day).length else null,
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
      // The bars repaint alone while they move.
      child: RepaintBoundary(
        child: CustomPaint(
          size: const Size(
            TaskaraMetrics.calendarChartWidth,
            TaskaraMetrics.calendarChartHeight,
          ),
          painter: _BarsPainter(
            progress: _bars,
            move: _move,
            counts: counts,
            letters: [
              for (final date in dates) DateFormat('EEEEE').format(date),
            ],
            // -1 in a week without today: no bar stands out.
            today: dates.indexOf(widget.today),
          ),
        ),
      ),
    );
  }
}

/// The bars going from one set of heights to another: each takes
/// [TaskaraMetrics.motionWeekBarMs], the first after [delayMs] and each next
/// one [stepMs] later.
class _BarMove {
  const _BarMove({
    required this.from,
    required this.to,
    this.delayMs = 0,
    this.stepMs = 0,
  });

  static const _BarMove none = _BarMove(from: [], to: []);

  final List<double> from;
  final List<double> to;
  final int delayMs;
  final int stepMs;

  int get totalMs =>
      delayMs +
      stepMs * math.max<int>(0, to.length - 1) +
      TaskaraMetrics.motionWeekBarMs;

  /// Bar [index]'s height with [progress], 0 to 1, of the whole move done.
  double heightAt(int index, double progress) {
    if (index >= to.length) return 0;
    final eased = TaskaraMotion.step(
      progress * totalMs,
      delayMs + stepMs * index,
      TaskaraMetrics.motionWeekBarMs,
    );
    return lerpDouble(from[index], to[index], eased)!;
  }

  List<double> heightsAt(double progress) => [
        for (var i = 0; i < to.length; i++) heightAt(i, progress),
      ];
}

/// Seven bars on a dashed line, with their day letters under it.
class _BarsPainter extends CustomPainter {
  const _BarsPainter({
    required this.progress,
    required this.move,
    required this.counts,
    required this.letters,
    required this.today,
  }) : super(repaint: progress);

  /// How far [move] has gone, 0 to 1.
  final Animation<double> progress;

  /// The bars' heights, from and to.
  final _BarMove move;

  /// Tasks per day, Monday first. Null draws no bar.
  final List<int?> counts;

  final List<String> letters;

  /// Today's index, or -1.
  final int today;

  @override
  void paint(Canvas canvas, Size size) {
    _paintBaseLine(canvas);

    final done = progress.value;

    for (var i = 0; i < counts.length; i++) {
      final left = TaskaraMetrics.calendarChartFirstBar +
          TaskaraMetrics.calendarChartBarSpacing * i;
      final count = counts[i];
      final height = move.heightAt(i, done);

      if (count != null && height > 0) {
        // A day without tasks has the faint stub, today's too.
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
      old.progress != progress ||
      old.move != move ||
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
