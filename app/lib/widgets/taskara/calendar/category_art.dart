// The Calendar's task art, drawn from the Day mockup's SVG. Each painter works
// in the SVG's own view box, which is shown at one logical pixel to the unit.

import 'package:flutter/material.dart';

import '../../../models/category.dart';
import '../../../theme/taskara_metrics.dart';
import '../../../theme/taskara_tokens.dart';
import '../task_tiles.dart' show taskaraTileShadows;

/// The pictures a task's tile can carry, in the order a picker shows them.
/// Each one's name is the icon id saved on a category.
enum CategoryArtKind {
  checklist,
  ring,
  cards,
  columns,
  grid,
  book,
  bag,
  trip,
  people,
  heart,
  idea,
  fitness,
}

/// The picture and colour of a task in [category], which is null when it has
/// none. [fallback] colours a task without a category.
///
/// This is the one place that chooses: by the category's saved icon, and for
/// a category without one, or with one this build does not know, by its name.
({CategoryArtKind kind, Color color}) categoryArtFor(
  Category? category, {
  required Color fallback,
}) {
  final kind = CategoryArtKind.values.asNameMap()[category?.icon] ??
      switch (category?.name.toLowerCase()) {
        'work' => CategoryArtKind.checklist,
        'health' => CategoryArtKind.ring,
        'personal' => CategoryArtKind.cards,
        'finance' => CategoryArtKind.columns,
        'home' => CategoryArtKind.grid,
        _ => CategoryArtKind.checklist,
      };
  return (kind: kind, color: category?.flutterColor ?? fallback);
}

/// The picture and colour of an event in [category]: a task's, but grey
/// without a category.
({CategoryArtKind kind, Color color}) eventArtFor(
  Category? category,
  TaskaraTokens tokens,
) =>
    categoryArtFor(category, fallback: tokens.mut2);

/// An event's tile or chip: filled with a soft tint of [color], and bordered
/// with it.
BoxDecoration eventTint(
  TaskaraTokens tokens,
  Color color, {
  required double radius,
}) {
  return BoxDecoration(
    // Opaque, so the Day view's line stays behind it.
    color: Color.alphaBlend(
      color.withValues(alpha: TaskaraMetrics.sheetTileTintOpacity),
      tokens.thumbSolid,
    ),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: color.withValues(alpha: TaskaraMetrics.sheetTileTintBorderOpacity),
      width: TaskaraMetrics.buttonBorderWidth,
    ),
  );
}

/// One of the pictures in [color]. Decoration only.
class CategoryArt extends StatelessWidget {
  const CategoryArt({
    super.key,
    required this.kind,
    required this.color,
    this.ink,
  });

  final CategoryArtKind kind;
  final Color color;

  /// The colour of the picture's quiet parts. The theme's ink when null; a
  /// surface that does not follow the theme gives its own.
  final Color? ink;

  @override
  Widget build(BuildContext context) {
    final ink =
        this.ink ?? Theme.of(context).extension<TaskaraTokens>()!.ink;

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
          CategoryArtKind.book => _BookPainter(color, ink),
          CategoryArtKind.bag => _BagPainter(color, ink),
          CategoryArtKind.trip => _TripPainter(color, ink),
          CategoryArtKind.people => _PeoplePainter(color, ink),
          CategoryArtKind.heart => _HeartPainter(color, ink),
          CategoryArtKind.idea => _IdeaPainter(color, ink),
          CategoryArtKind.fitness => _FitnessPainter(color, ink),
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

/// An open book, the right page lined.
class _BookPainter extends _ArtPainter {
  const _BookPainter(super.color, super.ink);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawPath(
        Path()
          ..moveTo(17, 7.5)
          ..cubicTo(13, 4.6, 7.5, 4.3, 3, 5.6)
          ..relativeLineTo(0, 18.6)
          ..relativeCubicTo(4.5, -1.3, 10, -1, 14, 1.9)
          ..close(),
        fill(color, 0.45),
      )
      ..drawPath(
        Path()
          ..moveTo(17, 7.5)
          ..relativeCubicTo(4, -2.9, 9.5, -3.2, 14, -1.9)
          ..relativeLineTo(0, 18.6)
          ..relativeCubicTo(-4.5, -1.3, -10, -1, -14, 1.9)
          ..close(),
        fill(color),
      )
      ..drawPath(
        Path()
          ..moveTo(21, 12)
          ..relativeCubicTo(2, -0.9, 4.2, -1.1, 6.5, -0.8)
          ..moveTo(21, 17)
          ..relativeCubicTo(2, -0.9, 4.2, -1.1, 6.5, -0.8),
        stroke(TaskaraAccents.heroText, 2),
      );
  }
}

/// A shopping bag with its handle.
class _BagPainter extends _ArtPainter {
  const _BagPainter(super.color, super.ink);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..moveTo(11.5, 11)
        ..lineTo(11.5, 9)
        ..relativeArcToPoint(
          const Offset(11, 0),
          radius: const Radius.circular(5.5),
        )
        ..relativeLineTo(0, 2),
      stroke(ink, 2.6, 0.28),
    );
    bar(canvas, 5, 10.5, 24, 17, 5, fill(color));
    bar(canvas, 5, 10.5, 24, 6, 3, fill(TaskaraAccents.heroText, 0.28));
    canvas
      ..drawCircle(const Offset(12, 16), 1.7, fill(TaskaraAccents.heroText))
      ..drawCircle(const Offset(22, 16), 1.7, fill(TaskaraAccents.heroText));
  }
}

