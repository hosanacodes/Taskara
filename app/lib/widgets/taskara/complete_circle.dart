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
class CompleteCircle extends StatelessWidget {
  const CompleteCircle({super.key, required this.color, required this.onTap});

  /// Colours the border and the tick.
  final Color color;

  final VoidCallback onTap;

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
            child: Center(
              child: SvgPicture.string(
                _tick,
                width: TaskaraMetrics.completeCircleTickSize,
                height: TaskaraMetrics.completeCircleTickSize,
                theme: SvgTheme(currentColor: color),
                semanticsLabel: 'Mark done',
              ),
            ),
          ),
        ),
      ),
    );
  }
}
