import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/widgets.dart';

import 'package:taskara/models/dashboard_data.dart';
import 'package:taskara/theme/taskara_metrics.dart';
import 'package:taskara/theme/taskara_text.dart';
import 'package:taskara/theme/taskara_tokens.dart';

/// The Recurring hero art: a day of the week, Monday to Sunday, each with a
/// mark. Done: a filled white circle with a tick. Due: an amber ring. None: a
/// soft ring. A dashed loop arrow runs from the later to the earlier of the
/// two most recent days, up to today, that are done or due.
///
/// Drawn from the mockup's SVG (view box `0 -3 212 90`), scaled into its box
/// the way SVG does by default: evenly, to fit, centred. The text is part of
/// the art and ignores the system text size. Labels, day marks, the loop and
/// its arrowhead are painted by separate steps, so each can be animated later.
class RecurringArt extends StatelessWidget {
  const RecurringArt({
    super.key,
    required this.days,
    required this.todayIndex,
    required this.tickColor,
  });

  /// Monday to Sunday. Only the first seven are drawn.
  final List<RecurringDayState> days;

  /// Today's place in [days]: 0 for Monday.
  final int todayIndex;

  /// The tick inside a done circle: the hero's own indigo.
  final Color tickColor;

  /// The days the loop joins, earlier first, or null when fewer than two days
  /// up to [todayIndex] are done or due.
  static (int, int)? loopDays(List<RecurringDayState> days, int todayIndex) {
    final marked = [
      for (var i = 0; i <= math.min(todayIndex, days.length - 1); i++)
        if (days[i] != RecurringDayState.none) i,
    ];
    if (marked.length < 2) return null;
    return (marked[marked.length - 2], marked.last);
  }

  static const List<String> _names = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  @override
  Widget build(BuildContext context) {
    final shown = days.take(_letters.length).toList();
    return Semantics(
      label: [
        for (final (i, state) in shown.indexed)
          '${_names[i]}: ${switch (state) {
            RecurringDayState.done => 'done',
            RecurringDayState.due => 'due',
            RecurringDayState.none => 'nothing',
          }}',
      ].join(', '),
      child: CustomPaint(
        size: const Size(
          TaskaraMetrics.heroArtWidth,
          TaskaraMetrics.heroArtHeight,
        ),
        painter: _RecurringArtPainter(
          days: shown,
          loop: loopDays(shown, todayIndex),
          tickColor: tickColor,
        ),
      ),
    );
  }
}

// Geometry in view box units, read from the mockup's SVG.
const Rect _viewBox = Rect.fromLTWH(0, -3, 212, 90);

const List<String> _letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
const double _firstDayX = 20;
const double _daySpacing = 28;

const double _letterBaseline = 20;
const double _letterFontSize = 12;

const double _markY = 42;
const double _ringRadius = 10;
const double _dueStroke = 2.6;
const double _noneStroke = 2;
const double _doneRadius = 11;

/// `M76 42 l3 3 5 -6` moved 4 left: relative to the circle's centre.
const List<Offset> _tick = [Offset(-4, 0), Offset(-1, 3), Offset(4, -3)];
const double _tickStroke = 2.6;

/// `M132 58 C132 80 76 80 76 62`: leaves the later day below its mark and
/// lands under the earlier one.
const double _loopStartY = 58;
const double _loopControlY = 80;
const double _loopEndY = 62;
const double _loopStroke = 2.4;
const double _loopDash = 4;
const double _loopGap = 4;

/// `M71 66 L76 60 L81 66`, relative to the earlier day.
const List<Offset> _arrowhead = [Offset(-5, 66), Offset(0, 60), Offset(5, 66)];

double _dayX(int index) => _firstDayX + index * _daySpacing;

class _RecurringArtPainter extends CustomPainter {
  _RecurringArtPainter({
    required this.days,
    required this.loop,
    required this.tickColor,
  });

