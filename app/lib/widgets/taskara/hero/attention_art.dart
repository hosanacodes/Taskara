import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:taskara/theme/taskara_metrics.dart';
import 'package:taskara/theme/taskara_tokens.dart';
import 'package:taskara/widgets/taskara/motion/art_player.dart';
import 'package:taskara/widgets/taskara/motion/taskara_motion.dart';

/// The Needs attention hero art: four rising columns, the two tallest in
/// amber, with a badge and rays over the tallest while any task needs
/// attention.
///
/// Drawn from the mockup's SVG (view box `0 -3 212 90`), scaled into its box
/// the way SVG does by default: evenly, to fit, centred.
///
/// Plays when it first becomes the centre item and again when it gains or
/// loses its badge while it is: the columns rise from the baseline one after
/// the other, then the badge pops and the rays and its mark fade in.
class AttentionArt extends StatefulWidget {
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
  State<AttentionArt> createState() => _AttentionArtState();
}

class _AttentionArtState extends State<AttentionArt>
    with SingleTickerProviderStateMixin {
  late final ArtPlayer _player = ArtPlayer(vsync: this, id: 'hero.attention');

  bool get _active => widget.count > 0;

  /// Only whether the badge shows changes the picture.
  List<Object?> get _values => [_active];

  int get _totalMs {
    var end = TaskaraMetrics.motionColumnStep * (_columns.length - 1) +
        TaskaraMetrics.motionDrawMs;
    if (_active) {
      end = math.max(
        end,
        math.max(
          TaskaraMetrics.motionBadgeDelay + TaskaraMetrics.motionPopMs,
          math.max(
            TaskaraMetrics.motionRayDelays.last + TaskaraMetrics.motionFadeMs,
            TaskaraMetrics.motionBadgeStemDelay + TaskaraMetrics.motionFadeMs,
          ),
        ),
      );
    }
    return end;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _player.update(context, values: _values, totalMs: _totalMs);
  }

  @override
  void didUpdateWidget(AttentionArt oldWidget) {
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
    return Semantics(
      label: widget.count == 0
          ? 'Nothing urgent'
          : '${widget.count} high or urgent',
      child: RepaintBoundary(
        child: CustomPaint(
          size: const Size(
            TaskaraMetrics.heroArtWidth,
            TaskaraMetrics.heroArtHeight,
          ),
          painter: _AttentionArtPainter(
            active: _active,
            badgeColor: widget.badgeColor,
            clock: _player.clock,
          ),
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
  _AttentionArtPainter({
    required this.active,
    required this.badgeColor,
    required this.clock,
  }) : super(repaint: clock.progress);

  final bool active;
  final Color badgeColor;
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
    _paintColumns(canvas, ms);
    if (active) {
      _paintRays(canvas, ms);
      _paintBadge(canvas, ms);
    }

    canvas.restore();
  }

  /// Each column rises from its own baseline, [TaskaraMetrics.motionColumnStep]
  /// after the one before it.
  void _paintColumns(Canvas canvas, double ms) {
    final colours = active
        ? const [
            TaskaraAccents.heroLine,
            TaskaraAccents.heroLine,
            TaskaraAccents.paleAmber,
            TaskaraAccents.amber,
          ]
        : List.filled(_columns.length, TaskaraAccents.heroLine);
    for (final (index, rect) in _columns.indexed) {
      final rise = TaskaraMotion.step(
        ms,
        TaskaraMetrics.motionColumnStep * index,
        TaskaraMetrics.motionDrawMs,
      );
      if (rise <= 0) continue;
      canvas
        ..save()
        ..translate(0, rect.bottom)
        ..scale(1, rise)
        ..translate(0, -rect.bottom)
        ..drawRRect(
          RRect.fromRectAndRadius(
            rect,
            Radius.elliptical(
              math.min(_columnRadius, rect.width / 2),
              math.min(_columnRadius, rect.height / 2),
            ),
          ),
          Paint()..color = colours[index],
        )
        ..restore();
    }
  }

  void _paintRays(Canvas canvas, double ms) {
    for (final (index, (from, to)) in _rays.indexed) {
      final fade = TaskaraMotion.step(
        ms,
        TaskaraMetrics.motionRayDelays[index],
        TaskaraMetrics.motionFadeMs,
      );
      if (fade <= 0) continue;
      canvas.drawLine(
        from,
        to,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = _rayStroke
          ..strokeCap = StrokeCap.round
          ..color = TaskaraAccents.amber.withValues(alpha: fade),
      );
    }
  }

  /// The disc pops with a small overshoot; the mark's stem and dot fade in
  /// on their own.
  void _paintBadge(Canvas canvas, double ms) {
    final pop = TaskaraMotion.pop(
      ms,
      TaskaraMetrics.motionBadgeDelay,
      TaskaraMetrics.motionPopMs,
      TaskaraMetrics.motionPopOvershoot,
    );
    if (pop.opacity > 0) {
      canvas
        ..save()
        ..translate(_badgeCentre.dx, _badgeCentre.dy)
        ..scale(pop.scale)
        ..translate(-_badgeCentre.dx, -_badgeCentre.dy)
        ..drawCircle(
          _badgeCentre,
          _badgeRadius,
          Paint()..color = badgeColor.withValues(alpha: pop.opacity),
        )
        ..restore();
    }

    final stem = TaskaraMotion.step(
      ms,
      TaskaraMetrics.motionBadgeStemDelay,
      TaskaraMetrics.motionFadeMs,
    );
    if (stem > 0) {
      canvas.drawLine(
        _markTop,
        _markBottom,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = _markStroke
          ..strokeCap = StrokeCap.round
          ..color = TaskaraAccents.heroText.withValues(alpha: stem),
      );
    }

    final dot = TaskaraMotion.step(
      ms,
      TaskaraMetrics.motionBadgeDotDelay,
      TaskaraMetrics.motionFadeMs,
    );
    if (dot > 0) {
      canvas.drawCircle(
        _markDot,
        _markDotRadius,
        Paint()..color = TaskaraAccents.heroText.withValues(alpha: dot),
      );
    }
  }

  @override
  bool shouldRepaint(_AttentionArtPainter old) =>
      old.active != active ||
      old.badgeColor != badgeColor ||
      old.clock.totalMs != clock.totalMs;
}
