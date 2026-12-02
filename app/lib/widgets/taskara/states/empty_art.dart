import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart' show Theme;
import 'package:flutter/widgets.dart';

import 'package:taskara/theme/taskara_metrics.dart';
import 'package:taskara/theme/taskara_tokens.dart';

/// The empty-state art: a blank task card fanned over two others, an amber
/// plus badge and a few small dots.
///
/// Drawn from the mockup's SVG (view box `0 0 300 150`, shown 260 x 130), so
/// every unit is scaled by 260 / 300. The parts are painted by separate
/// steps (ground, dots, back cards, front card, tasks, badge), so each can be
/// animated later. Decoration only: screen readers skip it.
class EmptyArt extends StatelessWidget {
  const EmptyArt({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return ExcludeSemantics(
      child: CustomPaint(
        size: const Size(
          TaskaraMetrics.emptyArtWidth,
          TaskaraMetrics.emptyArtHeight,
        ),
        painter: _EmptyArtPainter(badgeRing: tokens.emptyBadgeRing),
      ),
    );
  }
}

// Geometry in view box units, read from the mockup's SVG.
const Size _viewBox = Size(300, 150);

/// Both back cards turn about this point.
const Offset _fanPivot = Offset(150, 150);
const double _fanAngle = 16 * math.pi / 180;

const Rect _groundShadow = Rect.fromLTWH(150 - 92, 142 - 7, 184, 14);
const double _groundOpacity = 0.22;

const Rect _leftCard = Rect.fromLTWH(80, 26, 84, 108);
const Rect _rightCard = Rect.fromLTWH(136, 26, 84, 108);
const double _backCardRadius = 16;
const double _leftCardOpacity = 0.20;
const double _rightCardOpacity = 0.34;

const Rect _frontCard = Rect.fromLTWH(105, 16, 90, 118);
const double _frontCardRadius = 17;

/// `feDropShadow dy=10 stdDeviation=9 flood-opacity=0.35`.
const double _frontShadowDy = 10;
const double _frontShadowSigma = 9;
const double _frontShadowOpacity = 0.35;

const List<double> _taskYs = [44, 75, 106];
const double _ringX = 124;
const double _ringRadius = 7.5;
const double _ringStroke = 2.4;
const double _ringDash = 3.2;

const double _lineLeft = 140;
const double _lineHeight = 8;
const List<double> _lineWidths = [40, 30, 36];

const Offset _badgeCentre = Offset(194, 22);
const double _badgeRingRadius = 21;
const double _badgeRadius = 17;
const double _plusHalf = 8;
const double _plusStroke = 3;

class _EmptyArtPainter extends CustomPainter {
  _EmptyArtPainter({required this.badgeRing});

  final Color badgeRing;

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
        (size.width - _viewBox.width * scale) / 2,
        (size.height - _viewBox.height * scale) / 2,
      )
      ..scale(scale);

    _paintGround(canvas);
    _paintDots(canvas);
    _paintBackCards(canvas);
    _paintFrontCard(canvas);
    _paintTasks(canvas);
    _paintBadge(canvas);

    canvas.restore();
  }

  void _paintGround(Canvas canvas) {
    canvas.drawOval(
      _groundShadow,
      Paint()
        ..color = TaskaraAccents.emptyShadow.withValues(alpha: _groundOpacity),
    );
  }

  void _paintDots(Canvas canvas) {
    void dot(double x, double y, double radius, Color color) {
      canvas.drawCircle(Offset(x, y), radius, Paint()..color = color);
    }

    dot(52, 40, 3, TaskaraAccents.heroText.withValues(alpha: 0.5));
    dot(252, 96, 4, TaskaraAccents.heroText.withValues(alpha: 0.35));
    dot(238, 26, 2.5, TaskaraAccents.amber);
    dot(64, 106, 2.5, TaskaraAccents.mint);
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
          Paint()..color = TaskaraAccents.heroText.withValues(alpha: opacity),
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
          ..color =
              TaskaraAccents.emptyShadow.withValues(alpha: _frontShadowOpacity)
          ..maskFilter = const MaskFilter.blur(
            BlurStyle.normal,
            _frontShadowSigma,
          ),
      )
      ..drawRRect(shape, Paint()..color = TaskaraAccents.heroText);
  }

  /// Three blank tasks: a dashed circle and a placeholder line each.
  void _paintTasks(Canvas canvas) {
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _ringStroke
      ..color = TaskaraAccents.emptyDash;
    final line = Paint()..color = TaskaraAccents.emptyLine;

    for (final (index, y) in _taskYs.indexed) {
      _dashedCircle(canvas, Offset(_ringX, y), ring);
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

  /// Dashes as SVG lays them: from 3 o'clock, clockwise, [_ringDash] on and
  /// off.
  void _dashedCircle(Canvas canvas, Offset centre, Paint paint) {
    final circle = Path()
      ..addArc(
        Rect.fromCircle(center: centre, radius: _ringRadius),
        0,
        2 * math.pi,
      );
    for (final PathMetric metric in circle.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 2 * _ringDash) {
        canvas.drawPath(
          metric.extractPath(d, math.min(d + _ringDash, metric.length)),
          paint,
        );
      }
    }
  }

  void _paintBadge(Canvas canvas) {
    canvas
      ..drawCircle(_badgeCentre, _badgeRingRadius, Paint()..color = badgeRing)
      ..drawCircle(
        _badgeCentre,
        _badgeRadius,
        Paint()..color = TaskaraAccents.amber,
      )
      ..drawPath(
        Path()
          ..moveTo(_badgeCentre.dx, _badgeCentre.dy - _plusHalf)
          ..relativeLineTo(0, 2 * _plusHalf)
          ..moveTo(_badgeCentre.dx - _plusHalf, _badgeCentre.dy)
          ..relativeLineTo(2 * _plusHalf, 0),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = _plusStroke
          ..strokeCap = StrokeCap.round
          ..color = TaskaraAccents.emptyPlus,
      );
  }

  @override
  bool shouldRepaint(_EmptyArtPainter old) => old.badgeRing != badgeRing;
}
