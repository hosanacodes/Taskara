import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';

import 'package:taskara/theme/taskara_metrics.dart';
import 'package:taskara/widgets/taskara/motion/taskara_motion.dart';

/// A timeline in milliseconds for a painter: the controller's progress over
/// [totalMs]. Painters repaint on [progress] and read [ms].
class ArtClock {
  const ArtClock(this.progress, this.totalMs);

  final Animation<double> progress;
  final int totalMs;

  double get ms => progress.value * totalMs;
}

/// Decides when one artwork plays, and drives its timeline.
///
/// Call [update] from `didChangeDependencies` and `didUpdateWidget`, and build
/// painters from [clock]. The rules, in order:
/// - Remove animations on: show the final state, play nothing.
/// - Not the centre item yet: show the start state, or the final state if it
///   has played before in this app run.
/// - The first time it is the centre item: play, unless the values are the
///   ones it last showed, in which case it rests at once.
/// - After that, play again only when the values change while it is the centre
///   item, rolling counts from the old values. A change while it is not the
///   centre item is shown at once.
class ArtPlayer {
  ArtPlayer({required TickerProvider vsync, required this.id})
      : controller = AnimationController(vsync: vsync);

  /// Key in [DashboardMotionMemory].
  final String id;

  final AnimationController controller;

  /// The values a count rolls from, or null to roll from zero.
  List<Object?>? rollFrom;

  int totalMs = 1;

  bool _started = false;
  bool _played = false;
  List<Object?>? _shown;

  /// Whether the entrance played, rather than resting at once.
  bool get playedEntrance => _played;

  ArtClock get clock => ArtClock(controller, totalMs);

  void update(
    BuildContext context, {
    required List<Object?> values,
    required int totalMs,
  }) {
    this.totalMs = totalMs;
    controller.duration = Duration(milliseconds: totalMs);

    final centre = HeroItemScope.maybeOf(context)?.isCentre ?? true;
    final memory = DashboardMotionScope.maybeOf(context);
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final last = memory?.artValues(id);

    if (reduce) {
      _rest(memory, values);
      return;
    }

    if (!_started) {
      if (!centre) {
        if (last != null) {
          _rest(memory, values);
        } else {
          controller.value = 0;
          _shown = values;
        }
        return;
      }
      _started = true;
      if (last == null) {
        _play(memory, values, from: null);
      } else if (!listEquals(last, values)) {
        _play(memory, values, from: last);
      } else {
        _rest(memory, values);
      }
      return;
    }

    if (!listEquals(_shown, values)) {
      if (centre) {
        _play(memory, values, from: _shown);
      } else {
        _rest(memory, values);
      }
    }
  }

  void _play(
    DashboardMotionMemory? memory,
    List<Object?> values, {
    required List<Object?>? from,
  }) {
    rollFrom = from;
    _shown = values;
    _played = true;
    memory?.rememberArt(id, values);
    controller.forward(from: 0);
  }

  void _rest(DashboardMotionMemory? memory, List<Object?> values) {
    rollFrom = null;
    _shown = values;
    memory?.rememberArt(id, values);
    controller
      ..stop()
      ..value = 1;
  }

  void dispose() => controller.dispose();
}

/// Fades a card in and slides it up once, [delayMs] after it first appears.
///
/// Only paint moves, so nothing around it shifts. A card the dashboard has
/// already shown (the user came back from another tab, or it scrolled out and
/// in) rests at once, and so does every card when animations are removed.
class MotionUp extends StatefulWidget {
  const MotionUp({
    super.key,
    required this.id,
    required this.delayMs,
    required this.child,
  });

  /// Key in [DashboardMotionMemory], such as `card.today`.
  final String id;
  final int delayMs;
  final Widget child;

  @override
  State<MotionUp> createState() => _MotionUpState();
}

class _MotionUpState extends State<MotionUp>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this);

  int get _totalMs => widget.delayMs + TaskaraMetrics.motionUpMs;

  bool _decided = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_decided) return;
    _decided = true;

    final memory = DashboardMotionScope.maybeOf(context);
    final seen = memory?.cardShown(widget.id) ?? false;
    memory?.markCard(widget.id);
    _controller.duration = Duration(milliseconds: _totalMs);
    if (seen || MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final progress = TaskaraMotion.step(
          _controller.value * _totalMs,
          widget.delayMs,
          TaskaraMetrics.motionUpMs,
        );
        return Opacity(
          opacity: progress,
          child: Transform.translate(
            offset: Offset(0, TaskaraMetrics.motionCardRise * (1 - progress)),
            child: child,
          ),
        );
      },
    );
  }
}
