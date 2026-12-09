import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../theme/taskara_metrics.dart';
import '../../../theme/taskara_tokens.dart';
import '../cached_chrome.dart';
import '../taskara_shadow.dart';

/// Opens a sheet over the whole app, on the root navigator, behind the
/// mockup's scrim. [builder] gives the sheet, normally a [TaskaraSheet].
///
/// The sheet closes on a tap on the scrim and on system back; the
/// [TaskaraSheet] adds the pulls.
Future<T?> showTaskaraSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  return Navigator.of(context, rootNavigator: true)
      .push(_TaskaraSheetRoute<T>(builder: builder));
}

class _TaskaraSheetRoute<T> extends PopupRoute<T> {
  _TaskaraSheetRoute({required this.builder});

  final WidgetBuilder builder;

  bool get _still =>
      navigator != null &&
      MediaQuery.maybeDisableAnimationsOf(navigator!.context) == true;

  @override
  Color? get barrierColor => navigator == null
      ? null
      : Theme.of(navigator!.context).extension<TaskaraTokens>()!.sheetScrim;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => 'Close';

  @override
  Duration get transitionDuration => _still
      ? Duration.zero
      : const Duration(milliseconds: TaskaraMetrics.sheetOpenMs);

  @override
  Duration get reverseTransitionDuration => _still
      ? Duration.zero
      : const Duration(milliseconds: TaskaraMetrics.sheetCloseMs);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return MediaQuery.withClampedTextScaling(
      minScaleFactor: TaskaraMetrics.minTextScale,
      maxScaleFactor: TaskaraMetrics.maxTextScale,
      child: Builder(builder: builder),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return SlideTransition(
      position: Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
          .animate(CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      )),
      child: child,
    );
  }
}

/// The surface of a tall sheet: rounded top corners, the fill, the top line,
/// the shadow and the handle, from [TaskaraMetrics.sheetTop] down to the
/// bottom of the screen.
///
/// [child] scrolls inside it, under the handle. [bottomBar] stays at the
/// bottom, over a fade the content scrolls under; the content gets the space
/// to clear it. With no [child] the sheet is drawn empty.
///
/// A pull down on the handle closes the sheet, and so does a pull down on the
/// content while it is scrolled to its top.
///
/// [TaskaraSheet.short] is the same surface at the bottom of the screen, as
/// high as the handle and its [child], which does not scroll. A pull down
/// anywhere on it closes it.
class TaskaraSheet extends StatefulWidget {
  const TaskaraSheet({
    super.key,
    this.child,
    this.bottomBar,
    this.keyboardMode = false,
    this.mayClose,
    this.fill,
    this.barFade,
  }) : _short = false;

  const TaskaraSheet.short({super.key, required Widget this.child})
      : bottomBar = null,
        keyboardMode = false,
        mayClose = null,
        fill = null,
        barFade = null,
        _short = true;

  final Widget? child;
  final Widget? bottomBar;

  /// For a sheet that is typed in. While the keyboard is open, the scrolling
  /// area ends at its top and [bottomBar] is hidden. Typing scrolls the content
  /// up, so it is also cut off below the handle and does not run under it.
  final bool keyboardMode;

  /// Asked before a pull, a tap on the scrim or system back closes the sheet;
  /// false keeps it open. A [Navigator.pop] does not ask.
  final Future<bool> Function()? mayClose;

  /// The fill from the top to the bottom, in place of the usual one.
  final ({Color top, Color bottom})? fill;

  /// The fade behind [bottomBar], in place of the usual one.
  final Gradient? barFade;

  final bool _short;

  @override
  State<TaskaraSheet> createState() => _TaskaraSheetState();
}

