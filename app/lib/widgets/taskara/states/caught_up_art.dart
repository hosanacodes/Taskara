import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart' show Theme;
import 'package:flutter/widgets.dart';

import 'package:taskara/theme/taskara_metrics.dart';
import 'package:taskara/theme/taskara_tokens.dart';
import 'package:taskara/widgets/taskara/motion/art_player.dart';
import 'package:taskara/widgets/taskara/motion/taskara_motion.dart';

/// The caught-up art: a task card with three ticked tasks fanned over two
/// tinted cards, with a few small dots.
///
/// Drawn from the mockup's SVG (view box `40 0 220 150`, shown 104 x 84),
/// scaled into its box the way SVG does by default: evenly, to fit, centred.
/// The parts are painted by separate steps (dots, back cards, front card,
/// ticks, rows). Decoration only: screen readers skip it.
///
/// Plays once when the card first shows: the back cards fan out, then the
/// green circles pop one after another and each tick draws.
class CaughtUpArt extends StatefulWidget {
  const CaughtUpArt({super.key});

  @override
  State<CaughtUpArt> createState() => _CaughtUpArtState();
}

class _CaughtUpArtState extends State<CaughtUpArt>
    with SingleTickerProviderStateMixin {
  late final ArtPlayer _player =
      ArtPlayer(vsync: this, id: 'scene.caughtUp.art');

  static const int _totalMs = _tickDelay + 2 * TaskaraMetrics.motionCheckStep +
      TaskaraMetrics.motionDrawMs;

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
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          size: const Size(
            TaskaraMetrics.caughtUpArtWidth,
            TaskaraMetrics.caughtUpArtHeight,
          ),
          painter: _CaughtUpArtPainter(tint: tokens.indt, clock: _player.clock),
        ),
      ),
    );
  }
}

/// A tick starts a little after its circle does.
const int _tickDelay =
    TaskaraMetrics.motionCheckDelay + TaskaraMetrics.motionCheckTickLag;

// Geometry in view box units, read from the mockup's SVG.
const Rect _viewBox = Rect.fromLTWH(40, 0, 220, 150);

/// Both back cards turn about this point.
const Offset _fanPivot = Offset(150, 150);

const Rect _leftCard = Rect.fromLTWH(80, 26, 84, 108);
const Rect _rightCard = Rect.fromLTWH(136, 26, 84, 108);
const double _backCardRadius = 16;
const double _leftCardOpacity = 0.22;
const double _rightCardOpacity = 0.40;

const Rect _frontCard = Rect.fromLTWH(105, 16, 90, 118);
const double _frontCardRadius = 17;

/// `feDropShadow dy=8 stdDeviation=8 flood-opacity=0.28`.
const double _frontShadowDy = 8;
const double _frontShadowSigma = 8;
const double _frontShadowOpacity = 0.28;

const List<double> _taskYs = [44, 75, 106];
const double _discX = 124;
const double _discRadius = 8.5;

/// `M120 44.5l3 3 5-6`, relative to the disc centre.
const List<Offset> _tick = [Offset(-4, 0.5), Offset(-1, 3.5), Offset(4, -2.5)];
const double _tickStroke = 2.6;

const double _lineLeft = 140;
const double _lineHeight = 8;
const List<double> _lineWidths = [40, 30, 36];

class _CaughtUpArtPainter extends CustomPainter {
  _CaughtUpArtPainter({required this.tint, required this.clock})
      : super(repaint: clock.progress);

  /// Back cards and one dot take the theme's indigo.
  final Color tint;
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
    _paintDots(canvas);
    _paintBackCards(canvas, ms);
    _paintFrontCard(canvas);
    _paintTicks(canvas, ms);
    _paintRows(canvas);

