import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:taskara/theme/taskara_metrics.dart';
import 'package:taskara/theme/taskara_text.dart';
import 'package:taskara/theme/taskara_tokens.dart';
import 'package:taskara/widgets/taskara/motion/art_player.dart';
import 'package:taskara/widgets/taskara/motion/taskara_motion.dart';

/// The Today hero art: a half-ring gauge of today's tasks, the done/total
/// count under it and a legend on the right.
///
/// Drawn from the mockup's SVG (view box `0 -3 212 90`), scaled into its box
/// the way SVG does by default: evenly, to fit, centred. The text is part of
/// the art and ignores the system text size.
///
/// Plays when it first becomes the centre item and again when a count changes
/// while it is: the gauge segments draw along the arc, and the counts roll
/// from their old values (from zero the first time).
class TodayArt extends StatefulWidget {
  const TodayArt({
    super.key,
    required this.pending,
    required this.ongoing,
    required this.done,
  });

  final int pending;
  final int ongoing;
  final int done;

  @override
  State<TodayArt> createState() => _TodayArtState();
}

class _TodayArtState extends State<TodayArt>
    with SingleTickerProviderStateMixin {
  late final ArtPlayer _player = ArtPlayer(vsync: this, id: 'hero.today');

  List<Object?> get _values => [widget.pending, widget.ongoing, widget.done];

  /// The last gauge segment ends after the others have started; the counts
  /// start after their own delay.
  int get _totalMs {
    final segments =
        _values.where((count) => (count as int) > 0).length;
    final gauge = segments == 0
        ? 0
        : TaskaraMetrics.motionGaugeDelays[segments - 1] +
            TaskaraMetrics.motionDrawMs;
    return math.max(
      gauge,
      TaskaraMetrics.motionRollDelay + TaskaraMetrics.motionRollMs,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _player.update(context, values: _values, totalMs: _totalMs);
  }

  @override
  void didUpdateWidget(TodayArt oldWidget) {
    super.didUpdateWidget(oldWidget);
    _player.update(context, values: _values, totalMs: _totalMs);
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.pending + widget.ongoing + widget.done;
    return Semantics(
      label: 'Today: ${widget.done} of $total done, ${widget.pending} pending, '
          '${widget.ongoing} ongoing',
      child: RepaintBoundary(
        child: CustomPaint(
          size: const Size(
            TaskaraMetrics.heroArtWidth,
            TaskaraMetrics.heroArtHeight,
          ),
          painter: _TodayArtPainter(
            pending: widget.pending,
            ongoing: widget.ongoing,
            done: widget.done,
            clock: _player.clock,
            rollFrom: _player.rollFrom,
          ),
        ),
      ),
    );
  }
}

// Geometry in view box units, read from the mockup's SVG.
const Rect _viewBox = Rect.fromLTWH(0, -3, 212, 90);
const Offset _gaugeCentre = Offset(62, 72);
const double _gaugeRadius = 44;
const double _gaugeStroke = 10;

/// Each segment gives up this much at either end, so neighbours sit two
/// insets apart. 3 degrees, as in the mockup.
const double _gaugeInset = 3 * math.pi / 180;

/// A segment never shrinks below this, so a count of one stays visible
/// among many. Not a mockup value.
const double _gaugeMinSweep = 1 * math.pi / 180;

const Offset _ratioBaseline = Offset(62, 66);
const double _ratioFontSize = 22;

const double _legendIconX = 124;
const double _legendIconTop = 8;
const double _legendIconScale = 0.72;
const double _legendIconStroke = 2.4;
const double _legendCountX = 146;
const double _legendLabelX = 160;
const double _legendFirstBaseline = 21;
const double _legendRowStep = 24;
const double _legendCountFontSize = 14;
const double _legendLabelFontSize = 12;

/// The mockup rolls a column of values behind a window: one and a half
/// font sizes between values, and a window from 0.9 above the baseline,
/// 1.15 tall.
const double _rollStepEm = 1.5;
const double _rollWindowAboveEm = 0.9;
const double _rollWindowHeightEm = 1.15;

/// A rolling column is capped, so a jump of many counts stays a short roll.
const int _rollMaxValues = 10;

class _TodayArtPainter extends CustomPainter {
  _TodayArtPainter({
    required this.pending,
    required this.ongoing,
    required this.done,
    required this.clock,
    required this.rollFrom,
  }) : super(repaint: clock.progress);

  final int pending;
  final int ongoing;
  final int done;
  final ArtClock clock;

  /// The counts a roll starts from, as [pending, ongoing, done], or null to
  /// roll up from zero.
  final List<Object?>? rollFrom;

  final Map<String, TextPainter> _texts = {};

  int get _total => pending + ongoing + done;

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
    _paintGauge(canvas, ms);
    _paintRatio(canvas, ms);
    _paintLegend(canvas, ms);

    canvas.restore();
  }

  void _paintGauge(Canvas canvas, double ms) {
    final rect = Rect.fromCircle(center: _gaugeCentre, radius: _gaugeRadius);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _gaugeStroke;
    final total = _total;

    if (total == 0) {
      canvas.drawArc(
        rect,
        math.pi + _gaugeInset,
        math.pi - 2 * _gaugeInset,
        false,
        paint..color = TaskaraAccents.heroSoftFill,
      );
      return;
    }

    // Left to right over the top: done, ongoing, pending. Each segment draws
    // along its own arc, one after the other.
    var start = math.pi;
    var drawn = 0;
    for (final (count, color) in [
      (done, TaskaraAccents.mint),
      (ongoing, TaskaraAccents.heroText),
      (pending, TaskaraAccents.amber),
    ]) {
      if (count == 0) continue;
      final share = math.pi * count / total;
      final sweep = math.max(share - 2 * _gaugeInset, _gaugeMinSweep);
      final progress = TaskaraMotion.step(
        ms,
        TaskaraMetrics.motionGaugeDelays[drawn],
        TaskaraMetrics.motionDrawMs,
      );
      drawn++;
      if (progress > 0) {
        canvas.drawArc(
          rect,
          start + (share - sweep) / 2,
          sweep * progress,
          false,
          paint
            ..color = color
            // The caught-up mockup rounds the ends of the all-done arc.
            ..strokeCap = done == total ? StrokeCap.round : StrokeCap.butt,
        );
      }
      start += share;
    }
  }

  void _paintRatio(Canvas canvas, double ms) {
    final from = _from(2);
    final fromTotal =
        rollFrom == null ? _total : _from(0) + _from(1) + _from(2);
    final stack = fromTotal == _total
        ? _stack(from, done, (k) => '$k/$_total')
        : {'$from/$fromTotal', '$done/$_total'}.toList();

    _paintRoll(
      canvas,
      ms,
      stack,
      _ratioBaseline,
      fontSize: _ratioFontSize,
      weight: FontWeight.w800,
      color: TaskaraAccents.heroText,
      centred: true,
      windowWidth: 80,
    );
  }

  void _paintLegend(Canvas canvas, double ms) {
    final rows = [
      (_pendingIcon, TaskaraAccents.amber, pending, _from(0), 'Pending'),
      (_ongoingIcon, TaskaraAccents.heroText, ongoing, _from(1), 'Ongoing'),
      (_doneIcon, TaskaraAccents.mint, done, _from(2), 'Done'),
    ];
    for (final (index, (icon, color, count, from, label)) in rows.indexed) {
      final step = index * _legendRowStep;

      canvas
        ..save()
        ..translate(_legendIconX, _legendIconTop + step)
        ..scale(_legendIconScale);
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _legendIconStroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color;
      canvas
        ..drawCircle(const Offset(12, 12), 9, stroke)
        ..drawPath(icon, stroke)
        ..restore();

      final baseline = _legendFirstBaseline + step;
      final countWidth = _width(
        '$count',
        fontSize: _legendCountFontSize,
        weight: FontWeight.w800,
      );
      _paintRoll(
        canvas,
        ms,
        _stack(from, count, (k) => '$k'),
        Offset(_legendCountX, baseline),
        fontSize: _legendCountFontSize,
        weight: FontWeight.w800,
        color: TaskaraAccents.heroText,
        windowWidth: math.max(14, countWidth + 2),
      );
      // The mockup places labels for a one-digit count; a longer count pushes
      // its label right by the extra width.
      final extra =
          count >= 10 ? countWidth - _width('0', fontSize: _legendCountFontSize, weight: FontWeight.w800) : 0.0;
      _paintText(
        canvas,
        label,
        Offset(_legendLabelX + extra, baseline),
        fontSize: _legendLabelFontSize,
        weight: FontWeight.w600,
        color: TaskaraAccents.heroTextSecondary,
      );
    }
  }

  /// The count a roll starts from: the old one, or zero the first time.
  int _from(int index) => rollFrom == null ? 0 : rollFrom![index] as int;

  /// The values a count passes through on its way from [from] to [to].
  static List<String> _stack(int from, int to, String Function(int) format) {
    if (from == to) return [format(to)];
    if ((to - from).abs() >= _rollMaxValues) return [format(from), format(to)];
    final direction = to > from ? 1 : -1;
    return [for (var k = from; k != to + direction; k += direction) format(k)];
  }

  /// Draws a column of values behind a window, rolled up by the 910 ms step
  /// after the roll delay. The last value rests on [anchor].
  void _paintRoll(
    Canvas canvas,
    double ms,
    List<String> stack,
    Offset anchor, {
    required double fontSize,
    required FontWeight weight,
    required Color color,
    required double windowWidth,
    bool centred = false,
  }) {
    final window = Rect.fromLTWH(
      centred ? anchor.dx - windowWidth / 2 : anchor.dx - 2,
      anchor.dy - _rollWindowAboveEm * fontSize,
      windowWidth,
      _rollWindowHeightEm * fontSize,
    );
    final rowHeight = _rollStepEm * fontSize;
    final progress = TaskaraMotion.step(
      ms,
      TaskaraMetrics.motionRollDelay,
      TaskaraMetrics.motionRollMs,
    );
    final shift = -progress * (stack.length - 1) * rowHeight;

    canvas
      ..save()
      ..clipRect(window);
    for (final (index, text) in stack.indexed) {
      _paintText(
        canvas,
        text,
        Offset(anchor.dx, anchor.dy + shift + index * rowHeight),
        fontSize: fontSize,
        weight: weight,
        color: color,
        centred: centred,
      );
    }
    canvas.restore();
  }

  TextPainter _layout(
    String text, {
    required double fontSize,
    required FontWeight weight,
    required Color color,
  }) {
    return _texts.putIfAbsent(
      '$text|$fontSize|${weight.value}|${color.toARGB32()}',
      () => TextPainter(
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
      )..layout(),
    );
  }

  double _width(
    String text, {
    required double fontSize,
    required FontWeight weight,
  }) {
    return _layout(
      text,
      fontSize: fontSize,
      weight: weight,
      color: TaskaraAccents.heroText,
    ).width;
  }

  /// Draws [text] with its baseline at [anchor.dy], starting at [anchor.dx] or
  /// centred on it, like SVG `text-anchor`.
  void _paintText(
    Canvas canvas,
    String text,
    Offset anchor, {
    required double fontSize,
    required FontWeight weight,
    required Color color,
    bool centred = false,
  }) {
    final painter = _layout(
      text,
      fontSize: fontSize,
      weight: weight,
      color: color,
    );
    final baseline =
        painter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    painter.paint(
      canvas,
      Offset(
        centred ? anchor.dx - painter.width / 2 : anchor.dx,
        anchor.dy - baseline,
      ),
    );
  }

  @override
  bool shouldRepaint(_TodayArtPainter old) =>
      old.pending != pending ||
      old.ongoing != ongoing ||
      old.done != done ||
      old.clock.totalMs != clock.totalMs ||
      old.rollFrom != rollFrom;
}