/// A dotted way from a start to a map pin.
class _TripPainter extends _ArtPainter {
  const _TripPainter(super.color, super.ink);

  /// From one dot of the way to the next.
  static const double _step = 4.7;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(const Offset(6, 24), 3, fill(ink, 0.2));

    final way = Path()
      ..moveTo(9.5, 23.5)
      ..relativeCubicTo(5, 0, 3.5, -7, 8, -7)
      ..relativeCubicTo(2.4, 0, 3.4, 1.2, 4.4, 2.6);
    final dot = fill(color, 0.5);
    for (final metric in way.computeMetrics()) {
      for (var at = 0.0; at <= metric.length; at += _step) {
        final point = metric.getTangentForOffset(at)?.position;
        if (point != null) canvas.drawCircle(point, 1.2, dot);
      }
    }

    canvas
      ..drawPath(
        Path()
          ..moveTo(24.5, 3)
          ..relativeArcToPoint(
            const Offset(-6.5, 6.5),
            radius: const Radius.circular(6.5),
            clockwise: false,
          )
          ..relativeCubicTo(0, 4.6, 6.5, 11, 6.5, 11)
          ..relativeCubicTo(0, 0, 6.5, -6.4, 6.5, -11)
          ..arcToPoint(
            const Offset(24.5, 3),
            radius: const Radius.circular(6.5),
            clockwise: false,
          )
          ..close(),
        fill(color),
      )
      ..drawCircle(const Offset(24.5, 9.5), 2.4, fill(TaskaraAccents.heroText));
  }
}

/// Two people, one behind the other.
class _PeoplePainter extends _ArtPainter {
  const _PeoplePainter(super.color, super.ink);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawCircle(const Offset(23.5, 9.5), 4.2, fill(color, 0.45))
      ..drawPath(
        Path()
          ..moveTo(15.5, 26)
          ..relativeCubicTo(0, -4.8, 3.4, -8, 8, -8)
          ..relativeCubicTo(4.6, 0, 8, 3.2, 8, 8)
          ..close(),
        fill(color, 0.45),
      )
      ..drawCircle(const Offset(11.5, 10), 5, fill(color))
      ..drawPath(
        Path()
          ..moveTo(2, 27)
          ..relativeCubicTo(0, -5.4, 4, -9, 9.5, -9)
          ..relativeCubicTo(5.5, 0, 9.5, 3.6, 9.5, 9)
          ..close(),
        fill(color),
      );
  }
}

/// A heart with a highlight.
class _HeartPainter extends _ArtPainter {
  const _HeartPainter(super.color, super.ink);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawPath(
        Path()
          ..moveTo(17, 27)
          ..cubicTo(17, 27, 4, 19.5, 4, 11.2)
          ..cubicTo(4, 7.2, 7, 4.5, 10.4, 4.5)
          ..relativeCubicTo(2.7, 0, 5, 1.5, 6.6, 4)
          ..relativeCubicTo(1.6, -2.5, 3.9, -4, 6.6, -4)
          ..cubicTo(27, 4.5, 30, 7.2, 30, 11.2)
          ..cubicTo(30, 19.5, 17, 27, 17, 27)
          ..close(),
        fill(color),
      )
      ..drawPath(
        Path()
          ..moveTo(9.5, 11.5)
          ..relativeCubicTo(0, -1.7, 1.2, -3, 2.8, -3),
        stroke(TaskaraAccents.heroText, 2.2, 0.8),
      );
  }
}

/// A lit bulb.
class _IdeaPainter extends _ArtPainter {
  const _IdeaPainter(super.color, super.ink);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawPath(
        Path()
          ..moveTo(17, 1.5)
          ..relativeLineTo(0, 2)
          ..moveTo(5.5, 6)
          ..relativeLineTo(1.5, 1.5)
          ..moveTo(28.5, 6)
          ..lineTo(27, 7.5),
        stroke(color, 2.3, 0.5),
      )
      ..drawPath(
        Path()
          ..moveTo(17, 6.5)
          ..relativeArcToPoint(
            const Offset(-4.8, 14.4),
            radius: const Radius.circular(8),
            clockwise: false,
          )
          ..relativeCubicTo(0.9, 0.7, 1.3, 1.5, 1.3, 2.6)
          ..relativeLineTo(7, 0)
          ..relativeCubicTo(0, -1.1, 0.4, -1.9, 1.3, -2.6)
          ..arcToPoint(
            const Offset(17, 6.5),
            radius: const Radius.circular(8),
            clockwise: false,
          )
          ..close(),
        fill(color),
      );
    bar(canvas, 13.5, 25, 7, 3.2, 1.6, fill(ink, 0.22));
  }
}

/// A dumbbell.
class _FitnessPainter extends _ArtPainter {
  const _FitnessPainter(super.color, super.ink);

  @override
  void paint(Canvas canvas, Size size) {
    bar(canvas, 8, 13.3, 18, 3.4, 1.7, fill(ink, 0.2));
    bar(canvas, 1, 10, 4.5, 10, 2.2, fill(color, 0.45));
    bar(canvas, 6, 6, 6, 18, 3, fill(color));
    bar(canvas, 22, 6, 6, 18, 3, fill(color));
    bar(canvas, 28.5, 10, 4.5, 10, 2.2, fill(color, 0.45));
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
