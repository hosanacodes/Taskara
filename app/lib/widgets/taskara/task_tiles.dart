import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals, setEquals;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_tokens.dart';
import 'taskara_shadow.dart';

/// The tile shadow of the current theme (none in dark), drawn as CSS draws it.
List<BoxShadow> taskaraTileShadows(TaskaraTokens tokens) {
  return [
    for (final shadow in tokens.tileShadow)
      taskaraShadow(
        x: shadow.offset.dx,
        y: shadow.offset.dy,
        blur: shadow.blurRadius, // tokens hold the CSS blur value
        color: shadow.color,
      ),
  ];
}

/// A calendar page with a few marked days, for overdue rows. The amber
/// variant is for rows that are still to come, the done one for finished tasks.
class CalendarTile extends StatelessWidget {
  const CalendarTile({super.key, this.alternate = false, this.amber = false})
      : doneDay = null;

  /// One green day and no other: the [day]th of the 15, counted from 0.
  const CalendarTile.done({super.key, required int day})
      : doneDay = day,
        alternate = false,
        amber = false;

  /// Uses the second arrangement of marked days. The mockup switches between
  /// the two from one row to the next.
  final bool alternate;

  /// Marks the day amber instead of coral.
  final bool amber;

  /// The green day of a finished task's tile, or null.
  final int? doneDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<TaskaraTokens>()!;
    final isDark = theme.brightness == Brightness.dark;
    final doneDay = this.doneDay;

    return _Tile(
      child: CustomPaint(
        painter: _CalendarPainter(
          header: tokens.indt,
          // White on the light header, the dark page colour on the dark one. The
          // done tile's mockup has white on both.
          ring: isDark && doneDay == null
              ? tokens.pageTop.withValues(alpha: 0.55)
              : TaskaraAccents.heroText.withValues(alpha: 0.92),
          day: tokens.ink.withValues(alpha: 0.14),
          accentDay: tokens.indt.withValues(alpha: 0.45),
          markedDay: doneDay != null
              ? TaskaraAccents.green
              : amber
                  ? TaskaraAccents.tileAmber
                  : TaskaraAccents.coralDot,
          marked: doneDay ?? (alternate ? 6 : 3),
          accented: doneDay != null
              ? const {}
              : alternate
                  ? const {3, 10}
                  : const {6, 13},
        ),
      ),
    );
  }
}

/// A small list with coloured tags, for today's rows.
class ListTileArt extends StatelessWidget {
  const ListTileArt({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return _Tile(
      child: CustomPaint(
        painter: _ListPainter(
          accent: tokens.indt,
          // Heading dot, then one line and one tag colour per item.
          headingDot: TaskaraAccents.tileAmber,
          lines: [
            tokens.indt.withValues(alpha: 0.35),
            tokens.ink.withValues(alpha: 0.14),
            tokens.ink.withValues(alpha: 0.14),
          ],
          tags: [
            TaskaraAccents.tileAmber,
            TaskaraAccents.green,
            tokens.indt.withValues(alpha: 0.6),
          ],
        ),
      ),
    );
  }
}

/// Two arrows going round a dot, for repeating tasks.
class LoopTile extends StatelessWidget {
  const LoopTile({super.key});

  static const double _artSize = 32;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return _Tile(
      child: Center(
        child: SvgPicture.string(
          _loopArt(dot: TaskaraAccents.tileAmber),
          width: _artSize,
          height: _artSize,
          theme: SvgTheme(currentColor: tokens.indt),
        ),
      ),
    );
  }
}

