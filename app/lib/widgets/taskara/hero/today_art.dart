import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:taskara/theme/taskara_metrics.dart';
import 'package:taskara/theme/taskara_text.dart';
import 'package:taskara/theme/taskara_tokens.dart';

/// The Today hero art: a half-ring gauge of today's tasks, the done/total
/// count under it and a legend on the right.
///
/// Drawn from the mockup's SVG (view box `0 -3 212 90`), scaled into its box
/// the way SVG does by default: evenly, to fit, centred. The text is part of
/// the art and ignores the system text size.
class TodayArt extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final total = pending + ongoing + done;
    return Semantics(
      label: 'Today: $done of $total done, $pending pending, $ongoing ongoing',
      child: CustomPaint(
        size: const Size(
          TaskaraMetrics.heroArtWidth,
          TaskaraMetrics.heroArtHeight,
        ),
        painter: _TodayArtPainter(
          pending: pending,
          ongoing: ongoing,
          done: done,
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

class _TodayArtPainter extends CustomPainter {
  _TodayArtPainter({
    required this.pending,
    required this.ongoing,
    required this.done,
  });

  final int pending;
  final int ongoing;
  final int done;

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

    _paintGauge(canvas);
    _paintText(
      canvas,
      '$done/${pending + ongoing + done}',
      _ratioBaseline,
      fontSize: _ratioFontSize,
      weight: FontWeight.w800,
      color: TaskaraAccents.heroText,
      centred: true,
    );
    _paintLegend(canvas);

    canvas.restore();
  }

  void _paintGauge(Canvas canvas) {
    final rect = Rect.fromCircle(center: _gaugeCentre, radius: _gaugeRadius);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _gaugeStroke;
    final total = pending + ongoing + done;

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

    // Left to right over the top: done, ongoing, pending.
    var start = math.pi;
    for (final (count, color) in [
      (done, TaskaraAccents.mint),
      (ongoing, TaskaraAccents.heroText),
      (pending, TaskaraAccents.amber),
    ]) {
      if (count == 0) continue;
      final share = math.pi * count / total;
      final sweep = math.max(share - 2 * _gaugeInset, _gaugeMinSweep);
      canvas.drawArc(
        rect,
        start + (share - sweep) / 2,
        sweep,
        false,
        paint
          ..color = color
          // The caught-up mockup rounds the ends of the all-done arc.
          ..strokeCap = done == total ? StrokeCap.round : StrokeCap.butt,
      );
      start += share;
    }
  }

  void _paintLegend(Canvas canvas) {
    final rows = [
      (_pendingIcon, TaskaraAccents.amber, pending, 'Pending'),
      (_ongoingIcon, TaskaraAccents.heroText, ongoing, 'Ongoing'),
      (_doneIcon, TaskaraAccents.mint, done, 'Done'),
    ];
    for (final (index, (icon, color, count, label)) in rows.indexed) {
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
      final countWidth = _paintText(
        canvas,
        '$count',
        Offset(_legendCountX, baseline),
        fontSize: _legendCountFontSize,
        weight: FontWeight.w800,
        color: TaskaraAccents.heroText,
      );
      // The mockup places labels for a one-digit count; a longer count pushes
      // its label right by the extra width.
      final extra = count >= 10 ? countWidth - _oneDigitWidth() : 0.0;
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

  /// Width of one legend count digit. Figures are tabular, so all match.
  static double _oneDigitWidth() {
    final painter = TextPainter(
      text: const TextSpan(text: '0', style: _legendCountStyle),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  static const TextStyle _legendCountStyle = TextStyle(
    fontFamily: TaskaraText.fontFamily,
    fontSize: _legendCountFontSize,
    fontWeight: FontWeight.w800,
    letterSpacing: 0,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// Draws [text] with its baseline at [anchor.dy], starting at [anchor.dx] or
  /// centred on it, like SVG `text-anchor`. Returns the text's width.
  static double _paintText(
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
    final width = painter.width;
    painter
      ..paint(
        canvas,
        Offset(
          centred ? anchor.dx - width / 2 : anchor.dx,
          anchor.dy - baseline,
        ),
      )
      ..dispose();
    return width;
  }

  @override
  bool shouldRepaint(_TodayArtPainter old) =>
      old.pending != pending || old.ongoing != ongoing || old.done != done;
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
/// a tick, in the ring's place.
class TodayDoneMark extends StatelessWidget {
  const TodayDoneMark({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size.square(TaskaraMetrics.heroRingSize),
      painter: _TodayDoneMarkPainter(),
    );
  }
}

/// The mockup's mark, in a 30 x 30 box.
class _TodayDoneMarkPainter extends CustomPainter {
  static const double _discRadius = 13;
  static const double _tickStroke = 2.6;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawCircle(
        size.center(Offset.zero),
        _discRadius,
        Paint()..color = TaskaraAccents.mint,
      )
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
      );
  }

  @override
  bool shouldRepaint(_TodayDoneMarkPainter old) => false;
}

/// Today's small progress ring: done out of total, from 12 o'clock.
class TodayRing extends StatelessWidget {
  const TodayRing({super.key, required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size.square(TaskaraMetrics.heroRingSize),
      painter: _TodayRingPainter(total == 0 ? 0 : done / total),
    );
  }
}

class _TodayRingPainter extends CustomPainter {
  _TodayRingPainter(this.progress);

  final double progress;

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

    if (progress <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * progress.clamp(0, 1),
      false,
      paint
        ..color = TaskaraAccents.tileAmber
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_TodayRingPainter old) => old.progress != progress;
}
