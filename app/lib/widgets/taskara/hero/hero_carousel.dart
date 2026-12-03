import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/material.dart';

import 'package:taskara/theme/taskara_metrics.dart';
import 'package:taskara/theme/taskara_text.dart';
import 'package:taskara/theme/taskara_tokens.dart';
import 'package:taskara/widgets/taskara/motion/taskara_motion.dart';
import 'package:taskara/widgets/taskara/taskara_shadow.dart';

/// One page of the hero carousel.
class HeroCarouselItem {
  const HeroCarouselItem({
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.art,
  });

  final String title;
  final String subtitle;

  /// The small control on the right of the title row.
  final Widget trailing;

  /// Fills the art area. Left empty when null.
  final Widget? art;
}

/// Finger speed, in logical pixels a second, above which a release moves one
/// item in the direction of the swipe. Not a mockup value.
const double _flingVelocity = 300;

/// How the carousel settles on an item after a release. Critically damped, so
/// it never swings past. Not a mockup value.
final SpringDescription _settleSpring = SpringDescription.withDampingRatio(
  mass: 1,
  stiffness: 400,
);

/// The dashboard hero: a gradient block holding a swipeable row of [items]
/// and a page dot for each.
///
/// The centre item stands upright; its neighbours peek in from either side,
/// lower, tilted outwards and faded. Dragging moves every item continuously
/// between those poses. A release settles on the nearest item, and a fling
/// moves one item. The first and last items are the ends: no wrap-around.
class HeroCarousel extends StatefulWidget {
  const HeroCarousel({super.key, required this.items});

  final List<HeroCarouselItem> items;

