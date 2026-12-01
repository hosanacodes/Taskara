import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:taskara/theme/taskara_metrics.dart';
import 'package:taskara/theme/taskara_tokens.dart';

/// The Needs attention hero art: four rising columns, the two tallest in
/// amber, with a badge and rays over the tallest while any task needs
/// attention.
///
/// Drawn from the mockup's SVG (view box `0 -3 212 90`), scaled into its box
/// the way SVG does by default: evenly, to fit, centred.
class AttentionArt extends StatelessWidget {
  const AttentionArt({
    super.key,
    required this.count,
    required this.badgeColor,
  });

  /// Open high and urgent tasks.
  final int count;

  /// The disc behind the badge's exclamation mark.
  final Color badgeColor;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: count == 0 ? 'Nothing urgent' : '$count high or urgent',
      child: CustomPaint(
        size: const Size(
          TaskaraMetrics.heroArtWidth,
          TaskaraMetrics.heroArtHeight,
        ),
        painter: _AttentionArtPainter(
          active: count > 0,
          badgeColor: badgeColor,
        ),
      ),
    );
  }
}

// Geometry in view box units, read from the mockup's SVG.
const Rect _viewBox = Rect.fromLTWH(0, -3, 212, 90);

/// Left to right; the last two turn amber while any task needs attention.
const List<Rect> _columns = [
  Rect.fromLTWH(30, 62, 30, 14),
  Rect.fromLTWH(74, 48, 30, 28),
  Rect.fromLTWH(118, 32, 30, 44),
  Rect.fromLTWH(162, 16, 30, 60),
];

/// SVG `rx="9"`: the vertical radius follows, and each is capped at half the
/// side, so the shortest column gets 9 x 7 corners.
const double _columnRadius = 9;

const double _rayStroke = 2.4;
const List<(Offset, Offset)> _rays = [
  (Offset(177, 12), Offset(177, 4)),
  (Offset(165, 15), Offset(159, 10)),
  (Offset(189, 15), Offset(195, 10)),
];

const Offset _badgeCentre = Offset(177, 30);
const double _badgeRadius = 8;
const double _markStroke = 2.6;
const Offset _markTop = Offset(177, 26);
const Offset _markBottom = Offset(177, 31);
const Offset _markDot = Offset(177, 34.5);
const double _markDotRadius = 1.5;

class _AttentionArtPainter extends CustomPainter {
  _AttentionArtPainter({required this.active, required this.badgeColor});

  final bool active;
  final Color badgeColor;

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

    _paintColumns(canvas);
    if (active) {
      _paintRays(canvas);
      _paintBadge(canvas);
    }

    canvas.restore();
  }

  void _paintColumns(Canvas canvas) {
    final colours = active
        ? const [
            TaskaraAccents.heroLine,
            TaskaraAccents.heroLine,
            TaskaraAccents.paleAmber,
            TaskaraAccents.amber,
          ]
        : List.filled(_columns.length, TaskaraAccents.heroLine);
    for (final (index, rect) in _columns.indexed) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          rect,
          Radius.elliptical(
            math.min(_columnRadius, rect.width / 2),
            math.min(_columnRadius, rect.height / 2),
          ),
        ),
        Paint()..color = colours[index],
      );
    }
  }

  void _paintRays(Canvas canvas) {
    final ray = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _rayStroke
      ..strokeCap = StrokeCap.round
      ..color = TaskaraAccents.amber;
    for (final (from, to) in _rays) {
      canvas.drawLine(from, to, ray);
    }
  }

  void _paintBadge(Canvas canvas) {
    final mark = Paint()..color = TaskaraAccents.heroText;
    canvas
      ..drawCircle(_badgeCentre, _badgeRadius, Paint()..color = badgeColor)
      ..drawLine(
        _markTop,
        _markBottom,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = _markStroke
          ..strokeCap = StrokeCap.round
          ..color = TaskaraAccents.heroText,
      )
      ..drawCircle(_markDot, _markDotRadius, mark);
  }

  @override
  bool shouldRepaint(_AttentionArtPainter old) =>
      old.active != active || old.badgeColor != badgeColor;
}
