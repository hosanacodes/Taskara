// The change between the Calendar's Day, Week and Month views.
//
// The views do not slide. One indigo card is on the screen and it moves from
// the old view's card to the new view's: its place, size and shell are drawn
// from one animation, the old view's content fades out of it and the new
// view's fades in, and what is under the card follows its lower edge. Day with
// tasks has no card, so there the card grows out of the week strip's place, or
// shrinks into it. At rest a view is drawn as if none of this were here.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../theme/taskara_metrics.dart';
import '../../../theme/taskara_tokens.dart';
import '../hero/hero_carousel.dart' show heroGradientLine;
import '../taskara_shadow.dart';
import 'calendar_header.dart' show CalendarView;

/// Runs the change from one view to another, and tells each view's parts how
/// to draw their share of it.
///
/// Listeners hear when a change starts and when it ends, not its frames: the
/// parts repaint themselves on those.
class CalendarMorph extends ChangeNotifier {
  CalendarMorph({required TickerProvider vsync, required CalendarView view})
      : _entering = view,
        _controller = AnimationController(
          vsync: vsync,
          duration: TaskaraMetrics.calendarMorphDuration,
          value: 1,
          // The caller decides what the remove animations setting does.
          animationBehavior: AnimationBehavior.preserve,
        ) {
    _controller.addStatusListener(_onStatus);
  }

  final AnimationController _controller;

  /// On the box the views are stacked in: every place here is measured in it.
  final GlobalKey hostKey = GlobalKey();

  /// The view on screen, or the one arriving.
  CalendarView _entering;

  /// The view on its way out, or null at rest.
  CalendarView? _leaving;

  /// How visible each view's content was when this change began.
  double _enterFrom = 0;
  double _leaveFrom = 1;

  /// The card as this change began: where it was, and how solid.
  Rect? _from;
  double _shellFrom = 1;

  /// Each view's card, or the place that stands for one.
  final Map<CalendarView, _MorphAnchor> _anchors = {};

  CalendarView get view => _entering;
  CalendarView? get leaving => _leaving;
  bool get isMoving => _leaving != null;

  double get _t => _controller.value;
  double get _moved => TaskaraMetrics.calendarMorphCurve.transform(_t);

  /// Changes to [view]. In mid-change it carries on from where everything is.
  void go(CalendarView view, {required bool animate}) {
    if (view == _entering) return;
    if (!animate) {
      _controller.value = 1;
      _entering = view;
      _leaving = null;
      _from = null;
      notifyListeners();
      return;
    }

    final from = rect;
    final shell = shellOpacity;
    final arrived = opacityOf(_entering);
    final left = _leaving == null ? 0.0 : opacityOf(_leaving!);
    if (!isMoving) {
      _leaving = _entering;
      _leaveFrom = 1;
      _enterFrom = 0;
    } else if (view == _leaving) {
      // Back to the view that was leaving.
      _leaving = _entering;
      _leaveFrom = arrived;
      _enterFrom = left;
    } else if (arrived > 0 || left == 0) {
      _leaving = _entering;
      _leaveFrom = arrived;
      _enterFrom = 0;
    } else {
      // The view that was arriving has shown nothing yet: it is dropped, and
      // the one still fading goes on fading.
      _leaveFrom = left;
      _enterFrom = 0;
    }
    _entering = view;
    _from = from;
    _shellFrom = shell;
    _controller.forward(from: 0);
    notifyListeners();
  }

  void _onStatus(AnimationStatus status) {
    if (!status.isCompleted || _leaving == null) return;
    _leaving = null;
    _from = null;
    notifyListeners();
  }

  /// How visible [view]'s content is.
  double opacityOf(CalendarView view) {
    if (!isMoving) return view == _entering ? 1 : 0;
    if (view == _entering) {
      return _enterFrom +
          (1 - _enterFrom) *
              TaskaraMetrics.calendarMorphEnterInterval.transform(_t);
    }
    if (view == _leaving) {
      return _leaveFrom *
          (1 - TaskaraMetrics.calendarMorphLeaveInterval.transform(_t));
    }
    return 0;
  }

  /// Where [view]'s card is laid out, before anything is cut off it.
  Rect? _laidOut(CalendarView? view) {
    final anchor = _anchors[view];
    final host = hostKey.currentContext?.findRenderObject();
    if (anchor == null || host is! RenderBox) return null;
    final box = anchor.box;
    if (!box.attached || !box.hasSize || !host.attached) return null;
    return MatrixUtils.transformRect(
      box.getTransformTo(host),
      anchor.anchorBounds,
    );
  }

  /// The part of a card that shows: a view that has scrolled runs up under the
  /// header, and the card does not start from there.
  static Rect _shown(Rect rect) {
    final top = math.max(rect.top, TaskaraMetrics.calendarHeaderHeight);
    return Rect.fromLTRB(
      rect.left,
      top,
      rect.right,
      math.max(rect.bottom, top),
    );
  }