class _TaskaraSheetState extends State<TaskaraSheet>
    with SingleTickerProviderStateMixin {
  /// How far the sheet has been pulled down, in logical pixels.
  late final AnimationController _pull = AnimationController.unbounded(
    vsync: this,
  );

  final ScrollController _scroll = ScrollController();

  /// Follows the finger on the content, for the speed of its release.
  VelocityTracker? _tracker;

  double _barHeight = 0;
  bool _closing = false;

  /// Waiting for [TaskaraSheet.mayClose].
  bool _asking = false;

  @override
  void dispose() {
    _pull.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Moves the sheet by [delta] of a drag, never above its place. Returns the
  /// part of [delta] the sheet took.
  double _pullBy(double delta) {
    if (_closing) return 0;
    final from = _pull.value;
    final to = math.max(0.0, from + delta);
    _pull.value = to;
    return to - from;
  }

  /// Closes the sheet after a pull released far or fast enough, and puts it
  /// back otherwise.
  void _release(double velocity) {
    if (_closing || _pull.value <= 0) return;
    final close = velocity > TaskaraMetrics.sheetCloseVelocity ||
        (velocity >= 0 && _pull.value > TaskaraMetrics.sheetCloseDistance);
    if (close) {
      _closing = true;
      Navigator.of(context).maybePop();
      return;
    }
    _settle();
  }

  /// Puts a pulled sheet back in its place.
  void _settle() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _pull.value = 0;
      return;
    }
    _pull.animateTo(
      0,
      duration: const Duration(milliseconds: TaskaraMetrics.sheetSettleMs),
      curve: Curves.easeOutCubic,
    );
  }

  /// Closes the sheet if [TaskaraSheet.mayClose] allows it, and puts it back
  /// otherwise.
  Future<void> _askToClose() async {
    if (_asking) return;
    _asking = true;
    // An answer that waits on the user comes after a frame, and the sheet goes
    // back to its place behind the question. An immediate one closes the sheet
    // from where it was pulled to.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _asking) _settle();
    });
    var close = false;
    try {
      close = await widget.mayClose!();
    } finally {
      _asking = false;
    }
    if (!mounted) return;
    if (close && (ModalRoute.of(context)?.isCurrent ?? false)) {
      _closing = true;
      Navigator.of(context).pop();
      return;
    }
    _closing = false;
    if (_pull.value > 0) _settle();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final child = widget.child;
    final bottomBar = widget.bottomBar;
    final keyboard =
        widget.keyboardMode ? MediaQuery.viewInsetsOf(context).bottom : 0.0;
    final keyboardOpen = keyboard > 0;
    final scrollTop =
        widget.keyboardMode ? TaskaraMetrics.sheetScrollTop : 0.0;

    final shadows = [
      for (final shadow in tokens.sheetShadow)
        taskaraShadow(
          x: shadow.offset.dx,
          y: shadow.offset.dy,
          blur: shadow.blurRadius, // tokens hold the CSS blur value
          color: shadow.color,
        ),
    ];
    const corner = Radius.circular(TaskaraMetrics.sheetRadius);
    // A short sheet sits over another sheet, so nothing may show through it.
    final fillTop = widget._short
        ? tokens.sheetSolidFillTop
        : widget.fill?.top ?? tokens.sheetFillTop;
    final fillBottom = widget._short
        ? tokens.sheetSolidFillBottom
        : widget.fill?.bottom ?? tokens.sheetFillBottom;

    final surface = CachedChrome(
      foreground: true,
      recipe: tokens.sheetShadow,
      margin: _reach(shadows),
      paintChrome: (canvas, size) => _paintShadow(canvas, size, shadows),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: corner),
        child: CachedChrome(
          recipe: (fillTop, fillBottom, tokens.sheetTopLine),
          paintChrome: (canvas, size) =>
              _paintSurface(canvas, size, fillTop, fillBottom, tokens.sheetTopLine),
          // Text and ink inside the sheet need a Material above them, and the
          // sheet is not inside a Scaffold.
          child: Material(
            type: MaterialType.transparency,
            child: Padding(
              padding: const EdgeInsets.only(
                top: TaskaraMetrics.sheetTopLineWidth,
              ),
              child: widget._short
                  ? _shortBody(tokens, child!)
                  : Stack(
                    children: [
                      if (child != null)
                        Positioned.fill(
                          top: scrollTop,
                          bottom: keyboard,
                          child: _body(
                            child,
                            // The content starts at the same place either way.
                            top: TaskaraMetrics.sheetHandleTop +
                                TaskaraMetrics.sheetHandleHeight +
                                TaskaraMetrics.sheetContentTop -
                                scrollTop,
                            // The keyboard covers the system's bottom inset.
                            bottom: keyboardOpen
                                ? TaskaraMetrics.sheetBottomPadding
                                : bottomBar == null
                                    ? TaskaraMetrics.sheetBottomPadding +
                                        bottomInset
                                    : _barHeight,
                          ),
                        ),
                      Positioned(top: 0, left: 0, right: 0, child: _handle(tokens)),
                      if (bottomBar != null && !keyboardOpen)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: _SizeReporter(
                            onHeight: (height) {
                              if (mounted && height != _barHeight) {
                                setState(() => _barHeight = height);
                              }
                            },
                            child: _bar(tokens, bottomBar, bottomInset),
                          ),
                        ),
                    ],
                    ),
            ),
          ),
        ),
      ),
    );

    final sheet = Padding(
      padding: const EdgeInsets.only(top: TaskaraMetrics.sheetTop),
      child: AnimatedBuilder(
        animation: _pull,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, _pull.value),
          child: child,
        ),
        // A short sheet takes its content's height, at the bottom.
        child: widget._short
            ? Align(alignment: Alignment.bottomCenter, child: surface)
            : surface,
      ),
    );

    if (widget.mayClose == null) return sheet;
    // The pulls, the scrim and system back all ask the route to pop.
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _askToClose();
      },
      child: sheet,
    );
  }

  /// A short sheet's handle over its content, all of it a place to pull.
  Widget _shortBody(TaskaraTokens tokens, Widget child) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: (details) => _pullBy(details.delta.dy),
      onVerticalDragEnd: (details) => _release(details.primaryVelocity ?? 0),
      onVerticalDragCancel: () => _release(0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: TaskaraMetrics.sheetHandleTop),
            child: Center(child: _handleBar(tokens)),
          ),
          child,
        ],
      ),
    );
  }

  Widget _handleBar(TaskaraTokens tokens) {
    return Container(
      width: TaskaraMetrics.sheetHandleWidth,
      height: TaskaraMetrics.sheetHandleHeight,
      decoration: BoxDecoration(
        color: tokens.mut2.withValues(
          alpha: tokens.mut2.a * TaskaraMetrics.sheetHandleOpacity,
        ),
        borderRadius: BorderRadius.circular(TaskaraMetrics.sheetHandleRadius),
      ),
    );
  }

  /// The handle, and the strip round it that drags the sheet.
  Widget _handle(TaskaraTokens tokens) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: (details) => _pullBy(details.delta.dy),
      onVerticalDragEnd: (details) => _release(details.primaryVelocity ?? 0),
      onVerticalDragCancel: () => _release(0),
      child: Container(
        height: TaskaraMetrics.sheetHandleTop +
            TaskaraMetrics.sheetHandleHeight +
            TaskaraMetrics.sheetContentTop,
        alignment: Alignment.topCenter,
        padding: const EdgeInsets.only(top: TaskaraMetrics.sheetHandleTop),
        child: _handleBar(tokens),
      ),
    );
  }

  Widget _body(Widget child, {required double top, required double bottom}) {
    return Listener(
      onPointerDown: (event) {
        _tracker = VelocityTracker.withKind(event.kind)
          ..addPosition(event.timeStamp, event.position);
      },
      onPointerMove: (event) =>
          _tracker?.addPosition(event.timeStamp, event.position),
      onPointerUp: (event) {
        _release(_tracker?.getVelocity().pixelsPerSecond.dy ?? 0);
        _tracker = null;
      },
      onPointerCancel: (event) {
        _release(0);
        _tracker = null;
      },
      child: ScrollConfiguration(
        // No stretch or glow: a pull at the top moves the sheet instead.
        behavior: ScrollConfiguration.of(context).copyWith(overscroll: false),
        child: SingleChildScrollView(
          controller: _scroll,
          physics: _SheetScrollPhysics(
            pulled: () => _pull.value,
            pullBy: _pullBy,
          ),
          padding: EdgeInsets.fromLTRB(
            TaskaraMetrics.sheetSidePadding,
            top,
            TaskaraMetrics.sheetSidePadding,
            bottom,
          ),
          child: child,
        ),
      ),
    );
  }

  /// The pinned bar over its fade.
  Widget _bar(TaskaraTokens tokens, Widget bar, double bottomInset) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: widget.barFade ??
            LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [tokens.sheetFade.withValues(alpha: 0), tokens.sheetFade],
              stops: const [0, TaskaraMetrics.sheetBarFadeStop],
            ),
      ),
      child: Padding(
        padding: TaskaraMetrics.sheetBarPadding +
            EdgeInsets.only(bottom: bottomInset),
        child: bar,
      ),
    );
  }
}

