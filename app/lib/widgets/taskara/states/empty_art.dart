import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart' show Curves, Theme;
import 'package:flutter/widgets.dart';

import 'package:taskara/theme/taskara_metrics.dart';
import 'package:taskara/theme/taskara_tokens.dart';
import 'package:taskara/widgets/taskara/motion/art_player.dart';
import 'package:taskara/widgets/taskara/motion/taskara_motion.dart';

/// What the front card of [EmptyArt] shows.
enum EmptyArtKind {
  /// Three blank tasks: there is no task at all.
  blankTasks,

  /// A calendar page with no day marked: nothing is planned.
  calendar,

  /// Three ticked tasks: today's are done, and nothing is coming.
  doneTasks,
}

/// The empty-state art: a card, as [kind] says, fanned over two others, an
/// amber plus badge and a few small dots.
///
/// Drawn from the mockups' SVG (view box `0 0 300 150`, shown 260 x 130), so
/// every unit is scaled by 260 / 300. The parts are painted by separate
/// steps (ground, dots, back cards, front card, its content, badge). Decoration
/// only: screen readers skip it.
///
/// The back cards fan out and the badge pops once. Then only the small dots
/// (drifting, growing and fading, each at its own pace) and the badge (a slow
/// pulse) keep moving, until the empty state goes away. With animations
/// removed it rests, with no loops.
class EmptyArt extends StatefulWidget {
  const EmptyArt({super.key, this.kind = EmptyArtKind.blankTasks});

  final EmptyArtKind kind;

  @override
  State<EmptyArt> createState() => _EmptyArtState();
}

class _EmptyArtState extends State<EmptyArt> with TickerProviderStateMixin {
  late final ArtPlayer _player =
      ArtPlayer(vsync: this, id: _sceneId(widget.kind));

  static String _sceneId(EmptyArtKind kind) => switch (kind) {
        EmptyArtKind.blankTasks => 'scene.empty.art',
        EmptyArtKind.calendar => 'scene.clear.art',
        EmptyArtKind.doneTasks => 'scene.clearDone.art',
      };

  /// Runs for a day, long enough that nobody sees it end. The loops read time
  /// off it.
  static const Duration _loopLength = Duration(hours: 24);
  late final AnimationController _loop =
      AnimationController(vsync: this, duration: _loopLength);

  static const int _totalMs =
      TaskaraMetrics.motionEmptyBadgeDelay + TaskaraMetrics.motionPopMs;

  bool _looping = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _player.update(context, values: const [true], totalMs: _totalMs);

    _looping = !MediaQuery.disableAnimationsOf(context);
    if (_looping) {
      if (!_loop.isAnimating) _loop.forward();
    } else {
      _loop.stop();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          size: const Size(
            TaskaraMetrics.emptyArtWidth,
            TaskaraMetrics.emptyArtHeight,
          ),
          painter: _EmptyArtPainter(
            kind: widget.kind,
            // The calendar and ticked cards' mockups keep it as it is in dark.
            badgeRing: widget.kind == EmptyArtKind.blankTasks
                ? tokens.emptyBadgeRing
                : TaskaraAccents.calendarEmptyBadgeRing,
            clock: _player.clock,
            loop: _looping ? _loop : null,
            loopMs: _loopLength.inMilliseconds,
            // The pulse follows the pop, unless the pop is not played.
            pulseFromMs: _player.playedEntrance ? _totalMs : 0,
          ),
        ),
      ),
    );
  }
}

// Geometry in view box units, read from the mockup's SVG.
const Size _viewBox = Size(300, 150);

/// Both back cards turn about this point.
const Offset _fanPivot = Offset(150, 150);

const Rect _groundShadow = Rect.fromLTWH(150 - 92, 142 - 7, 184, 14);
const double _groundOpacity = 0.22;

