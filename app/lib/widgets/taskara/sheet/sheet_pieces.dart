// The parts a sheet is built from, drawn from the task detail and task form
// mockups.

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../theme/taskara_metrics.dart';
import '../../../theme/taskara_text.dart';
import '../../../theme/taskara_tokens.dart';
import '../calendar/category_art.dart';
import '../frosted_card.dart';
import '../task_tiles.dart' show taskaraTileShadows;
import '../taskara_shadow.dart';

/// The line icons of a sheet, as SVG elements in a 24 x 24 view box.
enum SheetIconKind {
  pencil(
    '<path d="M4 20h4L19 9a2.8 2.8 0 0 0-4-4L4 16v4z"/>'
    '<path d="M13.5 6.5l4 4"/>',
  ),
  bin(
    '<path d="M4 7h16"/><path d="M9 7V4h6v3"/>'
    '<path d="M6.5 7l1 13h9l1-13"/>',
  ),
  play(
    '<circle cx="12" cy="12" r="9"/>'
    '<path d="M10.5 8.5l5 3.5-5 3.5z" fill="currentColor"/>',
  ),
  tick('<path d="M5 12.5l4.5 4.5L19 7.5"/>'),
  plus('<path d="M12 5v14M5 12h14"/>'),
  reopen('<path d="M3 12a9 9 0 1 0 3-6.7"/><path d="M3 4v5h5"/>'),
  close('<path d="M6 6l12 12M18 6L6 18"/>'),
  chevronDown('<path d="M6 9l6 6 6-6"/>');

  const SheetIconKind(this.shapes);

  final String shapes;
}

/// A mockup line icon, stroked in the surrounding [IconTheme] colour.
class SheetIcon extends StatelessWidget {
  const SheetIcon(
    this.kind, {
    super.key,
    this.size = TaskaraMetrics.sheetIconSize,
    this.strokeWidth = TaskaraMetrics.sheetIconStroke,
    this.label,
  });

  final SheetIconKind kind;
  final double size;
  final double strokeWidth;

  /// What a screen reader says; decoration only when null.
  final String? label;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.string(
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" '
      'stroke-width="$strokeWidth" stroke-linecap="round" '
      'stroke-linejoin="round">${kind.shapes}</svg>',
      width: size,
      height: size,
      theme: SvgTheme(currentColor: IconTheme.of(context).color!),
      semanticsLabel: label,
      excludeFromSemantics: label == null,
    );
  }
}

/// A bare icon button in a sheet's header: the glyph alone, in a square tap
/// area with round press feedback.
class SheetIconButton extends StatelessWidget {
  const SheetIconButton({super.key, required this.icon, required this.onTap});

