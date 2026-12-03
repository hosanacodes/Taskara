// The Calendar's task art, drawn from the Day mockup's SVG. Each painter works
// in the SVG's own view box, which is shown at one logical pixel to the unit.

import 'package:flutter/material.dart';

import '../../../models/category.dart';
import '../../../theme/taskara_metrics.dart';
import '../../../theme/taskara_tokens.dart';
import '../task_tiles.dart' show taskaraTileShadows;

/// The five pictures a task's tile can carry.
enum CategoryArtKind { checklist, ring, cards, columns, grid }

/// The picture and colour of a task in [category], which is null when it has
/// none. [fallback] colours a task without a category.
///
/// This is the one place that chooses; it will later read a saved icon.
({CategoryArtKind kind, Color color}) categoryArtFor(
  Category? category, {
  required Color fallback,
}) {
  final kind = switch (category?.name.toLowerCase()) {
    'work' => CategoryArtKind.checklist,
    'health' => CategoryArtKind.ring,
    'personal' => CategoryArtKind.cards,
    'finance' => CategoryArtKind.columns,
    'home' => CategoryArtKind.grid,
    _ => CategoryArtKind.checklist,
  };
  return (kind: kind, color: category?.flutterColor ?? fallback);
}

/// One of the five pictures in [color]. Decoration only.
class CategoryArt extends StatelessWidget {
  const CategoryArt({super.key, required this.kind, required this.color});

  final CategoryArtKind kind;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).extension<TaskaraTokens>()!.ink;

    return ExcludeSemantics(
      child: CustomPaint(
        size: const Size(
          TaskaraMetrics.calendarArtWidth,
          TaskaraMetrics.calendarArtHeight,
        ),
        painter: switch (kind) {
          CategoryArtKind.checklist => _ChecklistPainter(color, ink),
          CategoryArtKind.ring => _RingPainter(color, ink),
          CategoryArtKind.cards => _CardsPainter(color, ink),
          CategoryArtKind.columns => _ColumnsPainter(color, ink),
          CategoryArtKind.grid => _GridPainter(color, ink),
        },
      ),
    );
  }
}

/// The all-day tile: a sun on its way across the sky, over the horizon.
class AllDaySunTile extends StatelessWidget {
  const AllDaySunTile({super.key, required this.color});

  /// The sun's path.
  final Color color;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return ExcludeSemantics(
      child: Container(
        width: TaskaraMetrics.calendarSunTileSize,
        height: TaskaraMetrics.calendarSunTileSize,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: tokens.thumbSolid,
          borderRadius: BorderRadius.circular(
            TaskaraMetrics.calendarSunTileRadius,
          ),
          boxShadow: taskaraTileShadows(tokens),
        ),
        child: CustomPaint(
          size: const Size(
            TaskaraMetrics.calendarSunArtWidth,
            TaskaraMetrics.calendarSunArtHeight,
          ),
          painter: _SunPainter(color, tokens.ink),
        ),
      ),
    );
  }
}

/// Base of the art painters: a colour and the theme's ink.
abstract class _ArtPainter extends CustomPainter {
  const _ArtPainter(this.color, this.ink);

  final Color color;
  final Color ink;

  Paint fill(Color color, [double opacity = 1]) =>
      Paint()..color = color.withValues(alpha: color.a * opacity);

  Paint stroke(Color color, double width, [double opacity = 1]) =>
      fill(color, opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

  void bar(
    Canvas canvas,
    double x,
    double y,
    double width,
    double height,
    double radius,
    Paint paint,
  ) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, width, height),
        Radius.circular(radius),
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(_ArtPainter old) => old.color != color || old.ink != ink;
}

/// A heading and a dot above two listed lines.
class _ChecklistPainter extends _ArtPainter {
  const _ChecklistPainter(super.color, super.ink);

  @override
  void paint(Canvas canvas, Size size) {
    bar(canvas, 1, 3, 16, 4, 2, fill(color));
    canvas
      ..drawCircle(const Offset(31, 5), 2, fill(color, 0.45))
      ..drawCircle(const Offset(3, 15), 2, fill(color));
    bar(canvas, 9, 13.5, 22, 3, 1.5, fill(ink, 0.14));
    canvas.drawCircle(const Offset(3, 24), 2, fill(color));
    bar(canvas, 9, 22.5, 15, 3, 1.5, fill(ink, 0.14));
  }
}

