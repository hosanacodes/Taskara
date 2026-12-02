import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../theme/taskara_metrics.dart';
import '../../../theme/taskara_tokens.dart';
import '../hero/hero_carousel.dart' show heroGradientLine;

/// The Taskara mark: a hand of three fanned task cards, the front one a
/// checklist with its first item ticked in amber.
///
/// Drawn from `logo-mark.svg`, including the soft shadow under each card,
/// which an SVG widget would leave out. The mark is art, so it looks the same
/// in light and dark.
class TaskaraLogo extends StatelessWidget {
  const TaskaraLogo({
    super.key,
    required this.size,
    this.semanticLabel = 'Taskara',
  });

  /// Width and height of the mark, in logical pixels.
  final double size;

  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      image: true,
      child: CustomPaint(
        size: Size.square(size),
        painter: const TaskaraLogoPainter(),
      ),
    );
  }
}

/// Draws `logo-mark.svg` into whatever square it is given.
class TaskaraLogoPainter extends CustomPainter {
  const TaskaraLogoPainter();

  /// The SVG's view box.
  static const double _viewBox = 120;

  /// Each card's shadow: `feDropShadow dx=0 dy=4 stdDeviation=4`.
  static const double _shadowOffsetY = 4;
  static const double _shadowSigma = 4;

  /// The two back cards turn about this point.
  static const Offset _pivot = Offset(60, 114);

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height) / _viewBox;
    Rect box(double x, double y, double w, double h) =>
        Rect.fromLTWH(x * s, y * s, w * s, h * s);
    RRect card(double x, double y, double w, double h, double radius) =>
        RRect.fromRectAndRadius(
          box(x, y, w, h),
          Radius.circular(radius * s),
        );

    // An SVG clips what it draws to its view box.
    canvas.save();
    canvas.clipRect(Offset.zero & Size.square(_viewBox * s));

    // The cards, back one first. Each casts its shadow over what is behind it.
    _drawCard(
      canvas,
      s,
      card(27, 20, 66, 86, 16),
      degrees: -18,
      fill: Paint()..color = TaskaraAccents.logoCardBack,
    );
    _drawCard(
      canvas,
      s,
      card(27, 20, 66, 86, 16),
      degrees: 16,
      fill: Paint()..color = TaskaraAccents.logoCardMiddle,
    );
    final front = card(21, 10, 78, 97, 19);
    _drawCard(
      canvas,
      s,
      front,
      degrees: 0,
      fill: Paint()
        ..shader = ui.Gradient.linear(
          front.outerRect.topCenter,
          front.outerRect.bottomCenter,
          [TaskaraAccents.logoCardTop, TaskaraAccents.logoCardBottom],
        ),
    );

    // The ticked disc, shaded from its top left to its bottom right.
    final disc = box(31, 24, 20, 20);
    canvas.drawCircle(
      disc.center,
      10 * s,
      Paint()
        ..shader = ui.Gradient.linear(
          disc.topLeft,
          disc.bottomRight,
          [TaskaraAccents.logoDiscTop, TaskaraAccents.logoDiscBottom],
        ),
    );
    canvas.drawPath(
      Path()
        ..moveTo(36.4 * s, 34.5 * s)
        ..relativeLineTo(3.3 * s, 3.5 * s)
        ..relativeLineTo(6.2 * s, -7 * s),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5 * s
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = TaskaraAccents.logoInk,
    );

    // The three lines of the checklist.
    canvas.drawRRect(
      card(58, 29, 31, 10, 5),
      Paint()..color = TaskaraAccents.logoInk,
    );
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4 * s
      ..color = TaskaraAccents.logoRing;
    final line = Paint()..color = TaskaraAccents.logoLine;
    canvas.drawCircle(Offset(41 * s, 60 * s), 7.6 * s, ring);
    canvas.drawRRect(card(58, 55, 26, 10, 5), line);
    canvas.drawCircle(Offset(41 * s, 85 * s), 7.6 * s, ring);
    canvas.drawRRect(card(58, 80, 18, 10, 5), line);

    canvas.restore();
  }

  /// Draws [shape] turned [degrees] about the pivot, with its shadow under it.
  ///
  /// The shadow is the turned shape moved straight down, not down along the
  /// card, because the SVG filter works on the turned result.
  void _drawCard(
    Canvas canvas,
    double s,
    RRect shape, {
    required double degrees,
    required Paint fill,
  }) {
    void turned(void Function() draw) {
      canvas
        ..save()
        ..translate(_pivot.dx * s, _pivot.dy * s)
        ..rotate(degrees * math.pi / 180)
        ..translate(-_pivot.dx * s, -_pivot.dy * s);
      draw();
      canvas.restore();
    }

    canvas
      ..save()
      ..translate(0, _shadowOffsetY * s);
    turned(
      () => canvas.drawRRect(
        shape,
        Paint()
          ..color = TaskaraAccents.logoShadow
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, _shadowSigma * s),
      ),
    );
    canvas.restore();

    turned(() => canvas.drawRRect(shape, fill));
  }

  @override
  bool shouldRepaint(TaskaraLogoPainter oldDelegate) => false;
}