  final Widget icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Semantics(
      button: true,
      child: SizedBox.square(
        dimension: TaskaraMetrics.sheetIconTapSize,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: Center(
              child: IconTheme.merge(
                data: IconThemeData(color: tokens.ink),
                child: icon,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The tile at the top of a sheet: a category's art under a band of its
/// colour, or on a soft tint of it for an event. Decoration only.
class SheetArtTile extends StatelessWidget {
  const SheetArtTile({
    super.key,
    required CategoryArtKind this.kind,
    required Color this.color,
    this.tinted = false,
  });

  /// For no category: grey lines under a faint band, or on a grey tint.
  const SheetArtTile.empty({super.key, this.tinted = false})
      : kind = null,
        color = null;

  final CategoryArtKind? kind;
  final Color? color;

  /// Filled and bordered with the colour, in place of the band and shadow.
  final bool tinted;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final kind = this.kind;
    final color = this.color;
    final tint = color ?? tokens.mut2;

    return ExcludeSemantics(
      child: Container(
        width: TaskaraMetrics.sheetTileSize,
        height: TaskaraMetrics.sheetTileSize,
        decoration: BoxDecoration(
          color: tinted
              ? Color.alphaBlend(
                  tint.withValues(alpha: TaskaraMetrics.sheetTileTintOpacity),
                  tokens.thumbSolid,
                )
              : tokens.thumbSolid,
          borderRadius: BorderRadius.circular(TaskaraMetrics.sheetTileRadius),
          border: tinted
              ? Border.all(
                  color: tint.withValues(
                    alpha: TaskaraMetrics.sheetTileTintBorderOpacity,
                  ),
                  width: TaskaraMetrics.buttonBorderWidth,
                )
              : null,
          boxShadow: tinted ? null : taskaraTileShadows(tokens),
        ),
        foregroundDecoration:
            tinted ? null : _TileBand(color ?? tokens.btnline),
        // The art sits in the middle of what the band leaves.
        padding: tinted
            ? null
            : const EdgeInsets.only(top: TaskaraMetrics.sheetTileBand),
        alignment: Alignment.center,
        child: SizedBox(
          width: TaskaraMetrics.sheetArtWidth,
          height: TaskaraMetrics.sheetArtHeight,
          child: FittedBox(
            child: kind == null || color == null
                ? CustomPaint(
                    size: const Size(
                      TaskaraMetrics.calendarArtWidth,
                      TaskaraMetrics.calendarArtHeight,
                    ),
                    painter: _EmptyArtPainter(tokens.ink),
                  )
                : CategoryArt(kind: kind, color: color),
          ),
        ),
      ),
    );
  }
}

/// A bar over two bulleted lines, all in faint [ink], in the 34 x 30 box the
/// category pictures use.
class _EmptyArtPainter extends CustomPainter {
  const _EmptyArtPainter(this.ink);

  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final strong = Paint()
      ..color = ink.withValues(alpha: TaskaraMetrics.taskFormArtStrongOpacity);
    final faint = Paint()
      ..color = ink.withValues(alpha: TaskaraMetrics.taskFormArtFaintOpacity);

    void bar(double x, double y, double width, double height, Paint paint) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, width, height),
          Radius.circular(height / 2),
        ),
        paint,
      );
    }

    bar(1, 3, 16, 4, strong);
    canvas.drawCircle(const Offset(3, 15), 2, strong);
    bar(9, 13.5, 22, 3, faint);
    canvas.drawCircle(const Offset(3, 24), 2, strong);
    bar(9, 22.5, 15, 3, faint);
  }

  @override
  bool shouldRepaint(_EmptyArtPainter oldDelegate) => oldDelegate.ink != ink;
}

/// Lays its child out [right] wider than the room it is given, and lets taps
/// reach the part that sticks out, as a header's icon does into the sheet's
/// side padding.
class SheetBleed extends SingleChildRenderObjectWidget {
  const SheetBleed({super.key, required this.right, required Widget super.child});

  final double right;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSheetBleed(right);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderSheetBleed).right = right;
  }
}

class _RenderSheetBleed extends RenderShiftedBox {
  _RenderSheetBleed(this._right) : super(null);

  double _right;
  set right(double value) {
    if (value == _right) return;
    _right = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final child = this.child!;
    child.layout(
      constraints.copyWith(
        minWidth: constraints.minWidth + _right,
        maxWidth: constraints.maxWidth + _right,
      ),
      parentUsesSize: true,
    );
    size = constraints.constrain(
      Size(child.size.width - _right, child.size.height),
    );
  }

  // No check against this box's own size: the child is wider.
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      hitTestChildren(result, position: position);
}

/// A top border alone, which thins out round the tile's corners as CSS draws
/// it: what a copy of the tile's outline, moved down by the band's height,
/// does not cover.
class _TileBand extends Decoration {
  const _TileBand(this.color);

  final Color color;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _TileBandPainter(color);

  @override
  bool operator ==(Object other) => other is _TileBand && other.color == color;

  @override
  int get hashCode => color.hashCode;
}

class _TileBandPainter extends BoxPainter {
  const _TileBandPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final outline = RRect.fromRectAndRadius(
      offset & configuration.size!,
      const Radius.circular(TaskaraMetrics.sheetTileRadius),
    );
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRRect(outline),
        Path()
          ..addRRect(
            outline.shift(const Offset(0, TaskaraMetrics.sheetTileBand)),
          ),
      ),
      Paint()..color = color,
    );
  }
}

/// A sub-task's circle: open, or green with a tick once done.
class SubtaskCircle extends StatelessWidget {
  const SubtaskCircle({super.key, required this.done});