  final List<RecurringDayState> days;
  final (int, int)? loop;
  final Color tickColor;

  @override
  void paint(Canvas canvas, Size size) {
    // preserveAspectRatio="xMidYMid meet".
    final scale = math.min(
      size.width / _viewBox.width,
      size.height / _viewBox.height,
    );
    canvas
      ..save()
      ..translate(
        (size.width - _viewBox.width * scale) / 2 - _viewBox.left * scale,
        (size.height - _viewBox.height * scale) / 2 - _viewBox.top * scale,
      )
      ..scale(scale);

    for (final (index, state) in days.indexed) {
      final x = _dayX(index);
      _paintLetter(canvas, _letters[index], x);
      switch (state) {
        case RecurringDayState.done:
          _paintDone(canvas, x);
        case RecurringDayState.due:
          _paintRing(canvas, x, TaskaraAccents.amber, _dueStroke);
        case RecurringDayState.none:
          _paintRing(canvas, x, TaskaraAccents.heroLine, _noneStroke);
      }
    }

    final loop = this.loop;
    if (loop != null) {
      final (earlier, later) = loop;
      _paintLoop(canvas, _dayX(earlier), _dayX(later));
      _paintArrowhead(canvas, _dayX(earlier));
    }

    canvas.restore();
  }

  void _paintLetter(Canvas canvas, String letter, double x) {
    final painter = TextPainter(
      text: TextSpan(
        text: letter,
        style: const TextStyle(
          fontFamily: TaskaraText.fontFamily,
          fontSize: _letterFontSize,
          fontWeight: FontWeight.w700,
          color: TaskaraAccents.heroTextSecondary,
          letterSpacing: 0,
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final baseline =
        painter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    painter
      ..paint(
        canvas,
        Offset(x - painter.width / 2, _letterBaseline - baseline),
      )
      ..dispose();
  }

  void _paintRing(Canvas canvas, double x, Color color, double stroke) {
    canvas.drawCircle(
      Offset(x, _markY),
      _ringRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = color,
    );
  }

  void _paintDone(Canvas canvas, double x) {
    final centre = Offset(x, _markY);
    canvas
      ..drawCircle(
        centre,
        _doneRadius,
        Paint()..color = TaskaraAccents.heroText,
      )
      ..drawPath(
        Path()
          ..addPolygon([for (final p in _tick) centre + p], false),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = _tickStroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = tickColor,
      );
  }

  /// The dashed curve from under the later day to under the earlier one.
  void _paintLoop(Canvas canvas, double earlierX, double laterX) {
    final curve = Path()
      ..moveTo(laterX, _loopStartY)
      ..cubicTo(
        laterX,
        _loopControlY,
        earlierX,
        _loopControlY,
        earlierX,
        _loopEndY,
      );
    final dashes = Path();
    for (final PathMetric metric in curve.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += _loopDash + _loopGap) {
        dashes.addPath(
          metric.extractPath(d, math.min(d + _loopDash, metric.length)),
          Offset.zero,
        );
      }
    }
    canvas.drawPath(dashes, _lineStroke());
  }

  void _paintArrowhead(Canvas canvas, double earlierX) {
    canvas.drawPath(
      Path()
        ..addPolygon(
          [for (final p in _arrowhead) Offset(earlierX + p.dx, p.dy)],
          false,
        ),
      _lineStroke()..strokeJoin = StrokeJoin.round,
    );
  }

  static Paint _lineStroke() => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = _loopStroke
    ..strokeCap = StrokeCap.round
    ..color = TaskaraAccents.heroText;

  @override
  bool shouldRepaint(_RecurringArtPainter old) {
    if (old.loop != loop || old.tickColor != tickColor) return true;
    if (old.days.length != days.length) return true;
    for (var i = 0; i < days.length; i++) {
      if (old.days[i] != days[i]) return true;
    }
    return false;
  }
}