  @override
  State<HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends State<HeroCarousel>
    with SingleTickerProviderStateMixin {
  /// The item at the centre, as a fraction while moving.
  late final AnimationController _page = AnimationController.unbounded(
    vsync: this,
  );

  int get _lastIndex => math.max(0, widget.items.length - 1);

  @override
  void didUpdateWidget(HeroCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_page.value > _lastIndex) _page.value = _lastIndex.toDouble();
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  void _onDragStart(DragStartDetails details) => _page.stop();

  void _onDragUpdate(DragUpdateDetails details) {
    final delta = details.primaryDelta ?? 0;
    _page.value = (_page.value - delta / TaskaraMetrics.heroItemSpacing)
        .clamp(0, _lastIndex.toDouble());
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final page = _page.value;
    final target = switch (velocity) {
      < -_flingVelocity => page.floor() + 1,
      > _flingVelocity => page.ceil() - 1,
      _ => page.round(),
    }
        .clamp(0, _lastIndex);
    _settle(target, -velocity / TaskaraMetrics.heroItemSpacing);
  }

  void _settle(int target, [double velocity = 0]) {
    final to = target.toDouble();
    _page
        .animateWith(SpringSimulation(_settleSpring, _page.value, to, velocity))
        .whenCompleteOrCancel(() {
      if (mounted && !_page.isAnimating) _page.value = to;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        TaskaraMetrics.screenMarginCard,
        TaskaraMetrics.heroTopGap,
        TaskaraMetrics.screenMarginCard,
        0,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final (begin, end) = heroGradientLine(
            TaskaraTokens.heroGradientAngle,
            Size(constraints.maxWidth, TaskaraMetrics.heroHeight),
          );
          return DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(TaskaraMetrics.radiusHero),
              gradient: LinearGradient(
                begin: begin,
                end: end,
                colors: [tokens.heroTop, tokens.heroBottom],
              ),
              boxShadow: [
                for (final shadow in tokens.heroShadow)
                  taskaraShadow(
                    x: shadow.offset.dx,
                    y: shadow.offset.dy,
                    blur: shadow.blurRadius, // tokens hold the CSS blur value
                    color: shadow.color,
                  ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.only(
                top: TaskaraMetrics.heroPaddingTop,
                bottom: TaskaraMetrics.heroPaddingBottom,
              ),
              child: AnimatedBuilder(
                animation: _page,
                builder: (context, _) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _stage(constraints.maxWidth),
                    const SizedBox(height: TaskaraMetrics.heroDotsGap),
                    _PageDots(
                      count: widget.items.length,
                      active: _page.value.round(),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _stage(double width) {
    final page = _page.value;
    final current = page.round();
    final centreLeft = (width - TaskaraMetrics.heroItemWidth) / 2;

    return Semantics(
      container: true,
      value: '${current + 1} of ${widget.items.length}',
      onIncrease: current < _lastIndex ? () => _settle(current + 1) : null,
      onDecrease: current > 0 ? () => _settle(current - 1) : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: _onDragStart,
        onHorizontalDragUpdate: _onDragUpdate,
        onHorizontalDragEnd: _onDragEnd,
        onHorizontalDragCancel: () => _settle(_page.value.round()),
        child: SizedBox(
          width: width,
          height: TaskaraMetrics.heroStageHeight,
          child: ClipRect(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (final (index, item) in widget.items.indexed)
                  if ((index - page).abs() < 2)
                    _positioned(item, index - page, centreLeft, index),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Places an item [offset] items away from the centre: 0 at rest in the
  /// middle, ±1 resting as a neighbour, anything between while moving.
  Widget _positioned(
    HeroCarouselItem item,
    double offset,
    double centreLeft,
    int index,
  ) {
    final towardsNeighbour = offset.abs().clamp(0.0, 1.0);
    final tilt = offset.clamp(-1.0, 1.0) * TaskaraMetrics.heroNeighbourTilt;

    return Positioned(
      key: ValueKey(index),
      left: centreLeft + offset * TaskaraMetrics.heroItemSpacing,
      top: towardsNeighbour * TaskaraMetrics.heroNeighbourDrop,
      width: TaskaraMetrics.heroItemWidth,
      child: Opacity(
        opacity: 1 - towardsNeighbour * (1 - TaskaraMetrics.heroNeighbourOpacity),
        child: Transform.rotate(
          angle: tilt * math.pi / 180,
          // Only the item nearest the centre takes taps and is announced.
          child: IgnorePointer(
            ignoring: offset.abs() >= 0.5,
            child: ExcludeSemantics(
              excluding: offset.abs() >= 0.5,
              // Artworks play when they first become the centre item.
              child: HeroItemScope(
                isCentre: offset.abs() < 0.5,
                child: _HeroItemView(item: item),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Where CSS `linear-gradient(<degrees>deg, ...)` starts and ends in [size].
(Alignment, Alignment) heroGradientLine(double degrees, Size size) {
  final radians = degrees * math.pi / 180;
  final dx = math.sin(radians);
  final dy = -math.cos(radians);
  final length = (size.width * dx).abs() + (size.height * dy).abs();
  final end = Alignment(dx * length / size.width, dy * length / size.height);
  return (-end, end);
}

/// Art area, then the title and subtitle with the trailing control.
class _HeroItemView extends StatelessWidget {
  const _HeroItemView({required this.item});

  final HeroCarouselItem item;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: TaskaraMetrics.heroItemPadding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: TaskaraMetrics.heroArtWidth,
            height: TaskaraMetrics.heroArtHeight,
            child: item.art,
          ),
          const SizedBox(height: TaskaraMetrics.heroArtTitleGap),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: TaskaraMetrics.heroTitleRowInset,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TaskaraText.heroCardTitle
                            .copyWith(color: TaskaraAccents.heroText),
                      ),
                      const SizedBox(
                        height: TaskaraMetrics.heroTitleSubtitleGap,
                      ),
                      Text(
                        item.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TaskaraText.meta
                            .copyWith(color: TaskaraAccents.heroTextSecondary),
                      ),
                    ],
                  ),
                ),
                item.trailing,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A dot for each item; the centre item's is solid.
class _PageDots extends StatelessWidget {
  const _PageDots({required this.count, required this.active});

  final int count;
  final int active;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) const SizedBox(width: TaskaraMetrics.heroDotSpacing),
            Container(
              width: TaskaraMetrics.heroDotSize,
              height: TaskaraMetrics.heroDotSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i == active
                    ? TaskaraAccents.heroText
                    : TaskaraAccents.heroText.withValues(
                        alpha: TaskaraMetrics.heroDotInactiveOpacity,
                      ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The round arrow chip on the right of a hero item's title row. Without
/// [onTap] it is drawn the same but does nothing.
class HeroArrowChip extends StatelessWidget {
  const HeroArrowChip({super.key, this.onTap, required this.label});

  final VoidCallback? onTap;

  /// What a tap opens, for screen readers.
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: _chip(),
      ),
    );
  }

  Widget _chip() {
    return Container(
      width: TaskaraMetrics.heroArrowChipSize,
      height: TaskaraMetrics.heroArrowChipSize,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: TaskaraAccents.heroText
            .withValues(alpha: TaskaraMetrics.heroArrowChipFillOpacity),
      ),
      child: CustomPaint(
        size: const Size.square(TaskaraMetrics.heroArrowIconSize),
        painter: _ArrowPainter(),
      ),
    );
  }
}

/// The mockup's arrow, `M5 12h14M13 6l6 6-6 6` in a 24 x 24 box.
class _ArrowPainter extends CustomPainter {
  static const double _box = 24;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / _box;
    canvas.scale(scale);
    canvas.drawPath(
      Path()
        ..moveTo(5, 12)
        ..lineTo(19, 12)
        ..moveTo(13, 6)
        ..lineTo(19, 12)
        ..lineTo(13, 18),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = TaskaraMetrics.heroArrowIconStroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = TaskaraAccents.heroText,
    );
  }

  @override
  bool shouldRepaint(_ArrowPainter old) => false;
}
