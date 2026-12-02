import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:taskara/theme/taskara_metrics.dart';
import 'package:taskara/theme/taskara_text.dart';
import 'package:taskara/theme/taskara_tokens.dart';
import 'package:taskara/widgets/taskara/motion/art_player.dart';
import 'package:taskara/widgets/taskara/motion/taskara_motion.dart';

/// The Overdue hero art: a clock on the left and, on the right, a short
/// timeline of the last days ending at a dashed Today line, with a coral bar
/// for each of the two most overdue tasks.
///
/// Drawn from the mockup's SVG (view box `0 -3 212 90`), scaled into its box
/// the way SVG does by default: evenly, to fit, centred. The text is part of
/// the art and ignores the system text size.
///
/// The most overdue task gets the full bar, from the first day line to the
/// Today line; the other bar is as long in proportion to its days late. Labels
/// always give the real days.
///
/// Plays when it first becomes the centre item and again when the bars change
/// while it is: the wedge sweeps open as the hands turn into place, the bars
/// grow to the Today line and their labels fade in.
class OverdueArt extends StatefulWidget {
  const OverdueArt({super.key, required this.daysLate});

  /// Whole days late of the most overdue tasks, most overdue first. Only the
  /// first two are drawn. 0 means due earlier today.
  final List<int> daysLate;

  @override
  State<OverdueArt> createState() => _OverdueArtState();
}

class _OverdueArtState extends State<OverdueArt>
    with SingleTickerProviderStateMixin {
  late final ArtPlayer _player = ArtPlayer(vsync: this, id: 'hero.overdue');

  List<int> get _shown => widget.daysLate.take(_maxBars).toList();

  int get _totalMs {
    var end = TaskaraMetrics.motionSweepMs;
    for (var bar = 0; bar < _shown.length; bar++) {
      end = math.max(
        end,
        math.max(
          TaskaraMetrics.motionBarDelays[bar] + TaskaraMetrics.motionDrawMs,
          TaskaraMetrics.motionBarLabelDelays[bar] +
              TaskaraMetrics.motionFadeMs,
        ),
      );
    }
    return end;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _player.update(context, values: _shown, totalMs: _totalMs);
  }

  @override
  void didUpdateWidget(OverdueArt oldWidget) {
    super.didUpdateWidget(oldWidget);
    _player.update(context, values: _shown, totalMs: _totalMs);
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.daysLate.isEmpty
          ? 'Nothing overdue'
          : 'Most overdue: '
              '${widget.daysLate.take(_maxBars).map(_label).join(', ')}',
      child: RepaintBoundary(
        child: CustomPaint(
          size: const Size(
            TaskaraMetrics.heroArtWidth,
            TaskaraMetrics.heroArtHeight,
          ),
          painter: _OverdueArtPainter(_shown, _player.clock),
        ),
      ),
    );
  }
}

const int _maxBars = 2;

String _label(int days) => days <= 0 ? '<1d' : '${days}d';

// Geometry in view box units, read from the mockup's SVG.
const Rect _viewBox = Rect.fromLTWH(0, -3, 212, 90);

// Clock.
const Offset _clockCentre = Offset(34, 42);
const double _clockRadius = 26;
const double _clockRimStroke = 2;
const double _wedgeStart = -math.pi / 2; // 12 o'clock
const double _wedgeSweep = 2 * math.pi / 3; // to 4 o'clock
const double _wedgeOpacity = 0.8;
const double _tickStroke = 2;
const double _tickOuter = 23; // from the centre
const double _tickInner = 19;
const double _handStroke = 2.4;
const Offset _minuteHandEnd = Offset(34, 25);
const Offset _hourHandEnd = Offset(47, 50);

// Timeline.
const double _firstDayLineX = 84;
const List<double> _dayLineXs = [_firstDayLineX, 108, 132, 156];
const double _dayLineTop = 24;
const double _dayLineBottom = 72;
const double _dayLineStroke = 1;
const double _todayX = 180;
const double _todayLineTop = 22;
const double _todayLineBottom = 74;
const double _todayLineStroke = 2;
const double _todayDash = 3;
const double _todayLabelBaseline = 14;
const double _todayLabelFontSize = 12;

