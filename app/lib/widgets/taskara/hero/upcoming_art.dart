import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:taskara/theme/taskara_metrics.dart';
import 'package:taskara/theme/taskara_text.dart';
import 'package:taskara/theme/taskara_tokens.dart';
import 'package:taskara/widgets/taskara/motion/art_player.dart';
import 'package:taskara/widgets/taskara/motion/taskara_motion.dart';

/// One day tile of the Upcoming art.
class UpcomingArtDay {
  const UpcomingArtDay({
    required this.weekday,
    required this.dayNumber,
    required this.urgent,
    required this.other,
  });

  /// Short weekday name, such as "Tue".
  final String weekday;

  /// Day of the month.
  final int dayNumber;

  /// Tasks due that day with high or urgent priority.
  final int urgent;

  /// The rest of the tasks due that day.
  final int other;
}

/// The Upcoming hero art: a tile for each of the next three days with its
/// weekday, day number and a dot for each task due, amber for high or urgent.
///
/// Drawn from the mockup's SVG (view box `0 -3 212 90`), scaled into its box
/// the way SVG does by default: evenly, to fit, centred. The text is part of
/// the art and ignores the system text size.
///
/// Plays when it first becomes the centre item and again when a day changes
/// while it is: the tiles drop in from 10 px above and fade in, one after the
/// other.
class UpcomingArt extends StatefulWidget {
  const UpcomingArt({super.key, required this.days});

  /// Tomorrow first. Only the first three are drawn.
  final List<UpcomingArtDay> days;

  @override
  State<UpcomingArt> createState() => _UpcomingArtState();
}

class _UpcomingArtState extends State<UpcomingArt>
    with SingleTickerProviderStateMixin {
  late final ArtPlayer _player = ArtPlayer(vsync: this, id: 'hero.upcoming');

  List<UpcomingArtDay> get _shown =>
      widget.days.take(_tileLefts.length).toList();

  List<Object?> get _values => [
        for (final d in _shown) (d.weekday, d.dayNumber, d.urgent, d.other),
      ];

  int get _totalMs => _shown.isEmpty
      ? 1
      : TaskaraMetrics.motionTileStep * (_shown.length - 1) +
          TaskaraMetrics.motionPopMs;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _player.update(context, values: _values, totalMs: _totalMs);
  }

  @override
  void didUpdateWidget(UpcomingArt oldWidget) {
    super.didUpdateWidget(oldWidget);
    _player.update(context, values: _values, totalMs: _totalMs);
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    return Semantics(
      label: shown
          .map((d) => '${d.weekday} ${d.dayNumber}: ${d.urgent + d.other}')
          .join(', '),
      child: RepaintBoundary(
        child: CustomPaint(
          size: const Size(
            TaskaraMetrics.heroArtWidth,
            TaskaraMetrics.heroArtHeight,
          ),
          painter: _UpcomingArtPainter(shown, _player.clock),
        ),
      ),
    );
  }
}

// Geometry in view box units, read from the mockup's SVG.
const Rect _viewBox = Rect.fromLTWH(0, -3, 212, 90);

const List<double> _tileLefts = [10, 78, 146];
const double _tileTop = 9;
const double _tileWidth = 56;
const double _tileHeight = 66;
const double _tileRadius = 14;

/// The first tile's border is the highlighted one.
const double _firstTileStroke = 2.2;
const double _tileStroke = 1.2;

const double _weekdayBaseline = 26;
const double _weekdayFontSize = 12;
const double _dayNumberBaseline = 50;
const double _dayNumberFontSize = 22;

const double _dotCentreY = 63;
const double _dotRadius = 3;
const double _dotSpacing = 8;

/// Not a mockup value: five dots still fit well inside a tile.
const int _maxDots = 5;

class _UpcomingArtPainter extends CustomPainter {
  _UpcomingArtPainter(this.days, this.clock) : super(repaint: clock.progress);

  final List<UpcomingArtDay> days;
  final ArtClock clock;