/// A progress ring with a dot in the middle.
class _RingPainter extends _ArtPainter {
  const _RingPainter(super.color, super.ink);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawCircle(const Offset(17, 15), 11, stroke(ink, 4.5, 0.12))
      ..drawPath(
        Path()
          ..moveTo(17, 4)
          ..arcToPoint(
            const Offset(6.5, 18.2),
            radius: const Radius.circular(11),
            largeArc: true,
          ),
        stroke(color, 4.5),
      )
      ..drawCircle(const Offset(17, 15), 3, fill(color, 0.45));
  }
}

/// Three fanned cards, the front one ticked.
class _CardsPainter extends _ArtPainter {
  const _CardsPainter(super.color, super.ink);

  @override
  void paint(Canvas canvas, Size size) {
    // Runs [draw] turned by [degrees] about (x, y), as SVG's rotate does.
    void turned(double degrees, double x, double y, VoidCallback draw) {
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(degrees * 3.1415926535897932 / 180)
        ..translate(-x, -y);
      draw();
      canvas.restore();
    }

    turned(-14, 10, 16, () {
      bar(canvas, 3, 7, 15, 19, 3.5, fill(ink, 0.12));
    });
    turned(-2, 16, 14, () {
      bar(canvas, 9, 5, 15, 19, 3.5, fill(color, 0.45));
    });
    turned(11, 22, 15, () {
      bar(canvas, 15, 6, 15, 19, 3.5, fill(color));
      canvas.drawPath(
        Path()
          ..moveTo(19.5, 15.5)
          ..relativeLineTo(2.6, 2.6)
          ..relativeLineTo(4.6, -5),
        stroke(TaskaraAccents.heroText, 2.2),
      );
    });
  }
}

/// Four rising columns.
class _ColumnsPainter extends _ArtPainter {
  const _ColumnsPainter(super.color, super.ink);

  @override
  void paint(Canvas canvas, Size size) {
    bar(canvas, 2, 18, 6, 9, 2.5, fill(ink, 0.14));
    bar(canvas, 10.5, 13, 6, 14, 2.5, fill(color, 0.45));
    bar(canvas, 19, 8, 6, 19, 2.5, fill(color, 0.7));
    bar(canvas, 27.5, 3, 6, 24, 2.5, fill(color));
  }
}

/// A heading above a grid of days, some of them marked.
class _GridPainter extends _ArtPainter {
  const _GridPainter(super.color, super.ink);

  static const List<double> _columns = [1, 9.5, 18, 26.5];
  static const List<double> _rows = [9, 16.2, 23.4];

  /// The marked days, by (column, row), and their opacity.
  static const Map<(int, int), double> _marked = {
    (2, 0): 0.5,
    (1, 1): 1,
    (3, 2): 0.5,
  };

  @override
  void paint(Canvas canvas, Size size) {
    bar(canvas, 1, 1, 14, 4, 2, fill(color));
    for (final (row, y) in _rows.indexed) {
      for (final (column, x) in _columns.indexed) {
        final marked = _marked[(column, row)];
        final paint = marked == null ? fill(ink, 0.14) : fill(color, marked);
        bar(canvas, x, y, 6, 5, 1.8, paint);
      }
    }
  }
}

class _SunPainter extends _ArtPainter {
  const _SunPainter(super.color, super.ink);

  /// The dotted path's dash and the space after it.
  static const double _dash = 1;
  static const double _space = 5;

  @override
  void paint(Canvas canvas, Size size) {
    // The whole way across, dotted.
    final sky = Path()
      ..moveTo(3, 21)
      ..arcToPoint(const Offset(31, 21), radius: const Radius.circular(14));
    final dots = Path();
    for (final metric in sky.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += _dash + _space) {
        dots.addPath(metric.extractPath(at, at + _dash), Offset.zero);
      }
    }
    canvas
      ..drawPath(dots, stroke(color, 2.4, 0.28))
      // The part already travelled, with the sun at its end.
      ..drawPath(
        Path()
          ..moveTo(3, 21)
          ..arcToPoint(
            const Offset(12.2, 7.8),
            radius: const Radius.circular(14),
          ),
        stroke(color, 2.4),
      )
      ..drawCircle(const Offset(12.2, 7.8), 4.4, fill(TaskaraAccents.amber))
      ..drawLine(const Offset(1, 24), const Offset(33, 24),
          stroke(ink, 2.4, 0.16));
  }
}