// Legend icon marks in a 24 x 24 box; each also has a circle of radius 9.
final Path _pendingIcon = Path()
  ..moveTo(12, 7)
  ..lineTo(12, 12)
  ..lineTo(15, 14);

final Path _ongoingIcon = Path()
  ..moveTo(10.5, 8.5)
  ..lineTo(15.5, 12)
  ..lineTo(10.5, 15.5)
  ..close();

final Path _doneIcon = Path()
  ..moveTo(8, 12.5)
  ..lineTo(11, 15.5)
  ..lineTo(16, 9.5);

/// Today's mark once nothing is left and something was done: a mint disc with
/// a tick, in the ring's place. It pops in the first time it shows.
class TodayDoneMark extends StatefulWidget {
  const TodayDoneMark({super.key});

  @override
  State<TodayDoneMark> createState() => _TodayDoneMarkState();
}

class _TodayDoneMarkState extends State<TodayDoneMark>
    with SingleTickerProviderStateMixin {
  late final ArtPlayer _player = ArtPlayer(vsync: this, id: 'hero.todayMark');

  static const int _totalMs =
      TaskaraMetrics.motionMintTickDelay + TaskaraMetrics.motionPopMs;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _player.update(context, values: const [true], totalMs: _totalMs);
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: const Size.square(TaskaraMetrics.heroRingSize),
        painter: _TodayDoneMarkPainter(_player.clock),
      ),
    );
  }
}

