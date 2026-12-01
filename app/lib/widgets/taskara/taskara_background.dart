import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/taskara_tokens.dart';

/// Full-screen page background: the base gradient with the radial glows on
/// top, both from [TaskaraTokens]. It runs behind a transparent status bar.
class TaskaraBackground extends StatelessWidget {
  const TaskaraBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<TaskaraTokens>()!;
    final isDark = theme.brightness == Brightness.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Only the status bar is set; the navigation bar is left as it is.
      value: SystemUiOverlayStyle(
        statusBarColor: tokens.pageTop.withValues(alpha: 0),
        systemStatusBarContrastEnforced: false,
        // Android takes the icon brightness, iOS the background brightness.
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: theme.brightness,
      ),
      child: SizedBox.expand(
        child: CustomPaint(
          painter: _BackgroundPainter(tokens),
          child: child,
        ),
      ),
    );
  }
}

class _BackgroundPainter extends CustomPainter {
  const _BackgroundPainter(this.tokens);

  final TaskaraTokens tokens;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;

    canvas.drawRect(
      bounds,
      Paint()
        ..shader = ui.Gradient.linear(
          bounds.topCenter,
          bounds.bottomCenter,
          [tokens.pageTop, tokens.pageBottom],
        ),
    );

    // Glows are listed top layer first, so paint them in reverse.
    for (final glow in tokens.pageGlows.reversed) {
      final center = glow.center.alongSize(size);
      // CSS measures the radius against the farthest corner.
      final farthestCorner = Offset(
        math.max(center.dx, size.width - center.dx),
        math.max(center.dy, size.height - center.dy),
      ).distance;

      canvas.drawRect(
        bounds,
        Paint()
          ..shader = ui.Gradient.radial(
            center,
            glow.radius * farthestCorner,
            [glow.color, glow.color.withValues(alpha: 0)],
          ),
      );
    }
  }

  @override
  bool shouldRepaint(_BackgroundPainter oldDelegate) {
    return oldDelegate.tokens != tokens;
  }
}
