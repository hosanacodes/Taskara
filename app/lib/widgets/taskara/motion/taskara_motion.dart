import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Curves and keyframe maths shared by the dashboard animations.
///
/// The mockups run 7 s CSS cycles where every keyframe segment is eased by
/// cubic-bezier(0.2, 0.8, 0.2, 1). These helpers give the same value at any
/// moment, from a time in milliseconds, so painters can be driven by one
/// controller and still follow each element's own delay and duration.
abstract class TaskaraMotion {
  static const Curve entrance = Cubic(0.2, 0.8, 0.2, 1);

  /// Eased progress, 0 to 1, of a step that starts [delay] ms in and lasts
  /// [duration] ms. 0 before it starts, 1 once it has ended.
  static double step(double ms, int delay, int duration) {
    return entrance.transform(((ms - delay) / duration).clamp(0.0, 1.0));
  }

  /// The mockups' `m-pop`: from nothing up to [overshoot] times its size in the
  /// first two thirds, then back to full size, each leg eased on its own.
  /// Before it starts the element is not there.
  static ({double scale, double opacity}) pop(
    double ms,
    int delay,
    int duration,
    double overshoot,
  ) {
    final t = ((ms - delay) / duration).clamp(0.0, 1.0);
    if (t <= 0) return (scale: 0, opacity: 0);
    const peak = 6 / 9;
    if (t < peak) {
      final e = entrance.transform(t / peak);
      return (scale: overshoot * e, opacity: e);
    }
    final e = entrance.transform((t - peak) / (1 - peak));
    return (scale: overshoot + (1 - overshoot) * e, opacity: 1);
  }
}

/// Tells an artwork whether it is the carousel's centre item. Artworks outside
/// a carousel count as centre.
class HeroItemScope extends InheritedWidget {
  const HeroItemScope({
    super.key,
    required this.isCentre,
    required super.child,
  });

  final bool isCentre;

  static HeroItemScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HeroItemScope>();

  @override
  bool updateShouldNotify(HeroItemScope old) => old.isCentre != isCentre;
}

/// What the dashboard has already animated, kept for as long as the app runs.
///
/// The dashboard screen is rebuilt whenever the user comes back to it from
/// another tab, and a scrolled-away card is rebuilt when it scrolls back. This
/// is how those rebuilds can tell "already shown, nothing changed" from "new".
class DashboardMotionMemory {
  final Map<String, List<Object?>> _artValues = {};
  final Set<String> _cards = {};

  /// The values an artwork last rested on, or null if it never played.
  List<Object?>? artValues(String id) => _artValues[id];

  void rememberArt(String id, List<Object?> values) {
    _artValues[id] = List.unmodifiable(values);
  }

  bool cardShown(String id) => _cards.contains(id);

  void markCard(String id) => _cards.add(id);

  /// Forgets the cards and scenes (`card.*`, `scene.*`) that are not in
  /// [liveIds], so one that leaves the dashboard and comes back plays again.
  /// Hero artworks are never forgotten.
  void retain(Set<String> liveIds) {
    _cards.removeWhere((id) => !liveIds.contains(id));
    _artValues.removeWhere(
      (id, _) => id.startsWith('scene.') && !liveIds.contains(id),
    );
  }
}

/// One memory for each user, so signing in as someone else plays everything
/// once more.
final dashboardMotionProvider =
    Provider.family<DashboardMotionMemory, String>(
  (ref, userId) => DashboardMotionMemory(),
);

/// Hands the dashboard's [DashboardMotionMemory] to the widgets under it.
class DashboardMotionScope extends InheritedWidget {
  const DashboardMotionScope({
    super.key,
    required this.memory,
    required super.child,
  });

  final DashboardMotionMemory memory;

  static DashboardMotionMemory? maybeOf(BuildContext context) => context
      .getInheritedWidgetOfExactType<DashboardMotionScope>()
      ?.memory;

  @override
  bool updateShouldNotify(DashboardMotionScope old) => old.memory != memory;
}