/// The sheet's outline: square at the bottom, where it meets the screen edge.
RRect _outline(Size size) {
  const corner = Radius.circular(TaskaraMetrics.sheetRadius);
  return RRect.fromRectAndCorners(
    Offset.zero & size,
    topLeft: corner,
    topRight: corner,
  );
}

/// Fill and top line, in CSS paint order.
void _paintSurface(
  Canvas canvas,
  Size size,
  Color fillTop,
  Color fillBottom,
  Color topLine,
) {
  final outline = _outline(size);
  const line = TaskaraMetrics.sheetTopLineWidth;

  // CSS sizes the gradient to the area inside the border and tiles it
  // underneath the border.
  canvas.drawRRect(
    outline,
    Paint()
      ..shader = ui.Gradient.linear(
        const Offset(0, line),
        Offset(0, size.height),
        [fillTop, fillBottom],
        null,
        TileMode.repeated,
      ),
  );

  // A top border alone thins out round the corners: what a copy of the
  // outline, moved down by the border's width, does not cover.
  canvas.drawPath(
    Path.combine(
      PathOperation.difference,
      Path()..addRRect(outline),
      Path()..addRRect(outline.shift(const Offset(0, line))),
    ),
    Paint()..color = topLine,
  );
}

/// How far the widest shadow reaches: its offset plus three sigmas.
double _reach(List<BoxShadow> shadows) {
  return shadows.fold<double>(
    0,
    (widest, s) => math.max(
      widest,
      s.offset.distance + s.spreadRadius + s.blurSigma * 3,
    ),
  );
}

