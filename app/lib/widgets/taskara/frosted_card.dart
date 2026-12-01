import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_tokens.dart';
import 'taskara_shadow.dart';

const BorderRadius _radius = BorderRadius.all(
  Radius.circular(TaskaraMetrics.radiusSectionCard),
);

/// Frosted glass card: backdrop blur, gradient fill, border, inner top
/// highlight and a shadow that falls outside the card only.
///
/// Inside a scroll view the card is drawn without the blur. Only the smooth
/// page background is ever behind a card that scrolls with the page, so there
/// is nothing to blur, and the blur would take colour from the card's
/// neighbours, which the browser's backdrop-filter does not. Flutter's bounded
/// blur draws bands across such cards on Android. A card that floats over
/// content, like the nav bar, is blurred.
///
/// [padding] starts inside the border, as CSS padding does.
class FrostedCard extends StatelessWidget {
  /// The recipe for section cards and the bottom nav.
  const FrostedCard({
    super.key,
    this.padding = EdgeInsets.zero,
    required this.child,
  }) : _auth = false;

  /// The slightly more opaque recipe for auth screens.
  const FrostedCard.auth({
    super.key,
    this.padding = EdgeInsets.zero,
    required this.child,
  }) : _auth = true;

  final EdgeInsetsGeometry padding;
  final Widget child;
  final bool _auth;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final frost = _auth ? tokens.frostAuth : tokens.frostCard;

    // The shadow is a foreground painter so the backdrop blur never samples
    // it. It is clipped to the outside of the card, so it covers nothing.
    return CustomPaint(
      foregroundPainter: _OuterShadowPainter([
        for (final shadow in frost.shadow)
          taskaraShadow(
            x: shadow.offset.dx,
            y: shadow.offset.dy,
            blur: shadow.blurRadius, // tokens hold the CSS blur value
            color: shadow.color,
          ),
      ]),
      child: ClipRRect(
        borderRadius: _radius,
        child: BackdropFilter(
          enabled: Scrollable.maybeOf(context) == null,
          filter: ui.ImageFilter.blur(
            sigmaX: frost.blur,
            sigmaY: frost.blur,
            tileMode: TileMode.mirror, // as the browser's backdrop-filter
          ),
          child: CustomPaint(
            painter: _FrostPainter(frost),
            child: Padding(
              padding:
                  const EdgeInsets.all(TaskaraFrost.borderWidth).add(padding),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Fill, inner highlight and border, in CSS paint order.
class _FrostPainter extends CustomPainter {
  const _FrostPainter(this.frost);

  final TaskaraFrost frost;

  @override
  void paint(Canvas canvas, Size size) {
    final outer = _radius.toRRect(Offset.zero & size);
    final inner = outer.deflate(TaskaraFrost.borderWidth);

    // CSS sizes the gradient to the area inside the border and tiles it
    // underneath the border.
    canvas.drawRRect(
      outer,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, TaskaraFrost.borderWidth),
          Offset(0, size.height - TaskaraFrost.borderWidth),
          [frost.fillTop, frost.fillBottom],
          null,
          TileMode.repeated,
        ),
    );

    // `inset 0 1px 0`: the part of the inner shape that a copy of itself,
    // moved down, does not cover.
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRRect(inner),
        Path()
          ..addRRect(
            inner.shift(const Offset(0, TaskaraFrost.highlightHeight)),
          ),
      ),
      Paint()..color = frost.highlight,
    );

    canvas.drawDRRect(outer, inner, Paint()..color = frost.border);
  }

  @override
  bool shouldRepaint(_FrostPainter oldDelegate) => oldDelegate.frost != frost;
}

/// Draws [shadows] everywhere except under the card, like a CSS box-shadow.
class _OuterShadowPainter extends CustomPainter {
  const _OuterShadowPainter(this.shadows);

  final List<BoxShadow> shadows;

  @override
  void paint(Canvas canvas, Size size) {
    final card = _radius.toRRect(Offset.zero & size);

    // How far the widest shadow reaches: its offset plus three sigmas.
    final reach = shadows.fold<double>(
      0,
      (widest, s) => math.max(
        widest,
        s.offset.distance + s.spreadRadius + s.blurSigma * 3,
      ),
    );

    canvas.save();
    canvas.clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect((Offset.zero & size).inflate(reach))
        ..addRRect(card),
    );
    for (final shadow in shadows) {
      canvas.drawRRect(
        card.shift(shadow.offset).inflate(shadow.spreadRadius),
        shadow.toPaint(),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OuterShadowPainter oldDelegate) {
    return !listEquals(oldDelegate.shadows, shadows);
  }
}