/// The mockup's mark, in a 30 x 30 box.
class _TodayDoneMarkPainter extends CustomPainter {
  _TodayDoneMarkPainter(this.clock) : super(repaint: clock.progress);

  final ArtClock clock;

  static const double _discRadius = 13;
  static const double _tickStroke = 2.6;

  @override
  void paint(Canvas canvas, Size size) {
    final pop = TaskaraMotion.pop(
      clock.ms,
      TaskaraMetrics.motionMintTickDelay,
      TaskaraMetrics.motionPopMs,
      TaskaraMetrics.motionPopOvershoot,
    );
    if (pop.opacity <= 0) return;

    final centre = size.center(Offset.zero);
    canvas
      ..saveLayer(
        Offset.zero & size,
        Paint()..color = Color.fromRGBO(0, 0, 0, pop.opacity),
      )
      ..translate(centre.dx, centre.dy)
      ..scale(pop.scale)
      ..translate(-centre.dx, -centre.dy)
      ..drawCircle(centre, _discRadius, Paint()..color = TaskaraAccents.mint)
      // `M9.5 15.5l3.8 3.8 7-8`
      ..drawPath(
        Path()
          ..moveTo(9.5, 15.5)
          ..relativeLineTo(3.8, 3.8)
          ..relativeLineTo(7, -8),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = _tickStroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = TaskaraAccents.mintTick,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_TodayDoneMarkPainter old) => false;
}

/// Today's small progress ring: done out of total, from 12 o'clock. It fills
/// from empty the first time it shows and again when the counts change.
class TodayRing extends StatefulWidget {
  const TodayRing({super.key, required this.done, required this.total});