const Rect _leftCard = Rect.fromLTWH(80, 26, 84, 108);
const Rect _rightCard = Rect.fromLTWH(136, 26, 84, 108);
const double _backCardRadius = 16;
const double _leftCardOpacity = 0.20;
const double _rightCardOpacity = 0.34;

const Rect _frontCard = Rect.fromLTWH(105, 16, 90, 118);
const double _frontCardRadius = 17;

/// `feDropShadow dy=10 stdDeviation=9 flood-opacity=0.35`.
const double _frontShadowDy = 10;
const double _frontShadowSigma = 9;
const double _frontShadowOpacity = 0.35;

const List<double> _taskYs = [44, 75, 106];
const double _ringX = 124;
const double _ringRadius = 7.5;
const double _ringStroke = 2.4;
const double _ringDash = 3.2;

const double _lineLeft = 140;
const double _lineHeight = 8;
const List<double> _lineWidths = [40, 30, 36];

const double _tickDiscRadius = 8.5;
const double _tickStroke = 2.6;

const double _calendarBandHeight = 30;
const List<Offset> _calendarRings = [Offset(134, 31), Offset(166, 31)];
const double _calendarRingRadius = 3.4;

/// The first of the four by four days, and from one to the next.
const Offset _calendarDays = Offset(120, 57);
const Offset _calendarDayStep = Offset(16, 17);
const double _calendarDaySize = 12;
const double _calendarDayRadius = 3.5;

const Offset _badgeCentre = Offset(194, 22);
const double _badgeRingRadius = 21;
const double _badgeRadius = 17;
const double _plusHalf = 8;
const double _plusStroke = 3;

/// The four small dots: centre, radius, colour and the opacity they rest at
/// when nothing moves.
const List<(Offset, double, Color, double)> _dots = [
  (Offset(52, 40), 3, TaskaraAccents.heroText, 0.5),
  (Offset(252, 96), 4, TaskaraAccents.heroText, 0.35),
  (Offset(238, 26), 2.5, TaskaraAccents.amber, 1),
  (Offset(64, 106), 2.5, TaskaraAccents.mint, 1),
];

class _EmptyArtPainter extends CustomPainter {
  _EmptyArtPainter({
    required this.kind,
    required this.badgeRing,
    required this.clock,
    required this.loop,
    required this.loopMs,
    required this.pulseFromMs,
  }) : super(
          repaint: Listenable.merge([clock.progress, if (loop != null) loop]),
        );

  final EmptyArtKind kind;
  final Color badgeRing;
  final ArtClock clock;

  /// The loop clock, or null when animations are removed.
  final Animation<double>? loop;

  /// What a full run of [loop] is worth, in milliseconds.
  final int loopMs;