  /// Where the one card is now, or null where no view has a place for it.
  Rect? get rect {
    final laidOut = _laidOut(_entering);
    final to = laidOut == null ? null : _shown(laidOut);
    final from = _from;
    if (!isMoving || from == null) return to;
    if (to == null) return from;
    return Rect.lerp(from, to, _moved);
  }

  /// How solid the card is: 0 over a week strip, which only stands for one.
  double get shellOpacity {
    final target = (_anchors[_entering]?.solid ?? false) ? 1.0 : 0.0;
    if (!isMoving) return target;
    return ui.lerpDouble(_shellFrom, target, _moved)!;
  }

  /// Whether [anchor] is the one that draws the card's shell: the arriving
  /// view's card, or the leaving one's where the arriving view has none.
  bool _paintsShell(_MorphAnchor anchor) {
    final entering = _anchors[_entering];
    if (entering != null && entering.solid) return identical(entering, anchor);
    final leaving = _anchors[_leaving];
    return leaving != null && leaving.solid && identical(leaving, anchor);
  }

  void _register(CalendarView view, _MorphAnchor anchor) {
    _anchors[view] = anchor;
  }

  void _unregister(CalendarView view, _MorphAnchor anchor) {
    if (identical(_anchors[view], anchor)) _anchors.remove(view);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}

/// A view's card, or the place that stands for one.
abstract interface class _MorphAnchor {
  RenderBox get box;

  /// The card's edges, in [box].
  Rect get anchorBounds;

  /// Whether there is a card to draw here.
  bool get solid;
}

// ── Host and scope ──────────────────────────────────────────────────────────

/// Stacks the view on screen and, during a change, the one leaving over it.
class CalendarMorphHost extends StatelessWidget {
  const CalendarMorphHost({
    super.key,
    required this.morph,
    required this.builder,
  });