/// The app tile: [TaskaraLogo] on the indigo rounded square, with its soft
/// highlight at the top left, its light top edge and its shadow.
///
/// Every part scales with [size], so the tile keeps its look from the 112 px of
/// the splash screen to the largest sizes on the logo sheet.
class TaskaraLogoTile extends StatelessWidget {
  const TaskaraLogoTile({
    super.key,
    this.size = TaskaraMetrics.splashTileSize,
    this.semanticLabel = 'Taskara',
  });

  final double size;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final scale = size / TaskaraMetrics.logoTileReferenceSize;
    final padding = TaskaraMetrics.logoTilePadding * scale;

    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _TilePainter(scale),
        child: Padding(
          padding: EdgeInsets.all(padding),
          child: TaskaraLogo(
            size: size - 2 * padding,
            semanticLabel: semanticLabel,
          ),
        ),
      ),
    );
  }
}

class _TilePainter extends CustomPainter {
  const _TilePainter(this.scale);

  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final tile = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(TaskaraMetrics.logoTileRadius * scale),
    );

    // The shadow, under the tile. CSS blurs with a sigma of half its blur value.
    canvas.drawRRect(
      tile.shift(Offset(0, TaskaraMetrics.logoTileShadowOffsetY * scale)),
      Paint()
        ..color = TaskaraAccents.logoTileShadow
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          TaskaraMetrics.logoTileShadowBlur * scale / 2,
        ),
    );

    // The fill, along the same 160 degree line as the hero.
    final (begin, end) = heroGradientLine(TaskaraTokens.heroGradientAngle, size);
    canvas.drawRRect(
      tile,
      Paint()
        ..shader = ui.Gradient.linear(
          begin.alongSize(size),
          end.alongSize(size),
          [TaskaraAccents.logoTileTop, TaskaraAccents.logoTileBottom],
        ),
    );

    // The highlight. As CSS does, take its radius from the farthest corner.
    final centre = TaskaraMetrics.logoTileHighlightCenter.alongSize(size);
    final farthestCorner = Offset(
      math.max(centre.dx, size.width - centre.dx),
      math.max(centre.dy, size.height - centre.dy),
    ).distance;
    canvas.drawRRect(
      tile,
      Paint()
        ..shader = ui.Gradient.radial(
          centre,
          TaskaraMetrics.logoTileHighlightStop * farthestCorner,
          [
            TaskaraAccents.logoTileHighlight,
            TaskaraAccents.logoTileHighlight.withValues(alpha: 0),
          ],
        ),
    );

    // `inset 0 1px 0`: the part of the tile that a copy of itself, moved down,
    // does not cover.
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRRect(tile),
        Path()
          ..addRRect(
            tile.shift(const Offset(0, TaskaraMetrics.logoTileRimHeight)),
          ),
      ),
      Paint()..color = TaskaraAccents.logoTileRim,
    );
  }

  @override
  bool shouldRepaint(_TilePainter oldDelegate) => oldDelegate.scale != scale;
}
