import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_tokens.dart';
import 'cached_chrome.dart';
import 'taskara_shadow.dart';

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
    this.radius = TaskaraMetrics.radiusSectionCard,
    this.blurSigma,
    this.underlay,
    required this.child,
  }) : _auth = false;

  /// The slightly more opaque recipe for auth screens.
  const FrostedCard.auth({
    super.key,
    this.padding = EdgeInsets.zero,
    this.radius = TaskaraMetrics.radiusSectionCard,
    this.blurSigma,
    this.underlay,
    required this.child,
  }) : _auth = true;

  /// The corner radius: a section card's, unless a button-sized card wants a
  /// smaller one.
  final double radius;

  /// The backdrop blur's sigma, where the recipe's own is not wanted.
  final double? blurSigma;

  /// A colour laid over the blurred backdrop and under the recipe's fill, to
  /// make the glass less see-through.
  final Color? underlay;

  final EdgeInsetsGeometry padding;
  final Widget child;
  final bool _auth;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final frost = _auth ? tokens.frostAuth : tokens.frostCard;

    final shadows = [
      for (final shadow in frost.shadow)
        taskaraShadow(
          x: shadow.offset.dx,
          y: shadow.offset.dy,
          blur: shadow.blurRadius, // tokens hold the CSS blur value
          color: shadow.color,
        ),
    ];
    final sigma = blurSigma ?? frost.blur;
    final corners = BorderRadius.circular(radius);

    // The shadow is drawn over the card, so the backdrop blur never samples
    // it. It is clipped to the outside of the card, so it covers nothing. The
    // shadow and the card's fill, highlight and border do not change while the
    // card keeps its size, so each is painted once into a texture.
    final blurred = Scrollable.maybeOf(context) == null;
    return CachedChrome(
      foreground: true,
      recipe: (frost, radius),
      margin: _shadowReach(shadows),
      paintChrome: (canvas, size) =>
          _paintOuterShadow(canvas, size, shadows, corners),
      child: ClipRRect(
        borderRadius: corners,
        child: BackdropFilter(
          enabled: blurred,
          filter: ui.ImageFilter.blur(
            sigmaX: sigma,
            sigmaY: sigma,
            tileMode: TileMode.mirror, // as the browser's backdrop-filter
          ),
          child: CachedChrome(
            recipe: (frost, blurred, underlay, radius),
            paintChrome: (canvas, size) => _paintFrost(
              canvas,
              size,
              frost,
              corners,
              underlay: underlay,
              bleed: !blurred,
            ),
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
///
/// Drawn inside the card's rounded clip. Where the clip cuts what is drawn
/// straight into the page, the card's outer edge is anti-aliased once, by the
/// shapes and the clip together: with [bleed] the fill and the border run a
/// pixel past that edge, so that a picture of them, drawn through the clip, is
/// thinned by the clip alone and not a second time by its own edge. Behind a
/// backdrop blur the shapes are drawn into a layer of their own first, and
/// the edge is thinned twice live as well, so there [bleed] is off.
void _paintFrost(
  Canvas canvas,
  Size size,
  TaskaraFrost frost,
  BorderRadius radius, {
  required Color? underlay,
  required bool bleed,
}) {
  final outer = radius.toRRect(Offset.zero & size);
  final inner = outer.deflate(TaskaraFrost.borderWidth);
  final edge = bleed ? outer.inflate(1) : outer;

  if (underlay != null) {
    canvas.drawRRect(edge, Paint()..color = underlay);
  }

  // CSS sizes the gradient to the area inside the border and tiles it
  // underneath the border.
  canvas.drawRRect(
    edge,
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

  canvas.drawDRRect(edge, inner, Paint()..color = frost.border);
}

/// How far the widest shadow reaches: its offset plus three sigmas.
double _shadowReach(List<BoxShadow> shadows) {
  return shadows.fold<double>(
    0,
    (widest, s) => math.max(
      widest,
      s.offset.distance + s.spreadRadius + s.blurSigma * 3,
    ),
  );
}

/// Draws [shadows] everywhere except under the card, like a CSS box-shadow.
void _paintOuterShadow(
  Canvas canvas,
  Size size,
  List<BoxShadow> shadows,
  BorderRadius radius,
) {
  final card = radius.toRRect(Offset.zero & size);
  final reach = _shadowReach(shadows);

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