  final bool done;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Container(
      width: TaskaraMetrics.subtaskCircleSize,
      height: TaskaraMetrics.subtaskCircleSize,
      alignment: Alignment.center,
      decoration: done
          ? const BoxDecoration(
              color: TaskaraAccents.green,
              shape: BoxShape.circle,
            )
          : BoxDecoration(
              color: tokens.thumbSolid,
              shape: BoxShape.circle,
              border: Border.all(
                color: tokens.amb.withValues(
                  alpha: TaskaraMetrics.completeCircleBorderOpacity,
                ),
                width: TaskaraMetrics.subtaskCircleBorderWidth,
              ),
            ),
      child: done
          ? const IconTheme(
              data: IconThemeData(color: TaskaraAccents.heroText),
              child: SheetIcon(
                SheetIconKind.tick,
                size: TaskaraMetrics.subtaskTickSize,
                strokeWidth: TaskaraMetrics.subtaskTickStroke,
              ),
            )
          : null,
    );
  }
}

/// A tag in a pill.
class TagPill extends StatelessWidget {
  const TagPill({
    super.key,
    required this.label,
    this.height = TaskaraMetrics.tagPillHeight +
        TaskaraMetrics.buttonBorderWidth * 2,
  });

  final String label;

  /// With the border.
  final double height;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(
        horizontal: TaskaraMetrics.tagPillSidePadding,
      ),
      decoration: BoxDecoration(
        color: tokens.btn,
        borderRadius: BorderRadius.circular(TaskaraMetrics.tagPillRadius),
        border: Border.all(
          color: tokens.btnline,
          width: TaskaraMetrics.buttonBorderWidth,
        ),
      ),
      child: Align(
        widthFactor: 1,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TaskaraText.tagPill.copyWith(color: tokens.mut),
        ),
      ),
    );
  }
}

