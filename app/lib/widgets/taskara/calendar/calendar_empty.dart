// The Calendar's empty states: an indigo block with artwork, a title, one line
// and the white "Add a task" button, as in the calendar-*-empty mockups.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../theme/taskara_metrics.dart';
import '../../../theme/taskara_text.dart';
import '../../../theme/taskara_tokens.dart';
import '../hero/hero_carousel.dart' show heroGradientLine;
import '../states/empty_hero.dart' show AddTaskPill;
import '../taskara_shadow.dart';

/// The indigo block that stands where an empty day's or week's content would.
///
/// With [onSwipe] it takes the sideways swipe the Week view's hero takes.
class CalendarEmptyBlock extends StatefulWidget {
  const CalendarEmptyBlock({
    super.key,
    required this.padding,
    required this.child,
    this.onSwipe,
  });

  final EdgeInsets padding;

  /// A [CalendarEmptyMessage].
  final Widget child;

  /// The block was swiped: 1 for forwards, -1 for back.
  final ValueChanged<int>? onSwipe;

  @override
  State<CalendarEmptyBlock> createState() => _CalendarEmptyBlockState();
}

class _CalendarEmptyBlockState extends State<CalendarEmptyBlock> {
  /// How far the current swipe has gone, leftwards negative.
  double _dragged = 0;

  void _endSwipe(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final fast = velocity.abs() >= TaskaraMetrics.calendarSwipeVelocity;
    final far = _dragged.abs() >= TaskaraMetrics.calendarSwipeDistance;
    if (!fast && !far) return;

    // A flick goes the way it was flicked, whatever the drag did before.
    final forward = (fast ? velocity : _dragged) < 0;
    widget.onSwipe!(forward ? 1 : -1);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    final block = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(TaskaraMetrics.radiusHero),
        gradient: _HeroGradient(colors: [tokens.heroTop, tokens.heroBottom]),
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
      child: Padding(padding: widget.padding, child: widget.child),
    );
    if (widget.onSwipe == null) return block;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => _dragged = 0,
      onHorizontalDragUpdate: (details) => _dragged += details.delta.dx,
      onHorizontalDragEnd: _endSwipe,
      child: block,
    );
  }
}

/// The art over a title, one line and the "Add a task" button, all centred.
class CalendarEmptyMessage extends StatelessWidget {
  const CalendarEmptyMessage({
    super.key,
    required this.art,
    required this.title,
    required this.line,
    required this.onAdd,
    this.artGap = TaskaraMetrics.calendarEmptyArtTitleGap,
  });

  final Widget art;
  final String title;
  final String line;

  /// Called by the button. It does what the add button does.
  final VoidCallback onAdd;

  /// Between the art and the title.
  final double artGap;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Shrunk whole on a screen too narrow for it.
        FittedBox(fit: BoxFit.scaleDown, child: art),
        SizedBox(height: artGap),
        Text(
          title,
          textAlign: TextAlign.center,
          style: TaskaraText.emptyStateTitle.copyWith(
            color: TaskaraAccents.heroText,
          ),
        ),
        const SizedBox(height: TaskaraMetrics.emptyTitleLineGap),
        ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: TaskaraMetrics.calendarEmptyLineMaxWidth,
          ),
          child: Text(
            line,
            textAlign: TextAlign.center,
            style: TaskaraText.greetingDate.copyWith(
              height: 1.4,
              color: TaskaraAccents.emptyHeroLine,
            ),
          ),
        ),
        const SizedBox(height: TaskaraMetrics.calendarEmptyButtonGap),
        AddTaskPill(onTap: onAdd),
      ],
    );
  }
}

/// What follows the days inside the Month view's block when the month is empty:
/// a hairline, and the message under it.
class CalendarEmptyMonthFooter extends StatelessWidget {
  const CalendarEmptyMonthFooter({
    super.key,
    required this.title,
    required this.line,
    required this.onAdd,
  });

  final String title;
  final String line;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: TaskaraMetrics.calendarEmptyHairlineMargin,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(
            height: TaskaraMetrics.calendarEmptyHairlineHeight,
            child: ColoredBox(color: TaskaraAccents.calendarEmptyHairline),
          ),
          Padding(
            padding: TaskaraMetrics.calendarEmptyMonthPadding,
            child: CalendarEmptyMessage(
              art: const EmptyMonthArt(),
              artGap: TaskaraMetrics.calendarEmptyMonthArtTitleGap,
              title: title,
              line: line,
              onAdd: onAdd,
            ),
          ),
        ],
      ),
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

// ── Artwork ─────────────────────────────────────────────────────────────────
// Each painter draws in the coordinates of its mockup's SVG view box.

