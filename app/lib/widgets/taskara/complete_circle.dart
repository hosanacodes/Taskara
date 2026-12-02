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

/// Round tap-to-complete button at the end of a task row.
///
/// While [fill] runs from 0 to 1 the circle fills with its own colour and a
/// white tick draws over it. It is the caller that runs it, and that decides
/// what happens when it ends.
class CompleteCircle extends StatelessWidget {
  const CompleteCircle({
    super.key,
    required this.color,
    required this.onTap,
    this.fill,
  });

  /// Colours the border and the tick.
  final Color color;

  final VoidCallback onTap;

  /// Tap-to-complete progress, or null when the circle does not animate.
  final Animation<double>? fill;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final borderRadius = BorderRadius.circular(
      TaskaraMetrics.radiusCompleteCircle,
    );

    return Semantics(
      button: true,
      child: Container(
        width: TaskaraMetrics.completeCircleSize,
        height: TaskaraMetrics.completeCircleSize,
        decoration: BoxDecoration(
          // A fully rounded box, not BoxShape.circle: the stroked circle that
          // draws comes out thinner than the border width on Android.
          borderRadius: borderRadius,
          color: tokens.thumb,
          border: Border.all(
            color: color.withValues(
              alpha: TaskaraMetrics.completeCircleBorderOpacity,
            ),
            width: TaskaraMetrics.completeCircleBorderWidth,
          ),
          boxShadow: taskaraTileShadows(tokens),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: borderRadius,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Center(
                  child: SvgPicture.string(
                    _tick,
                    width: TaskaraMetrics.completeCircleTickSize,
                    height: TaskaraMetrics.completeCircleTickSize,
                    theme: SvgTheme(currentColor: color),
                    semanticsLabel: 'Mark done',
                  ),
                ),
                if (fill != null)
                  IgnorePointer(
                    child: CustomPaint(painter: _FillPainter(color, fill!)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A disc of the circle's colour grows from the middle, then a white tick
/// draws across it. Nothing is drawn before the tap.
class _FillPainter extends CustomPainter {
  _FillPainter(this.color, this.progress) : super(repaint: progress);

  final Color color;
  final Animation<double> progress;

  /// The tick is the mockup's, in a 24 x 24 box shown at the tick size.
  static final Path _tickPath = Path()
    ..moveTo(5, 12.5)
    ..relativeLineTo(4.5, 4.5)
    ..lineTo(19, 7.5);

  /// Share of the animation the disc takes to fill; the tick draws over the
  /// rest, starting a little before the disc is full.
  static const double _fillShare = 0.6;
  static const double _tickFrom = 0.4;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t <= 0) return;

    final centre = size.center(Offset.zero);
    final fill = Curves.easeOut.transform((t / _fillShare).clamp(0.0, 1.0));
    canvas.drawCircle(
      centre,
      size.shortestSide / 2 * fill,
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
  bool shouldRepaint(_FillPainter old) =>
      old.color != color || old.progress != progress;
}