/// The loop shapes from the mockup. The arrows take the SVG theme's current
/// colour.
String _loopArt({required Color dot}) {
  final rgb = (dot.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0');

  return '<svg viewBox="0 0 32 32" fill="none" stroke-linecap="round" '
      'stroke-linejoin="round">'
      '<path d="M7 14a9 9 0 0 1 15.5-4.5L25 12" stroke="currentColor" '
      'stroke-width="2.6"/>'
      '<path d="M25 6v6h-6" stroke="currentColor" stroke-width="2.6"/>'
      '<path d="M25 18a9 9 0 0 1-15.5 4.5L7 20" stroke="currentColor" '
      'stroke-width="2.6" opacity="0.4"/>'
      '<path d="M7 26v-6h6" stroke="currentColor" stroke-width="2.6" '
      'opacity="0.4"/>'
      '<circle cx="16" cy="16" r="3" fill="#$rgb"/>'
      '</svg>';
}

/// The square behind the art: thumb fill, rounded corners and the tile shadow.
/// The art is decoration only, so screen readers skip it.
class _Tile extends StatelessWidget {
  const _Tile({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return ExcludeSemantics(
      child: Container(
        width: TaskaraMetrics.rowTileSize,
        height: TaskaraMetrics.rowTileSize,
        decoration: BoxDecoration(
          color: tokens.thumb,
          borderRadius: BorderRadius.circular(TaskaraMetrics.radiusRowTile),
          boxShadow: taskaraTileShadows(tokens),
        ),
        child: child,
      ),
    );
  }
}

/// A header bar with two rings above a grid of days.
class _CalendarPainter extends CustomPainter {
  const _CalendarPainter({
    required this.header,
    required this.ring,
    required this.day,
    required this.accentDay,
    required this.markedDay,
    required this.marked,
    required this.accented,
  });

  static const double _headerHeight = 14;
  static const double _ringSize = 4;
  static const double _ringGap = 16;

  static const int _columns = 5;
  static const int _rows = 3;
  static const double _daySize = 5;
  static const double _dayGap = 3;
  static const double _dayRadius = 1.5;

  final Color header;
  final Color ring;
  final Color day;
  final Color accentDay;
  final Color markedDay;

  /// The days in [markedDay] and in [accentDay], numbered left to right, top to
  /// bottom.
  final int marked;
  final Set<int> accented;

  @override
  void paint(Canvas canvas, Size size) {
    // The header is the top of the tile's own rounded shape.
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width, _headerHeight));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset.zero & size,
        const Radius.circular(TaskaraMetrics.radiusRowTile),
      ),
      Paint()..color = header,
    );
    canvas.restore();

    for (final side in const [-1, 1]) {
      canvas.drawCircle(
        Offset(
          size.width / 2 + side * (_ringGap + _ringSize) / 2,
          _headerHeight / 2,
        ),
        _ringSize / 2,
        Paint()..color = ring,
      );
    }

    const step = _daySize + _dayGap;
    const gridWidth = _columns * step - _dayGap;
    const gridHeight = _rows * step - _dayGap;
    final left = (size.width - gridWidth) / 2;
    final top = _headerHeight + (size.height - _headerHeight - gridHeight) / 2;

    for (var i = 0; i < _columns * _rows; i++) {
      final color = i == marked
          ? markedDay
          : accented.contains(i)
              ? accentDay
              : day;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            left + (i % _columns) * step,
            top + (i ~/ _columns) * step,
            _daySize,
            _daySize,
          ),
          const Radius.circular(_dayRadius),
        ),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_CalendarPainter oldDelegate) {
    return oldDelegate.header != header ||
        oldDelegate.ring != ring ||
        oldDelegate.day != day ||
        oldDelegate.accentDay != accentDay ||
        oldDelegate.markedDay != markedDay ||
        oldDelegate.marked != marked ||
        !setEquals(oldDelegate.accented, accented);
  }
}

/// A heading bar and dot above three items, each a bullet, a line and a tag.
class _ListPainter extends CustomPainter {
  const _ListPainter({
    required this.accent,
    required this.headingDot,
    required this.lines,
    required this.tags,
  });

  static const double _side = 9;
  static const double _radius = 2;
  static const double _gap = 4;
  static const double _bulletSize = 4;
  static const double _lineHeight = 3;
  static const double _tagWidth = 13;
  static const double _tagHeight = 6;

  static const double _headingTop = 7;
  static const double _headingWidth = 16;
  static const List<double> _itemTops = [17, 28, 39];
  static const List<double> _lineWidths = [13, 9, 14];

  /// Heading bar and bullets.
  final Color accent;
  final Color headingDot;
  final List<Color> lines;
  final List<Color> tags;

  @override
  void paint(Canvas canvas, Size size) {
    final right = size.width - _side;

    void bar(double x, double y, double width, double height, Color color) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, width, height),
          const Radius.circular(_radius),
        ),
        Paint()..color = color,
      );
    }

    bar(_side, _headingTop, _headingWidth, _bulletSize, accent);
    bar(right - _bulletSize, _headingTop, _bulletSize, _bulletSize, headingDot);

    for (var i = 0; i < _itemTops.length; i++) {
      // The mockup's flex row narrows all three shapes, in proportion, when
      // they are wider than the tile has room for.
      final room = right - _side - 2 * _gap;
      final scale = math.min(
        1.0,
        room / (_bulletSize + _lineWidths[i] + _tagWidth),
      );
      final bulletWidth = _bulletSize * scale;
      final middle = _itemTops[i] + _tagHeight / 2;

      bar(_side, middle - _bulletSize / 2, bulletWidth, _bulletSize, accent);
      bar(
        _side + bulletWidth + _gap,
        middle - _lineHeight / 2,
        _lineWidths[i] * scale,
        _lineHeight,
        lines[i],
      );
      bar(
        right - _tagWidth * scale,
        _itemTops[i],
        _tagWidth * scale,
        _tagHeight,
        tags[i],
      );
    }
  }

  @override
  bool shouldRepaint(_ListPainter oldDelegate) {
    return oldDelegate.accent != accent ||
        oldDelegate.headingDot != headingDot ||
        !listEquals(oldDelegate.lines, lines) ||
        !listEquals(oldDelegate.tags, tags);
  }
}
