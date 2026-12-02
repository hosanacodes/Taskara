import 'dart:math' as math;

import 'package:flutter/material.dart' show Theme;
import 'package:flutter/widgets.dart';

import 'package:taskara/theme/taskara_metrics.dart';
import 'package:taskara/theme/taskara_tokens.dart';

/// The caught-up art: a task card with three ticked tasks fanned over two
/// tinted cards, with a few small dots.
///
/// Drawn from the mockup's SVG (view box `40 0 220 150`, shown 104 x 84),
/// scaled into its box the way SVG does by default: evenly, to fit, centred.
/// The parts are painted by separate steps (dots, back cards, front card,
/// ticks, rows), so each can be animated later. Decoration only: screen
/// readers skip it.
class CaughtUpArt extends StatelessWidget {
  const CaughtUpArt({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return ExcludeSemantics(
      child: CustomPaint(
        size: const Size(
          TaskaraMetrics.caughtUpArtWidth,
          TaskaraMetrics.caughtUpArtHeight,
        ),
        painter: _CaughtUpArtPainter(tint: tokens.indt),
      ),
    );
  }
}

// Geometry in view box units, read from the mockup's SVG.
const Rect _viewBox = Rect.fromLTWH(40, 0, 220, 150);

/// Both back cards turn about this point.
const Offset _fanPivot = Offset(150, 150);
const double _fanAngle = 16 * math.pi / 180;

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
  _CaughtUpArtPainter({required this.tint});

  /// Back cards and one dot take the theme's indigo.
  final Color tint;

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

    _paintDots(canvas);
    _paintBackCards(canvas);
    _paintFrontCard(canvas);
    _paintTicks(canvas);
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

  void _paintBackCards(Canvas canvas) {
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

    card(_leftCard, -_fanAngle, _leftCardOpacity);
    card(_rightCard, _fanAngle, _rightCardOpacity);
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

  /// A green disc with a white tick for each task.
  void _paintTicks(Canvas canvas) {
    final disc = Paint()..color = TaskaraAccents.green;
    final tick = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _tickStroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = TaskaraAccents.heroText;

    for (final y in _taskYs) {
      final centre = Offset(_discX, y);
      canvas
        ..drawCircle(centre, _discRadius, disc)
        ..drawPath(
          Path()..addPolygon([for (final p in _tick) centre + p], false),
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

  @override
  bool shouldRepaint(_CaughtUpArtPainter old) => old.tint != tint;
}
