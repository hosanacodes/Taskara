// The parts a sheet is built from, each drawn from the task detail mockups.

import 'package:flutter/material.dart';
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
  reopen('<path d="M3 12a9 9 0 1 0 3-6.7"/><path d="M3 4v5h5"/>');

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
/// colour. Decoration only.
class SheetArtTile extends StatelessWidget {
  const SheetArtTile({super.key, required this.kind, required this.color});

  final CategoryArtKind kind;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return ExcludeSemantics(
      child: Container(
        width: TaskaraMetrics.sheetTileSize,
        height: TaskaraMetrics.sheetTileSize,
        decoration: BoxDecoration(
          color: tokens.thumbSolid,
          borderRadius: BorderRadius.circular(TaskaraMetrics.sheetTileRadius),
          boxShadow: taskaraTileShadows(tokens),
        ),
        foregroundDecoration: _TileBand(color),
        // The art sits in the middle of what the band leaves.
        padding: const EdgeInsets.only(top: TaskaraMetrics.sheetTileBand),
        alignment: Alignment.center,
        child: SizedBox(
          width: TaskaraMetrics.sheetArtWidth,
          height: TaskaraMetrics.sheetArtHeight,
          child: FittedBox(child: CategoryArt(kind: kind, color: color)),
        ),
      ),
    );
  }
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
  const TagPill({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Container(
      height: TaskaraMetrics.tagPillHeight +
          TaskaraMetrics.buttonBorderWidth * 2,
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

/// A sheet's action button, with an icon before its label: indigo with a
/// shadow, or frosted like a section card.
class SheetActionButton extends StatelessWidget {
  /// The indigo look, for the action that moves the task on.
  const SheetActionButton.primary({
    super.key,
    this.icon,
    required this.label,
    required this.onTap,
  }) : _primary = true;

  /// The frosted look. Its border lies outside the button's height.
  const SheetActionButton.frosted({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  }) : _primary = false;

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