  final CalendarMorph morph;
  final Widget Function(BuildContext context, CalendarView view) builder;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: morph,
      builder: (context, _) {
        final leaving = morph.leaving;
        return Stack(
          key: morph.hostKey,
          fit: StackFit.expand,
          children: [
            // The leaving view is on top: its content fades out over the
            // card's shell, which the arriving view draws.
            for (final view in [morph.view, if (leaving != null) leaving])
              KeyedSubtree(
                key: ValueKey(view),
                child: CalendarMorphScope(
                  morph: morph,
                  view: view,
                  moving: morph.isMoving,
                  child: IgnorePointer(
                    ignoring: morph.isMoving,
                    child: ExcludeSemantics(
                      excluding: view == leaving,
                      child: builder(context, view),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Tells a view's parts which view they belong to. Its dependents are built
/// again when a change starts and when it ends.
class CalendarMorphScope extends InheritedWidget {
  const CalendarMorphScope({
    super.key,
    required this.morph,
    required this.view,
    required this.moving,
    required super.child,
  });

  final CalendarMorph morph;
  final CalendarView view;
  final bool moving;

  static CalendarMorphScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CalendarMorphScope>();

  /// Whether the views are changing. A scroll view that holds a card must not
  /// cut it off meanwhile: the card leaves its place.
  static bool movingOf(BuildContext context) =>
      maybeOf(context)?.moving ?? false;

  @override
  bool updateShouldNotify(CalendarMorphScope old) =>
      old.morph != morph || old.view != view || old.moving != moving;
}

// ── The parts of a view ─────────────────────────────────────────────────────

/// The indigo card of a calendar view: the Week hero, the Month grid or an
/// empty state's block. It gives [child] the card's fill, corners and shadow.
class CalendarMorphCard extends StatelessWidget {
  const CalendarMorphCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final scope = CalendarMorphScope.maybeOf(context);

    return _MorphCard(
      morph: scope?.morph,
      view: scope?.view,
      moving: scope?.moving ?? false,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(TaskaraMetrics.radiusHero),
        gradient: _HeroGradient(colors: [tokens.heroTop, tokens.heroBottom]),
        boxShadow: [
          for (final shadow in TaskaraMetrics.calendarWeekHeroShadow)
            taskaraShadow(
              x: shadow.offset.dx,
              y: shadow.offset.dy,
              blur: shadow.blurRadius, // the CSS blur value
              color: shadow.color,
            ),
        ],
      ),
      child: child,
    );
  }
}

/// A part of a view that is neither its card nor under it, as the Day view's
/// week strip: it fades with the view and stays where it is.
///
/// With [origin] it also stands for the card in a view that has none: the card
/// grows out of its bounds, less [originInset], and shrinks back into them.
class CalendarMorphFade extends StatelessWidget {
  const CalendarMorphFade({
    super.key,
    this.origin = false,
    this.originInset = EdgeInsets.zero,
    required this.child,
  });

  final bool origin;
  final EdgeInsets originInset;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = CalendarMorphScope.maybeOf(context);
    return _MorphFade(
      morph: scope?.morph,
      view: scope?.view,
      moving: scope?.moving ?? false,
      origin: origin,
      originInset: originInset,
      followsCard: false,
      child: child,
    );
  }
}

/// What a view shows under its card. It fades with the view, and its top edge
/// keeps its distance from the card's lower edge while the card changes size.
class CalendarMorphBelow extends StatelessWidget {
  const CalendarMorphBelow({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = CalendarMorphScope.maybeOf(context);
    return _MorphFade(
      morph: scope?.morph,
      view: scope?.view,
      moving: scope?.moving ?? false,
      origin: false,
      originInset: EdgeInsets.zero,
      followsCard: true,
      child: child,
    );
  }
}

/// The hero's gradient: as in CSS, its line depends on the shape it fills.
class _HeroGradient extends LinearGradient {
  const _HeroGradient({required super.colors});

  @override
  Shader createShader(Rect rect, {TextDirection? textDirection}) {
    final (begin, end) = heroGradientLine(
      TaskaraTokens.heroGradientAngle,
      rect.size,
    );
    return LinearGradient(begin: begin, end: end, colors: colors)
        .createShader(rect, textDirection: textDirection);
  }
}

// ── Render objects ──────────────────────────────────────────────────────────

/// A part that repaints on every frame of a change.
abstract class _RenderMorphPart extends RenderProxyBox {
  _RenderMorphPart(this._morph, this._view, this._moving);

  CalendarMorph? _morph;
  CalendarView? _view;
  bool _moving;

  void update(CalendarMorph? morph, CalendarView? view, bool moving) {
    if (morph != _morph || view != _view) {
      if (attached) _leave();
      _morph = morph;
      _view = view;
      if (attached) _join();
      markNeedsPaint();
    }
    if (moving != _moving) {
      _moving = moving;
      markNeedsCompositingBitsUpdate();
      markNeedsPaint();
    }
  }

  /// The change in progress, or null at rest and outside the Calendar.
  CalendarMorph? get _running => _moving ? _morph : null;

  void _join() => _morph?._controller.addListener(markNeedsPaint);
  void _leave() => _morph?._controller.removeListener(markNeedsPaint);

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _join();
  }

  @override
  void detach() {
    _leave();
    super.detach();
  }

  // Its fade and clip are layers of their own.
  @override
  bool get alwaysNeedsCompositing => _moving;

  final LayerHandle<OpacityLayer> _fade = LayerHandle<OpacityLayer>();

  /// Paints the child [shift] from its place at [opacity]. At full opacity it
  /// is painted with no layer of its own.
  void _paintChild(
    PaintingContext context,
    Offset offset,
    Offset shift,
    double opacity,
  ) {
    final child = this.child;
    if (child == null || opacity <= 0) {
      _fade.layer = null;
    } else if (opacity >= 1) {
      _fade.layer = null;
      context.paintChild(child, offset + shift);
    } else {
      _fade.layer = context.pushOpacity(
        offset,
        ui.Color.getAlphaFromOpacity(opacity),
        (context, origin) => context.paintChild(child, origin + shift),
        oldLayer: _fade.layer,
      );
    }
  }

  /// How far the child is painted from its place.
  Offset get _shift;

  // The cached card textures ask where they are.
  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final shift = _shift;
    transform.translateByDouble(shift.dx, shift.dy, 0, 1);
  }

  @override
  void dispose() {
    _fade.layer = null;
    super.dispose();
  }
}

class _MorphCard extends SingleChildRenderObjectWidget {
  const _MorphCard({
    required this.morph,
    required this.view,
    required this.moving,
    required this.decoration,
    required super.child,
  });

  final CalendarMorph? morph;
  final CalendarView? view;
  final bool moving;
  final BoxDecoration decoration;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMorphCard(morph, view, moving, decoration);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderMorphCard)
      ..update(morph, view, moving)
      ..decoration = decoration;
  }
}

class _RenderMorphCard extends _RenderMorphPart implements _MorphAnchor {
  _RenderMorphCard(
    super.morph,
    super.view,
    super.moving,
    this._decoration,
  );

  BoxDecoration _decoration;
  BoxPainter? _painter;
  set decoration(BoxDecoration value) {
    if (value == _decoration) return;
    _decoration = value;
    _painter?.dispose();
    _painter = null;
    markNeedsPaint();
  }

  final LayerHandle<ClipRRectLayer> _clip = LayerHandle<ClipRRectLayer>();

  @override
  RenderBox get box => this;

  @override
  Rect get anchorBounds => Offset.zero & size;

  @override
  bool get solid => true;

  @override
  void _join() {
    super._join();
    final view = _view;
    if (view != null) _morph?._register(view, this);
  }

  @override
  void _leave() {
    final view = _view;
    if (view != null) _morph?._unregister(view, this);
    super._leave();
  }

  /// The card now, and where it is laid out: both in the host, or null at rest.
  (Rect, Rect)? get _places {
    final morph = _running;
    if (morph == null) return null;
    final rect = morph.rect;
    final laidOut = morph._laidOut(_view);
    if (rect == null || laidOut == null) return null;
    return (rect, laidOut);
  }

  @override
  Offset get _shift {
    final places = _places;
    if (places == null) return Offset.zero;
    final (rect, laidOut) = places;
    return rect.topLeft - CalendarMorph._shown(laidOut).topLeft;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final painter = _painter ??= _decoration.createBoxPainter(markNeedsPaint);
    final places = _places;
    final child = this.child;

    if (places == null) {
      _clip.layer = null;
      _fade.layer = null;
      painter.paint(context.canvas, offset, ImageConfiguration(size: size));
      if (child != null) context.paintChild(child, offset);
      return;
    }

    final morph = _running!;
    final (rect, laidOut) = places;
    // The card, in this box.
    final card = rect.shift(-laidOut.topLeft);
    final shift = _shift;

    if (morph._paintsShell(this)) {
      final solid = morph.shellOpacity;
      if (solid > 0) {
        final canvas = context.canvas;
        final faded = solid < 1;
        if (faded) {
          canvas.saveLayer(
            null,
            Paint()..color = Color.fromRGBO(0, 0, 0, solid),
          );
        }
        painter.paint(
          canvas,
          offset + card.topLeft,
          ImageConfiguration(size: card.size),
        );
        if (faded) canvas.restore();
      }
    }

    final opacity = morph.opacityOf(_view!);
    if (child == null || opacity <= 0) {
      _clip.layer = null;
      _fade.layer = null;
      return;
    }
    // The content keeps its size and its place in the card; the card cuts it.
    _clip.layer = context.pushClipRRect(
      true,
      offset,
      card,
      RRect.fromRectAndRadius(
        card,
        const Radius.circular(TaskaraMetrics.radiusHero),
      ),
      (context, offset) => _paintChild(context, offset, shift, opacity),
      oldLayer: _clip.layer,
    );
  }

  @override
  void dispose() {
    _painter?.dispose();
    _clip.layer = null;
    super.dispose();
  }
}

class _MorphFade extends SingleChildRenderObjectWidget {
  const _MorphFade({
    required this.morph,
    required this.view,
    required this.moving,
    required this.origin,
    required this.originInset,
    required this.followsCard,
    required super.child,
  });

  final CalendarMorph? morph;
  final CalendarView? view;
  final bool moving;
  final bool origin;
  final EdgeInsets originInset;
  final bool followsCard;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMorphFade(
        morph,
        view,
        moving,
        origin: origin,
        originInset: originInset,
        followsCard: followsCard,
      );

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderMorphFade)
      ..update(morph, view, moving)
      ..setOrigin(origin, originInset)
      ..followsCard = followsCard;
  }
}

class _RenderMorphFade extends _RenderMorphPart implements _MorphAnchor {
  _RenderMorphFade(
    super.morph,
    super.view,
    super.moving, {
    required bool origin,
    required EdgeInsets originInset,
    required this.followsCard,
  })  : _origin = origin,
        _originInset = originInset;

  bool _origin;
  EdgeInsets _originInset;
  bool followsCard;

  void setOrigin(bool origin, EdgeInsets inset) {
    _originInset = inset;
    if (origin == _origin) return;
    if (attached) _leave();
    _origin = origin;
    if (attached) _join();
  }

  @override
  RenderBox get box => this;

  @override
  Rect get anchorBounds => _originInset.deflateRect(Offset.zero & size);

  @override
  bool get solid => false;

  @override
  void _join() {
    super._join();
    final view = _view;
    if (_origin && view != null) _morph?._register(view, this);
  }

  @override
  void _leave() {
    final view = _view;
    if (view != null) _morph?._unregister(view, this);
    super._leave();
  }

  @override
  Offset get _shift {
    final morph = _running;
    if (morph == null || !followsCard) return Offset.zero;
    final rect = morph.rect;
    final laidOut = morph._laidOut(_view);
    if (rect == null || laidOut == null) return Offset.zero;
    return Offset(0, rect.bottom - CalendarMorph._shown(laidOut).bottom);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final morph = _running;
    if (morph == null) {
      _fade.layer = null;
      if (child != null) context.paintChild(child!, offset);
      return;
    }
    _paintChild(context, offset, _shift, morph.opacityOf(_view!));
  }
}