/// A sun part way over three empty slots.
class EmptyDayArt extends StatelessWidget {
  const EmptyDayArt({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: 'An empty day',
      child: const CustomPaint(
        size: Size(
          TaskaraMetrics.calendarEmptyArtWidth,
          TaskaraMetrics.calendarEmptyArtHeight,
        ),
        painter: _DayPainter(),
      ),
    );
  }
}

/// Seven dashed bars with their day letters.
class EmptyWeekArt extends StatelessWidget {
  const EmptyWeekArt({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: 'An empty week',
      excludeSemantics: true,
      child: const CustomPaint(
        size: Size(
          TaskaraMetrics.calendarEmptyArtWidth,
          TaskaraMetrics.calendarEmptyArtHeight,
        ),
        painter: _WeekPainter(),
      ),
    );
  }
}

/// A wall calendar of dashed days.
class EmptyMonthArt extends StatelessWidget {
  const EmptyMonthArt({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: 'An empty month',
      child: const CustomPaint(
        size: Size(
          TaskaraMetrics.calendarEmptyMonthArtWidth,
          TaskaraMetrics.calendarEmptyMonthArtHeight,
        ),
        painter: _MonthPainter(),
      ),
    );
  }
}

Paint _fill(Color color) => Paint()..color = color;

Paint _stroke(Color color, double width, [StrokeCap cap = StrokeCap.butt]) =>
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = cap
      ..color = color;

/// A rounded rectangle traced as SVG traces one, clockwise from the end of its
/// top left corner, so that dashes start where the mockup's do.
Path _roundedRect(Rect rect, double radius) {
  final corner = Radius.circular(radius);
  return Path()
    ..moveTo(rect.left + radius, rect.top)
    ..lineTo(rect.right - radius, rect.top)
    ..arcToPoint(Offset(rect.right, rect.top + radius), radius: corner)
    ..lineTo(rect.right, rect.bottom - radius)
    ..arcToPoint(Offset(rect.right - radius, rect.bottom), radius: corner)
    ..lineTo(rect.left + radius, rect.bottom)
    ..arcToPoint(Offset(rect.left, rect.bottom - radius), radius: corner)
    ..lineTo(rect.left, rect.top + radius)
    ..arcToPoint(Offset(rect.left + radius, rect.top), radius: corner)
    ..close();
}

/// [path] drawn as SVG's `stroke-dasharray` draws it: [dash] on, [gap] off.
void _dashed(Canvas canvas, Path path, Paint paint, double dash, double gap) {
  for (final metric in path.computeMetrics()) {
    for (var d = 0.0; d < metric.length; d += dash + gap) {
      canvas.drawPath(
        metric.extractPath(d, math.min(d + dash, metric.length)),
        paint,
      );
    }
  }
}

/// The amber plus badge, in a ring that cuts it out from the art behind it.
void _badge(Canvas canvas, Offset centre) {
  const arm = 7.0;
  canvas
    ..drawCircle(centre, 19, _fill(TaskaraAccents.calendarEmptyBadgeRing))
    ..drawCircle(centre, 15.5, _fill(TaskaraAccents.amber))
    ..drawPath(
      Path()
        ..moveTo(centre.dx, centre.dy - arm)
        ..relativeLineTo(0, 2 * arm)
        ..moveTo(centre.dx - arm, centre.dy)
        ..relativeLineTo(2 * arm, 0),
      _stroke(TaskaraAccents.emptyPlus, 2.8, StrokeCap.round),
    );
}

class _DayPainter extends CustomPainter {
  const _DayPainter();

  @override
  void paint(Canvas canvas, Size size) {
    // The sun's path over the day, dashed, and the part it has covered.
    final sky = Rect.fromCircle(center: const Offset(125, 112), radius: 90);
    _dashed(
      canvas,
      Path()..addArc(sky, math.pi, math.pi),
      _stroke(TaskaraAccents.heroLine, 3, StrokeCap.round),
      2,
      9,
    );
    canvas
      // From the horizon to the sun, 72 up and 54 left of the centre.
      ..drawArc(
        sky,
        math.pi,
        math.atan2(72, 54),
        false,
        _stroke(TaskaraAccents.heroText, 3.5, StrokeCap.round),
      )
      ..drawCircle(
        const Offset(71, 40),
        22,
        _fill(TaskaraAccents.calendarEmptySunGlow),
      )
      ..drawCircle(const Offset(71, 40), 14, _fill(TaskaraAccents.amber))
      ..drawLine(
        const Offset(14, 113),
        const Offset(236, 113),
        _stroke(TaskaraAccents.heroLine, 3, StrokeCap.round),
      );

    for (final left in const [72.0, 113.0, 154.0]) {
      _dashed(
        canvas,
        _roundedRect(Rect.fromLTWH(left, 72, 34, 28), 9),
        _stroke(TaskaraAccents.calendarEmptyDash, 2),
        4,
        5,
      );
    }

    canvas
      ..drawCircle(
        const Offset(125, 14),
        3,
        _fill(TaskaraAccents.calendarEmptyDot),
      )
      ..drawCircle(
        const Offset(196, 34),
        2.5,
        _fill(TaskaraAccents.calendarEmptyDotFaint),
      )
      ..drawCircle(
        const Offset(30, 62),
        2.5,
        _fill(TaskaraAccents.calendarEmptyDotFaint),
      );
    _badge(canvas, const Offset(214, 112));
  }