/// The indigo pill of a sheet's empty states: a plus before [label].
class SheetPill extends StatelessWidget {
  const SheetPill({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final radius = BorderRadius.circular(TaskaraMetrics.sheetPillRadius);

    return Semantics(
      button: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            for (final shadow in TaskaraMetrics.sheetPillShadow)
              taskaraShadow(
                x: shadow.offset.dx,
                y: shadow.offset.dy,
                blur: shadow.blurRadius, // the metrics hold the CSS blur value
                color: shadow.color,
              ),
          ],
        ),
        child: Material(
          color: tokens.sheetAction,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              height: TaskaraMetrics.sheetPillHeight,
              padding: TaskaraMetrics.sheetPillPadding,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const IconTheme(
                    data: IconThemeData(
                      color: TaskaraAccents.primaryButtonText,
                    ),
                    child: SheetIcon(
                      SheetIconKind.plus,
                      size: TaskaraMetrics.sheetPillIconSize,
                      strokeWidth: TaskaraMetrics.sheetPillIconStroke,
                    ),
                  ),
                  const SizedBox(width: TaskaraMetrics.sheetPillIconGap),
                  Text(
                    label,
                    maxLines: 1,
                    style: TaskaraText.sheetPill.copyWith(
                      color: TaskaraAccents.primaryButtonText,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One answer in a [SheetChoiceCard]: a title over a line that says more.
typedef SheetChoice = ({String title, String line});

/// A frosted card of answers, one of them chosen: a row each, with a circle
/// on the right and a hairline between two.
class SheetChoiceCard extends StatelessWidget {
  const SheetChoiceCard({
    super.key,
    required this.choices,
    required this.selected,
    required this.onSelect,
  });

  final List<SheetChoice> choices;

  /// The place in [choices] of the chosen one.
  final int selected;

  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return FrostedCard(
      radius: TaskaraMetrics.detailCardRadius,
      blurSigma: TaskaraMetrics.sheetChoiceBlurSigma,
      padding: const EdgeInsets.symmetric(
        vertical: TaskaraMetrics.sheetChoiceCardEnds,
      ),
      // Over the card's fill, so that the press feedback shows.
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, choice) in choices.indexed) ...[
              if (index > 0)
                Container(
                  height: TaskaraMetrics.detailHairline,
                  margin: EdgeInsets.symmetric(
                    horizontal: TaskaraMetrics.sheetChoicePadding.left,
                  ),
                  color: tokens.btnline,
                ),
              _row(tokens, index, choice),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(TaskaraTokens tokens, int index, SheetChoice choice) {
    return MergeSemantics(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: index == selected,
        child: InkWell(
          onTap: () => onSelect(index),
          child: Padding(
            padding: TaskaraMetrics.sheetChoicePadding,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        choice.title,
                        style: TaskaraText.sheetChoiceTitle.copyWith(
                          color: tokens.ink,
                        ),
                      ),
                      const SizedBox(
                        height: TaskaraMetrics.sheetChoiceLineTop,
                      ),
                      Text(
                        choice.line,
                        style: TaskaraText.sheetChoiceLine.copyWith(
                          color: tokens.mut2,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: TaskaraMetrics.sheetChoiceGap),
                SheetRadio(selected: index == selected),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A choice's circle: indigo round a white middle when chosen, else a grey
/// ring. Decoration only.
class SheetRadio extends StatelessWidget {
  const SheetRadio({super.key, required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    // Fully rounded boxes, not BoxShape.circle, whose stroked circle comes out
    // thin on Android.
    final round = BorderRadius.circular(TaskaraMetrics.sheetRadioSize / 2);

    return Container(
      width: TaskaraMetrics.sheetRadioSize,
      height: TaskaraMetrics.sheetRadioSize,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: round,
        color: selected ? tokens.sheetAction : null,
        border: selected
            ? null
            : Border.all(
                color: tokens.mut2.withValues(
                  alpha: TaskaraMetrics.sheetRadioRingOpacity,
                ),
                width: TaskaraMetrics.sheetRadioRingWidth,
              ),
      ),
      child: selected
          ? Container(
              width: TaskaraMetrics.sheetRadioDotSize,
              height: TaskaraMetrics.sheetRadioDotSize,
              decoration: BoxDecoration(
                color: TaskaraAccents.primaryButtonText,
                borderRadius: round,
              ),
            )
          : null,
    );
  }
}

/// A sheet's action button, with an icon before its label: indigo with a
/// shadow, or frosted like a section card.
class SheetActionButton extends StatelessWidget {
  /// The indigo look, for the action that moves the task on.
  const SheetActionButton.primary({
    super.key,
    this.icon,
    required this.label,
    required this.onTap,
    this.flat = false,
  }) : _primary = true;

  /// The frosted look. Its border lies outside the button's height.
  const SheetActionButton.frosted({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  })  : flat = false,
        _primary = false;

  /// The indigo look without its shadow, as it is drawn while dimmed.
  final bool flat;

  /// Drawn in the label's colour, before it. Null for a label alone.
  final Widget? icon;
  final String label;

  /// Null while the button does nothing.
  final VoidCallback? onTap;

  final bool _primary;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final borderRadius = BorderRadius.circular(
      TaskaraMetrics.sheetActionRadius,
    );
    final color = _primary ? TaskaraAccents.primaryButtonText : tokens.ink;

    final face = Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: borderRadius,
        child: SizedBox(
          height: TaskaraMetrics.sheetActionHeight,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                IconTheme(data: IconThemeData(color: color), child: icon!),
                const SizedBox(width: TaskaraMetrics.sheetActionIconGap),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TaskaraText.sheetAction.copyWith(color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: onTap != null,
      child: _primary
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.sheetAction,
                borderRadius: borderRadius,
                boxShadow: [
                  if (!flat)
                    for (final shadow in tokens.auth.primaryShadow)
                      taskaraShadow(
                        x: shadow.offset.dx,
                        y: shadow.offset.dy,
                        blur: shadow.blurRadius, // tokens hold the CSS blur value
                        color: shadow.color,
                      ),
                ],
              ),
              child: face,
            )
          : FrostedCard(
              radius: TaskaraMetrics.sheetActionRadius,
              blurSigma: TaskaraMetrics.sheetActionBlurSigma,
              child: face,
            ),
    );
  }
}
