// The Search tiles' own art, drawn from the Search mockup's SVG. Each painter
// works in the SVG's 34 x 30 view box, shown at one logical pixel to the unit.

import 'package:flutter/material.dart';

import '../../../theme/taskara_metrics.dart';
import '../../../theme/taskara_tokens.dart';

/// The Pending tile's art: a clock in an amber ring a quarter round.
class PendingArt extends StatelessWidget {
  const PendingArt({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    return _Art(_PendingPainter(tokens.ink));
  }
}

/// The Ongoing tile's art: two indigo progress bars.
class OngoingArt extends StatelessWidget {
  const OngoingArt({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    return _Art(_OngoingPainter(tokens.ink, tokens.indt));
  }
}

/// The Done tile's art: a white tick on a green square.
class DoneArt extends StatelessWidget {
  const DoneArt({super.key});

  @override
  Widget build(BuildContext context) => const _Art(_DonePainter());
}

/// The All tasks tile's art: three stacked bars.
class AllTasksArt extends StatelessWidget {
  const AllTasksArt({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    return _Art(_AllTasksPainter(tokens.ink, tokens.indt));
  }
}

/// The Events tile's art: a calendar page with two marks on it.
class EventsArt extends StatelessWidget {
  const EventsArt({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    return _Art(_EventsPainter(tokens.indt));
  }
}

/// The No category tile's art: a bar over two bulleted lines, all faint.
///
/// The drawing of [SheetArtTile.empty], which keeps its painter to itself.
class NoCategoryArt extends StatelessWidget {
  const NoCategoryArt({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    return _Art(_NoCategoryPainter(tokens.ink));
  }
}

/// The art for a search that found nothing: a magnifier with a faint dash in
/// its glass.
class NoResultsArt extends StatelessWidget {
  const NoResultsArt({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    return ExcludeSemantics(
      child: CustomPaint(
        size: const Size.square(TaskaraMetrics.searchEmptyIconSize),
        painter: _NoResultsPainter(tokens.ink, tokens.indt),
      ),
    );
  }
}

/// A painter in the art's box. Decoration only, so screen readers skip it.
class _Art extends StatelessWidget {
  const _Art(this.painter);

  final CustomPainter painter;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: const Size(
          TaskaraMetrics.calendarArtWidth,
          TaskaraMetrics.calendarArtHeight,
        ),
        painter: painter,
      ),
    );
  }
}

Paint _fill(Color color, [double opacity = 1]) =>
    Paint()..color = color.withValues(alpha: color.a * opacity);

Paint _stroke(Color color, double width, [double opacity = 1]) =>
    _fill(color, opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

/// A rounded bar, as an SVG `rect` with `rx`.
void _bar(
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

class _PendingPainter extends CustomPainter {
  const _PendingPainter(this.ink);

  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    const amber = TaskaraAccents.tileAmber;

    canvas
      ..drawCircle(const Offset(17, 15), 11, _stroke(ink, 4.5, 0.12))
      ..drawPath(
        Path()
          ..moveTo(17, 4)
          ..arcToPoint(const Offset(28, 15), radius: const Radius.circular(11)),
        _stroke(amber, 4.5),
      )
      ..drawPath(
        Path()
          ..moveTo(17, 9.5)
          ..lineTo(17, 15)
          ..relativeLineTo(3.6, 2.4),
        _stroke(amber, 2.6),
      );
  }

  @override
  bool shouldRepaint(_PendingPainter old) => old.ink != ink;
}

class _OngoingPainter extends CustomPainter {
  const _OngoingPainter(this.ink, this.indigo);

  final Color ink;
  final Color indigo;

  @override
  void paint(Canvas canvas, Size size) {
    _bar(canvas, 2, 5, 30, 6, 3, _fill(ink, 0.12));
    _bar(canvas, 2, 5, 21, 6, 3, _fill(indigo));
    _bar(canvas, 2, 19, 30, 6, 3, _fill(ink, 0.12));
    _bar(canvas, 2, 19, 11, 6, 3, _fill(indigo, 0.5));
  }

  @override
  bool shouldRepaint(_OngoingPainter old) =>
      old.ink != ink || old.indigo != indigo;
}

class _DonePainter extends CustomPainter {
  const _DonePainter();

  @override
  void paint(Canvas canvas, Size size) {
    _bar(canvas, 5, 3, 24, 24, 8, _fill(TaskaraAccents.green));
    canvas.drawPath(
      Path()
        ..moveTo(11.5, 15.5)
        ..relativeLineTo(4, 4)
        ..relativeLineTo(7.5, -8.5),
      _stroke(TaskaraAccents.heroText, 3),
    );
  }

  @override
  bool shouldRepaint(_DonePainter old) => false;
}

class _AllTasksPainter extends CustomPainter {
  const _AllTasksPainter(this.ink, this.indigo);

  final Color ink;
  final Color indigo;

  @override
  void paint(Canvas canvas, Size size) {
    _bar(canvas, 2, 4, 30, 5, 2.5, _fill(indigo));
    _bar(canvas, 2, 12.5, 30, 5, 2.5, _fill(indigo, 0.45));
    _bar(canvas, 2, 21, 20, 5, 2.5, _fill(ink, 0.14));
  }

  @override
  bool shouldRepaint(_AllTasksPainter old) =>
      old.ink != ink || old.indigo != indigo;
}

class _EventsPainter extends CustomPainter {
  const _EventsPainter(this.indigo);

  final Color indigo;

  @override
  void paint(Canvas canvas, Size size) {
    _bar(canvas, 3, 3, 28, 24, 7, _fill(indigo, 0.16));
    _bar(canvas, 3, 3, 28, 8, 4, _fill(indigo));
    _bar(canvas, 8, 15, 11, 7, 3, _fill(indigo));
    _bar(canvas, 22, 15, 5, 7, 2.5, _fill(indigo, 0.4));
  }

  @override
  bool shouldRepaint(_EventsPainter old) => old.indigo != indigo;
}

class _NoCategoryPainter extends CustomPainter {
  const _NoCategoryPainter(this.ink);

  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final strong = _fill(ink, TaskaraMetrics.taskFormArtStrongOpacity);
    final faint = _fill(ink, TaskaraMetrics.taskFormArtFaintOpacity);

    _bar(canvas, 1, 3, 16, 4, 2, strong);
    canvas.drawCircle(const Offset(3, 15), 2, strong);
    _bar(canvas, 9, 13.5, 22, 3, 1.5, faint);
    canvas.drawCircle(const Offset(3, 24), 2, strong);
    _bar(canvas, 9, 22.5, 15, 3, 1.5, faint);
  }

  @override
  bool shouldRepaint(_NoCategoryPainter old) => old.ink != ink;
}

/// The mockup's SVG, in its 64 x 64 view box.
class _NoResultsPainter extends CustomPainter {
  const _NoResultsPainter(this.ink, this.indigo);

  final Color ink;
  final Color indigo;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawCircle(const Offset(28, 28), 17, _stroke(indigo, 6))
      ..drawLine(
        const Offset(41, 41),
        const Offset(54, 54),
        _stroke(indigo, 7),
      )
      ..drawLine(
        const Offset(20, 28),
        const Offset(36, 28),
        _stroke(ink, 5, 0.16),
      );
  }

  @override
  bool shouldRepaint(_NoResultsPainter old) =>
      old.ink != ink || old.indigo != indigo;
}