    canvas.restore();
  }

  void _paintDots(Canvas canvas) {
    void dot(double x, double y, double radius, Color color) {
      canvas.drawCircle(Offset(x, y), radius, Paint()..color = color);
    }

    dot(56, 34, 4, TaskaraAccents.amber);
    dot(248, 92, 5, tint.withValues(alpha: 0.35));
    dot(236, 22, 3.5, TaskaraAccents.green);
  }

  /// The back cards fan out from behind the front card to plus and minus 16
  /// degrees.
  void _paintBackCards(Canvas canvas, double ms) {
    final fan = TaskaraMotion.step(
          ms,
          TaskaraMetrics.motionFanDelay,
          TaskaraMetrics.motionUpMs,
        ) *
        TaskaraMetrics.motionFanDegrees *
        math.pi /
        180;

    void card(Rect rect, double angle, double opacity) {
      canvas
        ..save()
        ..translate(_fanPivot.dx, _fanPivot.dy)
        ..rotate(angle)
        ..translate(-_fanPivot.dx, -_fanPivot.dy)
        ..drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(_backCardRadius)),
          Paint()..color = tint.withValues(alpha: opacity),
        )
        ..restore();
    }

    card(_leftCard, -fan, _leftCardOpacity);
    card(_rightCard, fan, _rightCardOpacity);
  }

  void _paintFrontCard(Canvas canvas) {
    final shape = RRect.fromRectAndRadius(
      _frontCard,
      const Radius.circular(_frontCardRadius),
    );
    canvas
      ..drawRRect(
        shape.shift(const Offset(0, _frontShadowDy)),
        Paint()
          ..color = TaskaraAccents.caughtUpShadow
              .withValues(alpha: _frontShadowOpacity)
          ..maskFilter = const MaskFilter.blur(
            BlurStyle.normal,
            _frontShadowSigma,
          ),
      )
      ..drawRRect(shape, Paint()..color = TaskaraAccents.heroText);
  }

  /// A green disc with a white tick for each task: the disc pops, then the
  /// tick draws, 180 ms after the task before it.
  void _paintTicks(Canvas canvas, double ms) {
    final tick = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _tickStroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = TaskaraAccents.heroText;

    for (final (index, y) in _taskYs.indexed) {
      final centre = Offset(_discX, y);
      final stagger = TaskaraMetrics.motionCheckStep * index;

      final pop = TaskaraMotion.pop(
        ms,
        TaskaraMetrics.motionCheckDelay + stagger,
        TaskaraMetrics.motionPopMs,
        TaskaraMetrics.motionPopOvershoot,
      );
      if (pop.opacity > 0) {
        canvas
          ..save()
          ..translate(centre.dx, centre.dy)
          ..scale(pop.scale)
          ..translate(-centre.dx, -centre.dy)
          ..drawCircle(
            centre,
            _discRadius,
            Paint()
              ..color = TaskaraAccents.green.withValues(alpha: pop.opacity),
          )
          ..restore();
      }

      final draw = TaskaraMotion.step(
        ms,
        _tickDelay + stagger,
        TaskaraMetrics.motionDrawMs,
      );
      if (draw <= 0) continue;
      canvas.drawPath(
        _trimmed(
          Path()..addPolygon([for (final p in _tick) centre + p], false),
          draw,
        ),
        tick,
      );
    }
  }

  void _paintRows(Canvas canvas) {
    final line = Paint()..color = TaskaraAccents.caughtUpLine;
    for (final (index, y) in _taskYs.indexed) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(_lineLeft, y - _lineHeight / 2, _lineWidths[index],
              _lineHeight),
          const Radius.circular(_lineHeight / 2),
        ),
        line,
      );
    }
  }

  /// The first [fraction] of [path]'s length.
  static Path _trimmed(Path path, double fraction) {
    if (fraction >= 1) return path;
    final out = Path();
    for (final PathMetric metric in path.computeMetrics()) {
      out.addPath(metric.extractPath(0, metric.length * fraction), Offset.zero);
    }
    return out;
  }

  @override
  bool shouldRepaint(_CaughtUpArtPainter old) =>
      old.tint != tint || old.clock.totalMs != clock.totalMs;
}