  /// When the badge starts to pulse, on the entrance clock.
  final int pulseFromMs;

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
        (size.width - _viewBox.width * scale) / 2,
        (size.height - _viewBox.height * scale) / 2,
      )
      ..scale(scale);

    final ms = clock.ms;
    final looped = loop == null ? null : loop!.value * loopMs;
    _paintGround(canvas);
    _paintDots(canvas, looped);
    _paintBackCards(canvas, ms);
    _paintFrontCard(canvas);
    switch (kind) {
      case EmptyArtKind.blankTasks:
      case EmptyArtKind.doneTasks:
        _paintTasks(canvas);
      case EmptyArtKind.calendar:
        _paintCalendar(canvas);
    }
    _paintBadge(canvas, ms, looped);

    canvas.restore();
  }

  void _paintGround(Canvas canvas) {
    canvas.drawOval(
      _groundShadow,
      Paint()
        ..color = TaskaraAccents.emptyShadow.withValues(alpha: _groundOpacity),
    );
  }

  /// Each dot drifts up eight units, grows from 0.7 to 1.15 and fades from 0.25
  /// to full, then back, on its own period and part-way through it.
  void _paintDots(Canvas canvas, double? looped) {
    for (final (index, (centre, radius, color, rest)) in _dots.indexed) {
      if (looped == null) {
        canvas.drawCircle(
          centre,
          radius,
          Paint()..color = color.withValues(alpha: color.a * rest),
        );
        continue;
      }
      final period = TaskaraMetrics.motionDotMs[index];
      final cycle = (looped + TaskaraMetrics.motionDotOffsetMs[index]) /
          period %
          2;
      final e = Curves.easeInOut.transform(cycle <= 1 ? cycle : 2 - cycle);
      canvas.drawCircle(
        centre +
            Offset(
              0,
              _lerp(
                TaskaraMetrics.motionDotDriftFrom,
                TaskaraMetrics.motionDotDriftTo,
                e,
              ),
            ),
        radius *
            _lerp(
              TaskaraMetrics.motionDotScaleFrom,
              TaskaraMetrics.motionDotScaleTo,
              e,
            ),
        Paint()
          ..color = color.withValues(
            alpha: _lerp(TaskaraMetrics.motionDotOpacityFrom, 1, e),
          ),
      );
    }
  }

  /// The back cards fan out from behind the front card to plus and minus 16
  /// degrees.
  void _paintBackCards(Canvas canvas, double ms) {
    final fan = TaskaraMotion.step(
          ms,
          TaskaraMetrics.motionFanDelay,
          TaskaraMetrics.motionUpMs,
        ) *
        TaskaraMetrics.motionFanDegrees *
        math.pi /
        180;

    void card(Rect rect, double angle, double opacity) {
      canvas
        ..save()
        ..translate(_fanPivot.dx, _fanPivot.dy)
        ..rotate(angle)
        ..translate(-_fanPivot.dx, -_fanPivot.dy)
        ..drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(_backCardRadius)),
          Paint()..color = TaskaraAccents.heroText.withValues(alpha: opacity),
        )
        ..restore();
    }

    card(_leftCard, -fan, _leftCardOpacity);
    card(_rightCard, fan, _rightCardOpacity);
  }

  void _paintFrontCard(Canvas canvas) {
    final shape = RRect.fromRectAndRadius(
      _frontCard,
      const Radius.circular(_frontCardRadius),
    );
    canvas
      ..drawRRect(
        shape.shift(const Offset(0, _frontShadowDy)),
        Paint()
          ..color =
              TaskaraAccents.emptyShadow.withValues(alpha: _frontShadowOpacity)
          ..maskFilter = const MaskFilter.blur(
            BlurStyle.normal,
            _frontShadowSigma,
          ),
      )
      ..drawRRect(shape, Paint()..color = TaskaraAccents.heroText);
  }

  /// An indigo band with two rings over sixteen pale days.
  void _paintCalendar(Canvas canvas) {
    canvas
      ..save()
      ..clipRRect(
        RRect.fromRectAndRadius(
          _frontCard,
          const Radius.circular(_frontCardRadius),
        ),
      )
      ..drawRect(
        _frontCard.topLeft & Size(_frontCard.width, _calendarBandHeight),
        Paint()..color = TaskaraAccents.calendarEmptyBadgeRing,
      )
      ..restore();
    for (final ring in _calendarRings) {
      canvas.drawCircle(
        ring,
        _calendarRingRadius,
        Paint()..color = TaskaraAccents.heroText,
      );
    }

    final day = Paint()..color = TaskaraAccents.emptyLine;
    for (var i = 0; i < 16; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          (_calendarDays +
                  _calendarDayStep.scale(
                    (i % 4).toDouble(),
                    (i ~/ 4).toDouble(),
                  )) &
              const Size.square(_calendarDaySize),
          const Radius.circular(_calendarDayRadius),
        ),
        day,
      );
    }
  }

  /// Three tasks: a circle, dashed or green with a tick, and a placeholder line
  /// each.
  void _paintTasks(Canvas canvas) {
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _ringStroke
      ..color = TaskaraAccents.emptyDash;
    final line = Paint()..color = TaskaraAccents.emptyLine;

    for (final (index, y) in _taskYs.indexed) {
      if (kind == EmptyArtKind.doneTasks) {
        _tickedCircle(canvas, Offset(_ringX, y));
      } else {
        _dashedCircle(canvas, Offset(_ringX, y), ring);
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(_lineLeft, y - _lineHeight / 2, _lineWidths[index],
              _lineHeight),
          const Radius.circular(_lineHeight / 2),
        ),
        line,
      );
    }
  }

  void _tickedCircle(Canvas canvas, Offset centre) {
    canvas
      ..drawCircle(
        centre,
        _tickDiscRadius,
        Paint()..color = TaskaraAccents.green,
      )
      ..drawPath(
        Path()
          ..moveTo(centre.dx - 4, centre.dy + 0.5)
          ..relativeLineTo(3, 3)
          ..relativeLineTo(5, -6),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = _tickStroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = TaskaraAccents.heroText,
      );
  }

  /// Dashes as SVG lays them: from 3 o'clock, clockwise, [_ringDash] on and
  /// off.
  void _dashedCircle(Canvas canvas, Offset centre, Paint paint) {
    final circle = Path()
      ..addArc(
        Rect.fromCircle(center: centre, radius: _ringRadius),
        0,
        2 * math.pi,
      );
    for (final PathMetric metric in circle.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 2 * _ringDash) {
        canvas.drawPath(
          metric.extractPath(d, math.min(d + _ringDash, metric.length)),
          paint,
        );
      }
    }
  }

  /// The badge pops in, then pulses to 1.08 and back, over and over.
  void _paintBadge(Canvas canvas, double ms, double? looped) {
    final pop = TaskaraMotion.pop(
      ms,
      TaskaraMetrics.motionEmptyBadgeDelay,
      TaskaraMetrics.motionPopMs,
      TaskaraMetrics.motionPopOvershoot,
    );
    if (pop.opacity <= 0) return;

    var pulse = 1.0;
    if (looped != null) {
      final since = looped - pulseFromMs;
      if (since > 0) {
        final cycle = since / TaskaraMetrics.motionPulseMs % 1;
        final e = Curves.easeInOut.transform(
          cycle <= 0.5 ? cycle * 2 : (1 - cycle) * 2,
        );
        pulse = 1 + (TaskaraMetrics.motionPulseScale - 1) * e;
      }
    }

    final bounds = Rect.fromCircle(
      center: _badgeCentre,
      radius: 1.2 * _badgeRingRadius,
    );
    canvas
      ..save()
      ..translate(_badgeCentre.dx, _badgeCentre.dy)
      ..scale(pop.scale * pulse)
      ..translate(-_badgeCentre.dx, -_badgeCentre.dy);
    if (pop.opacity < 1) {
      canvas.saveLayer(
        bounds,
        Paint()..color = Color.fromRGBO(0, 0, 0, pop.opacity),
      );
    }
    canvas
      ..drawCircle(_badgeCentre, _badgeRingRadius, Paint()..color = badgeRing)
      ..drawCircle(
        _badgeCentre,
        _badgeRadius,
        Paint()..color = TaskaraAccents.amber,
      )
      ..drawPath(
        Path()
          ..moveTo(_badgeCentre.dx, _badgeCentre.dy - _plusHalf)
          ..relativeLineTo(0, 2 * _plusHalf)
          ..moveTo(_badgeCentre.dx - _plusHalf, _badgeCentre.dy)
          ..relativeLineTo(2 * _plusHalf, 0),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = _plusStroke
          ..strokeCap = StrokeCap.round
          ..color = TaskaraAccents.emptyPlus,
      );
    if (pop.opacity < 1) canvas.restore();
    canvas.restore();
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  @override
  bool shouldRepaint(_EmptyArtPainter old) =>
      old.kind != kind ||
      old.badgeRing != badgeRing ||
      old.clock.totalMs != clock.totalMs ||
      (old.loop == null) != (loop == null) ||
      old.pulseFromMs != pulseFromMs;
}