  @override
  void paint(Canvas canvas, Size size) {
    // preserveAspectRatio="xMidYMid meet".
    final scale = math.min(
      size.width / _viewBox.width,
      size.height / _viewBox.height,
    );
    canvas
      ..save()
      ..translate(
        (size.width - _viewBox.width * scale) / 2 - _viewBox.left * scale,
        (size.height - _viewBox.height * scale) / 2 - _viewBox.top * scale,
      )
      ..scale(scale);

    for (final (index, day) in days.indexed) {
      final tile = Rect.fromLTWH(
        _tileLefts[index],
        _tileTop,
        _tileWidth,
        _tileHeight,
      );
      // Each tile drops in from above and fades in, as one piece.
      final drop = TaskaraMotion.step(
        clock.ms,
        TaskaraMetrics.motionTileStep * index,
        TaskaraMetrics.motionPopMs,
      );
      if (drop <= 0) continue;
      canvas.save();
      if (drop < 1) {
        canvas
          ..translate(0, -TaskaraMetrics.motionTileDrop * (1 - drop))
          ..saveLayer(
            tile.inflate(_tileStroke).inflate(2),
            Paint()..color = Color.fromRGBO(0, 0, 0, drop),
          );
      }
      _paintTile(canvas, tile, highlighted: index == 0);
      _paintLabels(canvas, tile, day);
      _paintDots(canvas, tile, day);
      if (drop < 1) canvas.restore();
      canvas.restore();
    }

    canvas.restore();
  }

  void _paintTile(Canvas canvas, Rect tile, {required bool highlighted}) {
    final shape =
        RRect.fromRectAndRadius(tile, const Radius.circular(_tileRadius));
    canvas
      ..drawRRect(shape, Paint()..color = TaskaraAccents.heroSoftFill)
      ..drawRRect(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = highlighted ? _firstTileStroke : _tileStroke
          ..color = highlighted
              ? TaskaraAccents.heroText
              : TaskaraAccents.heroLine,
      );
  }

  void _paintLabels(Canvas canvas, Rect tile, UpcomingArtDay day) {
    _paintText(
      canvas,
      day.weekday,
      Offset(tile.center.dx, _weekdayBaseline),
      fontSize: _weekdayFontSize,
      weight: FontWeight.w700,
      color: TaskaraAccents.heroTextSecondary,
    );
    _paintText(
      canvas,
      '${day.dayNumber}',
      Offset(tile.center.dx, _dayNumberBaseline),
      fontSize: _dayNumberFontSize,
      weight: FontWeight.w800,
      color: TaskaraAccents.heroText,
    );
  }

  /// White dots then amber, centred. Over the limit, amber dots are kept
  /// first, so a busy day still shows its urgent tasks.
  void _paintDots(Canvas canvas, Rect tile, UpcomingArtDay day) {
    final urgent = math.min(day.urgent, _maxDots);
    final other = math.min(day.other, _maxDots - urgent);
    final count = urgent + other;
    final firstX = tile.center.dx - (count - 1) * _dotSpacing / 2;
    for (var i = 0; i < count; i++) {
      canvas.drawCircle(
        Offset(firstX + i * _dotSpacing, _dotCentreY),
        _dotRadius,
        Paint()
          ..color = i < other ? TaskaraAccents.heroText : TaskaraAccents.amber,
      );
    }
  }

  /// Draws [text] centred on [anchor.dx] with its baseline at [anchor.dy],
  /// like SVG `text-anchor="middle"`.
  static void _paintText(
    Canvas canvas,
    String text,
    Offset anchor, {
    required double fontSize,
    required FontWeight weight,
    required Color color,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: TaskaraText.fontFamily,
          fontSize: fontSize,
          fontWeight: weight,
          color: color,
          letterSpacing: 0,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final baseline =
        painter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    painter
      ..paint(
        canvas,
        Offset(anchor.dx - painter.width / 2, anchor.dy - baseline),
      )
      ..dispose();
  }

  @override
  bool shouldRepaint(_UpcomingArtPainter old) {
    if (old.clock.totalMs != clock.totalMs) return true;
    if (old.days.length != days.length) return true;
    for (var i = 0; i < days.length; i++) {
      final a = old.days[i];
      final b = days[i];
      if (a.weekday != b.weekday ||
          a.dayNumber != b.dayNumber ||
          a.urgent != b.urgent ||
          a.other != b.other) {
        return true;
      }
    }
    return false;
  }
}