// Bars: the most overdue one runs from the first day line to the Today line.
// The other is as long as its days late are of the first's, but never shorter
// than the mockup's one-day bar. With 2 days and 1 day that is the mockup.
const double _fullBarLength = _todayX - _firstDayLineX;
const double _minBarLength = 48; // the mockup's one-day bar
const List<double> _barTops = [28, 52];
const double _barHeight = 16;
const double _barRadius = 8;
const double _barDotInset = 8;
const double _barDotRadius = 4;
const double _barLabelInset = 22;
const double _barLabelBaseline = 12; // below the bar top
const double _barLabelFontSize = 12;

/// How long a bar is, in view box units, from its days late and those of the
/// most overdue task shown. Two tasks due earlier today are equally late, so
/// both are full.
double _barLength(int daysLate, int mostLate) {
  if (mostLate <= 0) return _fullBarLength;
  final share = (daysLate / mostLate).clamp(0.0, 1.0);
  return math.max(_minBarLength, _fullBarLength * share);
}

/// Where one bar sits. Kept apart from painting so a later batch can grow or
/// slide the bars in.
class _OverdueBar {
  _OverdueBar(int daysLate, this.top, int mostLate)
      : left = _todayX - _barLength(daysLate, mostLate),
        label = _label(daysLate);

  final double left;
  final double top;
  final String label;

  Rect get rect => Rect.fromLTRB(left, top, _todayX, top + _barHeight);
}

class _OverdueArtPainter extends CustomPainter {
  _OverdueArtPainter(this.daysLate, this.clock)
      : bars = _barsFor(daysLate),
        super(repaint: clock.progress);

  static List<_OverdueBar> _barsFor(List<int> daysLate) {
    if (daysLate.isEmpty) return const [];
    final mostLate = daysLate.reduce(math.max);
    return [
      for (final (row, days) in daysLate.indexed)
        _OverdueBar(days, _barTops[row], mostLate),
    ];
  }

  final List<int> daysLate;
  final List<_OverdueBar> bars;
  final ArtClock clock;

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

    final ms = clock.ms;
    final sweep = TaskaraMotion.step(ms, 0, TaskaraMetrics.motionSweepMs);

    _paintClockFace(canvas);
    if (bars.isNotEmpty) _paintWedge(canvas, sweep);
    _paintClockHands(canvas, sweep);
    _paintDayLines(canvas);
    _paintTodayLine(canvas);
    for (final (row, bar) in bars.indexed) {
      _paintBar(canvas, bar, row, ms);
    }