/// Draws [shadows] everywhere except under the sheet, like a CSS box-shadow.
void _paintShadow(Canvas canvas, Size size, List<BoxShadow> shadows) {
  final outline = _outline(size);

  canvas.save();
  canvas.clipPath(
    Path()
      ..fillType = PathFillType.evenOdd
      ..addRect((Offset.zero & size).inflate(_reach(shadows)))
      ..addRRect(outline),
  );
  for (final shadow in shadows) {
    canvas.drawRRect(
      outline.shift(shadow.offset).inflate(shadow.spreadRadius),
      shadow.toPaint(),
    );
  }
  canvas.restore();
}

/// Scrolls like any clamped list, except that a drag down at the top, and any
/// drag while the sheet is pulled down, moves the sheet and not the content.
class _SheetScrollPhysics extends ClampingScrollPhysics {
  const _SheetScrollPhysics({
    required this.pulled,
    required this.pullBy,
    super.parent,
  });

  /// How far the sheet is pulled down now.
  final double Function() pulled;

  /// Moves the sheet by a drag's delta and returns the part it took.
  final double Function(double delta) pullBy;

  @override
  _SheetScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return _SheetScrollPhysics(
      pulled: pulled,
      pullBy: pullBy,
      parent: buildParent(ancestor),
    );
  }

  /// Content shorter than the sheet can still be pulled.
  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) => true;

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    // A positive offset is a finger moving down.
    final atTop = position.pixels <= position.minScrollExtent;
    if (pulled() > 0 || (offset > 0 && atTop)) {
      offset -= pullBy(offset);
    }
    return super.applyPhysicsToUserOffset(position, offset);
  }
}

/// Tells [onHeight] its child's height after each layout that changes it.
class _SizeReporter extends SingleChildRenderObjectWidget {
  const _SizeReporter({required this.onHeight, super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSizeReporter(onHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSizeReporter renderObject,
  ) {
    renderObject.onHeight = onHeight;
  }
}

class _RenderSizeReporter extends RenderProxyBox {
  _RenderSizeReporter(this.onHeight);

  ValueChanged<double> onHeight;
  double? _reported;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (height == _reported) return;
    _reported = height;
    // Not during layout: the listener rebuilds.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached) onHeight(height);
    });
  }
}