  final int done;
  final int total;

  @override
  State<TodayRing> createState() => _TodayRingState();
}

class _TodayRingState extends State<TodayRing>
    with SingleTickerProviderStateMixin {
  late final ArtPlayer _player = ArtPlayer(vsync: this, id: 'hero.todayRing');

  static const int _totalMs =
      TaskaraMetrics.motionRingDelay + TaskaraMetrics.motionSweepMs;

  List<Object?> get _values => [widget.done, widget.total];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _player.update(context, values: _values, totalMs: _totalMs);
  }

  @override
  void didUpdateWidget(TodayRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    _player.update(context, values: _values, totalMs: _totalMs);
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: const Size.square(TaskaraMetrics.heroRingSize),
        painter: _TodayRingPainter(
          widget.total == 0 ? 0 : widget.done / widget.total,
          _player.clock,
        ),
      ),
    );
  }
}

class _TodayRingPainter extends CustomPainter {
  _TodayRingPainter(this.progress, this.clock) : super(repaint: clock.progress);

  final double progress;
  final ArtClock clock;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: TaskaraMetrics.heroRingRadius,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = TaskaraMetrics.heroRingStroke
      ..color = TaskaraAccents.heroText
          .withValues(alpha: TaskaraMetrics.heroRingTrackOpacity);
    canvas.drawOval(rect, paint);

    final fill = progress.clamp(0.0, 1.0) *
        TaskaraMotion.step(
          clock.ms,
          TaskaraMetrics.motionRingDelay,
          TaskaraMetrics.motionSweepMs,
        );
    if (fill <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * fill,
      false,
      paint
        ..color = TaskaraAccents.tileAmber
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_TodayRingPainter old) =>
      old.progress != progress || old.clock.totalMs != clock.totalMs;
}
