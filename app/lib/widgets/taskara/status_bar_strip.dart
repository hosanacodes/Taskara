import 'package:flutter/material.dart';

import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_tokens.dart';

/// Keeps the status bar readable while content scrolls under it: a strip of the
/// page background's top colour, as tall as the status bar, pinned over [child]
/// and fading out at its lower edge.
///
/// It is invisible while [child] rests at the top, and is solid by the time the
/// content has moved up as far as the status bar.
class StatusBarStrip extends StatefulWidget {
  const StatusBarStrip({super.key, required this.child});

  /// The screen's vertical scroll view.
  final Widget child;

  @override
  State<StatusBarStrip> createState() => _StatusBarStripState();
}

class _StatusBarStripState extends State<StatusBarStrip> {
  /// 0 at rest at the top, 1 once the content has moved far enough.
  double _opacity = 0;

  /// Matches the strip to how far [child] has scrolled. Scroll views inside the
  /// content are ignored.
  bool _follow(ScrollMetrics metrics, int depth) {
    if (depth == 0 && metrics.axis == Axis.vertical) {
      final opacity =
          (metrics.extentBefore / TaskaraMetrics.statusBarHeaderGap)
              .clamp(0.0, 1.0);
      if (opacity != _opacity) setState(() => _opacity = opacity);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final height = MediaQuery.paddingOf(context).top;
    final colour = tokens.pageTop.withValues(alpha: _opacity);
    // Where the fade starts, as a fraction of the strip.
    final fadeStart = height > TaskaraMetrics.statusBarStripFade
        ? 1 - TaskaraMetrics.statusBarStripFade / height
        : 0.0;

    // Scrolling sends the first notification. The second covers content that
    // changes size, which can move the view without a scroll.
    return NotificationListener<ScrollUpdateNotification>(
      onNotification: (n) => _follow(n.metrics, n.depth),
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: (n) => _follow(n.metrics, n.depth),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            widget.child,
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: height,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [colour, colour, colour.withValues(alpha: 0)],
                      stops: [0, fadeStart, 1],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