  @override
  bool shouldRepaint(_DayPainter old) => false;
}

/// The art is a picture of a week, not the week shown: its marked day and its
/// badge stay on Tuesday, as drawn.
class _WeekPainter extends CustomPainter {
  const _WeekPainter();

  /// The top and height of each day's bar, Monday first.
  static const List<(double, double)> _bars = [
    (74, 34),
    (46, 62),
    (64, 44),
    (78, 30),
    (56, 52),
    (70, 38),
    (84, 24),
  ];

  static const List<String> _letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  static const int _marked = 1;

  @override
  void paint(Canvas canvas, Size size) {
    _dashed(
      canvas,
      Path()
        ..moveTo(12, 112)
        ..lineTo(238, 112),
      _stroke(TaskaraAccents.heroLine, 2, StrokeCap.round),
      2,
      6,
    );

    for (final (index, (top, height)) in _bars.indexed) {
      final left = 22.0 + 31 * index;
      final bar = _roundedRect(Rect.fromLTWH(left, top, 20, height), 7);
      canvas.drawPath(bar, _fill(TaskaraAccents.calendarEmptyFill));
      _dashed(
        canvas,
        bar,
        _stroke(TaskaraAccents.calendarEmptyDash, 2),
        4,
        5,
      );
      _letter(canvas, index, centre: left + 10);
    }

    _badge(canvas, const Offset(63, 34));
  }

  /// The letters are part of the art, so they keep their size.
  void _letter(Canvas canvas, int index, {required double centre}) {
    final style = index == _marked
        ? TaskaraText.calendarEmptyLetterMarked.copyWith(
            color: TaskaraAccents.heroText,
          )
        : TaskaraText.calendarEmptyLetter.copyWith(
            color: TaskaraAccents.heroTextFaint,
          );
    final painter = TextPainter(
      text: TextSpan(text: _letters[index], style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    final baseline = painter.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    painter
      ..paint(canvas, Offset(centre - painter.width / 2, 130 - baseline))
      ..dispose();
  }

  @override
  bool shouldRepaint(_WeekPainter old) => false;
}

class _MonthPainter extends CustomPainter {
  const _MonthPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final page = _roundedRect(const Rect.fromLTWH(10, 12, 140, 92), 16);
    canvas
      ..drawPath(page, _fill(TaskaraAccents.calendarEmptyFill))
      ..drawPath(page, _stroke(TaskaraAccents.calendarEmptyOutline, 2))
      ..drawLine(
        const Offset(10, 32),
        const Offset(150, 32),
        _stroke(TaskaraAccents.heroLine, 2),
      );

    // The two rings the page hangs on.
    final ring = _stroke(TaskaraAccents.heroText, 4, StrokeCap.round);
    canvas
      ..drawLine(const Offset(48, 4), const Offset(48, 20), ring)
      ..drawLine(const Offset(112, 4), const Offset(112, 20), ring);

    // Five days across and three down, one of them filled.
    for (var row = 0; row < 3; row++) {
      for (var column = 0; column < 5; column++) {
        final cell = Rect.fromLTWH(22.0 + 23 * column, 38.0 + 19 * row, 17, 13);
        if (row == 1 && column == 3) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(cell, const Radius.circular(4)),
            _fill(TaskaraAccents.amber),
          );
        } else {
          _dashed(
            canvas,
            _roundedRect(cell, 4),
            _stroke(TaskaraAccents.calendarEmptyDash, 1.6),
            3,
            4,
          );
        }
      }
    }

    // The badge overhangs the view box, as in the mockup.
    _badge(canvas, const Offset(150, 98));
    canvas
      ..drawCircle(
        const Offset(2, 52),
        2.5,
        _fill(TaskaraAccents.calendarEmptyDotFaint),
      )
      ..drawCircle(
        const Offset(166, 30),
        3,
        _fill(TaskaraAccents.calendarEmptyDot),
      );
  }

  @override
  bool shouldRepaint(_MonthPainter old) => false;
}