    canvas.restore();
  }

  void _paintClockFace(Canvas canvas) {
    canvas
      ..drawCircle(
        _clockCentre,
        _clockRadius,
        Paint()..color = TaskaraAccents.heroSoftFill,
      )
      ..drawCircle(
        _clockCentre,
        _clockRadius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = _clockRimStroke
          ..color = TaskaraAccents.heroLine,
      );
  }

  /// Opens from 12 o'clock to its full angle.
  void _paintWedge(Canvas canvas, double progress) {
    if (progress <= 0) return;
    canvas.drawPath(
      Path()
        ..moveTo(_clockCentre.dx, _clockCentre.dy)
        ..arcTo(
          Rect.fromCircle(center: _clockCentre, radius: _clockRadius),
          _wedgeStart,
          _wedgeSweep * progress,
          false,
        )
        ..close(),
      Paint()
        ..color = TaskaraAccents.coralHero.withValues(alpha: _wedgeOpacity),
    );
  }

  /// The four ticks, then the two hands, which turn into place from 150
  /// degrees back.
  void _paintClockHands(Canvas canvas, double progress) {
    final tick = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _tickStroke
      ..strokeCap = StrokeCap.round
      ..color = TaskaraAccents.heroText;
    for (var quarter = 0; quarter < 4; quarter++) {
      final angle = quarter * math.pi / 2;
      final direction = Offset(math.sin(angle), -math.cos(angle));
      canvas.drawLine(
        _clockCentre + direction * _tickOuter,
        _clockCentre + direction * _tickInner,
        tick,
      );
    }

    final hand = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _handStroke
      ..strokeCap = StrokeCap.round
      ..color = TaskaraAccents.heroText;
    final turn = TaskaraMetrics.motionHandsStartDegrees *
        (1 - progress) *
        math.pi /
        180;
    canvas
      ..save()
      ..translate(_clockCentre.dx, _clockCentre.dy)
      ..rotate(turn)
      ..translate(-_clockCentre.dx, -_clockCentre.dy)
      ..drawLine(_clockCentre, _minuteHandEnd, hand)
      ..drawLine(_clockCentre, _hourHandEnd, hand)
      ..restore();
  }

  void _paintDayLines(Canvas canvas) {
    final line = Paint()
      ..strokeWidth = _dayLineStroke
      ..color = TaskaraAccents.heroLine;
    for (final x in _dayLineXs) {
      canvas.drawLine(Offset(x, _dayLineTop), Offset(x, _dayLineBottom), line);
    }
  }

  void _paintTodayLine(Canvas canvas) {
    final dash = Paint()
      ..strokeWidth = _todayLineStroke
      ..color = TaskaraAccents.heroText;
    for (var y = _todayLineTop; y < _todayLineBottom; y += 2 * _todayDash) {
      canvas.drawLine(
        Offset(_todayX, y),
        Offset(_todayX, math.min(y + _todayDash, _todayLineBottom)),
        dash,
      );
    }
    _paintText(
      canvas,
      'Today',
      const Offset(_todayX, _todayLabelBaseline),
      fontSize: _todayLabelFontSize,
      weight: FontWeight.w700,
      color: TaskaraAccents.heroText,
      centred: true,
    );
  }

  /// The bar grows from its left end to the Today line; its dot and label
  /// fade in afterwards.
  void _paintBar(Canvas canvas, _OverdueBar bar, int row, double ms) {
    final rect = bar.rect;
    final grow = TaskaraMotion.step(
      ms,
      TaskaraMetrics.motionBarDelays[row],
      TaskaraMetrics.motionDrawMs,
    );
    if (grow > 0) {
      canvas
        ..save()
        ..translate(rect.left, 0)
        ..scale(grow, 1)
        ..translate(-rect.left, 0)
        ..drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(_barRadius)),
          Paint()..color = TaskaraAccents.coralHero,
        )
        ..restore();
    }

    final fade = TaskaraMotion.step(
      ms,
      TaskaraMetrics.motionBarLabelDelays[row],
      TaskaraMetrics.motionFadeMs,
    );
    if (fade <= 0) return;
    canvas.drawCircle(
      Offset(rect.left + _barDotInset, rect.center.dy),
      _barDotRadius,
      Paint()..color = _faded(TaskaraAccents.heroSoftFill, fade),
    );
    _paintText(
      canvas,
      bar.label,
      Offset(rect.left + _barLabelInset, rect.top + _barLabelBaseline),
      fontSize: _barLabelFontSize,
      weight: FontWeight.w800,
      color: _faded(TaskaraAccents.coralLabel, fade),
    );
  }

  static Color _faded(Color color, double opacity) =>
      color.withValues(alpha: color.a * opacity);

  /// Draws [text] with its baseline at [anchor.dy], starting at [anchor.dx] or
  /// centred on it, like SVG `text-anchor`.
  static void _paintText(
    Canvas canvas,
    String text,
    Offset anchor, {
    required double fontSize,
    required FontWeight weight,
    required Color color,
    bool centred = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: TaskaraText.fontFamily,
          fontSize: fontSize,
          fontWeight: weight,
          color: color,
          letterSpacing: 0,
          fontFeatures: const [FontFeature.tabularFigures()],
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
        Offset(
          centred ? anchor.dx - painter.width / 2 : anchor.dx,
          anchor.dy - baseline,
        ),
      )
      ..dispose();
  }

  @override
  bool shouldRepaint(_OverdueArtPainter old) =>
      !_sameList(old.daysLate, daysLate) || old.clock.totalMs != clock.totalMs;
}

bool _sameList(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
