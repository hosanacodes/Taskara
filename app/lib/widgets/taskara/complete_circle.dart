import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_tokens.dart';
import 'task_tiles.dart' show taskaraTileShadows;

// The tick from the mockup, drawn faintly. `stroke` has to sit on the path
// itself: flutter_svg ignores the opacity otherwise.
const String _tick = '<svg viewBox="0 0 24 24" fill="none" '
    'stroke-width="3" stroke-linecap="round" stroke-linejoin="round">'
    '<path d="M5 12.5l4.5 4.5L19 7.5" stroke="currentColor" opacity="0.55"/>'
    '</svg>';

/// Share of [CompleteCircle.fill] the disc takes to fill; the tick draws over
/// the rest, starting a little before the disc is full.
const double _fillShare = 0.6;
const double _tickFrom = 0.4;

/// Share of it the bounce takes to reach its top; it settles over the rest.
const double _bouncePeak = 0.4;

/// Round tap-to-complete button at the end of a task row.
///
/// While [fill] runs from 0 to 1 the circle fills with the theme's green, a
/// white tick draws over it and the whole circle bounces. It is the caller that
/// runs it, and that decides what happens when it ends. Once [fill] has left 0
/// the circle ignores taps, until it is back at 0.
class CompleteCircle extends StatelessWidget {
  const CompleteCircle({
    super.key,
    required this.color,
    required this.onTap,
    this.fill,
    this.doneColor,
  });

  /// Colours the border and the tick until the circle fills with green.
  final Color color;

  final VoidCallback onTap;

  /// The green it fills with, where the theme's is not wanted: a row that
  /// stays on screen once done has to end in its own done colour.
  final Color? doneColor;

  /// Tap-to-complete progress, or null when the circle does not animate.
  final Animation<double>? fill;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final fill = this.fill;

    final tick = SvgPicture.string(
      _tick,
      width: TaskaraMetrics.completeCircleTickSize,
      height: TaskaraMetrics.completeCircleTickSize,
      theme: SvgTheme(currentColor: color),
      semanticsLabel: 'Mark done',
    );

    return Semantics(
      button: true,
      child: fill == null
          ? _circle(tokens, tick, 0)
          : AnimatedBuilder(
              animation: fill,
              child: tick,
              builder: (context, tick) => _circle(tokens, tick!, fill.value),
            ),
    );
  }

  Widget _circle(TaskaraTokens tokens, Widget tick, double t) {
    final borderRadius = BorderRadius.circular(
      TaskaraMetrics.radiusCompleteCircle,
    );
    final filled = _filled(t);
    final green = doneColor ?? tokens.green;
    final border = Color.lerp(
      color.withValues(alpha: TaskaraMetrics.completeCircleBorderOpacity),
      green,
      filled,
    )!;

    return Transform.scale(
      scale: _bounce(t),
      child: Container(
        width: TaskaraMetrics.completeCircleSize,
        height: TaskaraMetrics.completeCircleSize,
        decoration: BoxDecoration(
          // A fully rounded box, not BoxShape.circle: the stroked circle that
          // draws comes out thinner than the border width on Android.
          borderRadius: borderRadius,
          color: tokens.thumb,
          border: Border.all(
            color: border,
            width: TaskaraMetrics.completeCircleBorderWidth,
          ),
          boxShadow: taskaraTileShadows(tokens),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            // A second tap does nothing while the sequence runs.
            onTap: t > 0 ? null : onTap,
            borderRadius: borderRadius,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Center(child: tick),
                if (t > 0)
                  IgnorePointer(
                    child: CustomPaint(
                      painter: _FillPainter(green, t),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// How far the disc has grown, 0 to 1.
  static double _filled(double t) =>
      Curves.easeOut.transform((t / _fillShare).clamp(0.0, 1.0));

  /// Up to the bounce scale in the first part, then back to 1.
  static double _bounce(double t) {
    const top = TaskaraMetrics.motionCompleteBounceScale - 1;
    if (t <= 0) return 1;
    if (t < _bouncePeak) {
      return 1 + top * Curves.easeOut.transform(t / _bouncePeak);
    }
    final settle = ((t - _bouncePeak) / (1 - _bouncePeak)).clamp(0.0, 1.0);
    return 1 + top * (1 - Curves.easeInOut.transform(settle));
  }
}

/// A disc of green grows from the middle, then a white tick draws across it.
/// Nothing is drawn before the tap.
class _FillPainter extends CustomPainter {
  _FillPainter(this.color, this.t);

  final Color color;

  /// Progress of the whole animation, 0 to 1.
  final double t;

  /// The tick is the mockup's, in a 24 x 24 box shown at the tick size.
  static final Path _tickPath = Path()
    ..moveTo(5, 12.5)
    ..relativeLineTo(4.5, 4.5)
    ..lineTo(19, 7.5);

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0) return;

    // The disc ends half a border width under the border, which is green by
    // then: edge to edge, the two anti-aliased edges leave a dark hairline.
    final centre = size.center(Offset.zero);
    canvas.drawCircle(
      centre,
      (size.shortestSide / 2 + TaskaraMetrics.completeCircleBorderWidth / 2) *
          CompleteCircle._filled(t),
      Paint()..color = color,
    );

    final draw = Curves.easeOut
        .transform(((t - _tickFrom) / (1 - _tickFrom)).clamp(0.0, 1.0));
    if (draw <= 0) return;

    const box = TaskaraMetrics.completeCircleTickSize;
    const scale = box / 24;
    final path = Path();
    for (final metric in _tickPath.computeMetrics()) {
      path.addPath(metric.extractPath(0, metric.length * draw), Offset.zero);
    }
    canvas
      ..save()
      ..translate(centre.dx - box / 2, centre.dy - box / 2)
      ..scale(scale)
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.4
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = TaskaraAccents.heroText,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_FillPainter old) => old.color != color || old.t != t;
}
