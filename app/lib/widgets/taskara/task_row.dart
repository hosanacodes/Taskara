import 'package:flutter/material.dart';

import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_text.dart';
import '../../theme/taskara_tokens.dart';

/// Tells a task row whether another row sits above it in its card. The row
/// then draws the hairline between them itself, so the hairline folds away with
/// the row when it is completed.
class RowSeparatorScope extends InheritedWidget {
  const RowSeparatorScope({
    super.key,
    required this.separated,
    required super.child,
  });

  final bool separated;

  /// Whether the row under [context] has one above it.
  static bool of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<RowSeparatorScope>()
          ?.separated ??
      false;

  @override
  bool updateShouldNotify(RowSeparatorScope old) =>
      old.separated != separated;
}

/// The hairline between two rows of a card.
class RowSeparator extends StatelessWidget {
  const RowSeparator({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Container(
      height: TaskaraMetrics.sectionDividerHeight,
      margin: const EdgeInsets.only(left: TaskaraMetrics.sectionDividerInset),
      color: tokens.btnline,
    );
  }
}

/// Fades [child] out while its height folds to nothing, as [progress] goes
/// from 0 (as it is) to 1 (gone). The row below moves up with it.
///
/// Nothing is clipped until it starts to fold, so a tile's shadow, which
/// reaches past the row, is not cut off at rest.
class FoldAway extends StatelessWidget {
  const FoldAway({super.key, required this.progress, required this.child});

  final Animation<double> progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: progress,
      child: child,
      builder: (context, child) {
        final folded = progress.value.clamp(0.0, 1.0);
        return ClipRect(
          clipBehavior: folded == 0 ? Clip.none : Clip.hardEdge,
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: 1 - folded,
            child: Opacity(opacity: 1 - folded, child: child),
          ),
        );
      },
    );
  }
}

/// One task in a section card: tile, title over two muted lines, then a
/// trailing control. Each line of text is cut off with an ellipsis.
///
/// While [strike] runs from 0 to 1 a line draws across the title from left to
/// right, in the title's colour, and the title and the meta lines dim. The
/// caller runs it; null means the row does not animate.
class TaskaraTaskRow extends StatelessWidget {
  const TaskaraTaskRow({
    super.key,
    required this.tile,
    required this.title,
    required this.firstMeta,
    required this.secondMeta,
    required this.trailing,
    this.strike,
    this.titleSpan,
  });

  final Widget tile;
  final String title;
  final String firstMeta;
  final String secondMeta;
  final Widget trailing;
  final Animation<double>? strike;

  /// The title as rich text, shown in place of [title]; its words must be the
  /// same. Such a row dims as a whole, the strike line with it, because the
  /// span's own colours would not dim one by one.
  final InlineSpan? titleSpan;

  @override
  Widget build(BuildContext context) {
    final strike = this.strike;

    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: TaskaraMetrics.taskRowVerticalPadding,
      ),
      child: Row(
        children: [
          tile,
          const SizedBox(width: TaskaraMetrics.taskRowGap),
          Expanded(
            child: strike == null
                ? _text(context, 0)
                : AnimatedBuilder(
                    animation: strike,
                    builder: (context, _) => _text(context, strike.value),
                  ),
          ),
          const SizedBox(width: TaskaraMetrics.taskRowGap),
          trailing,
        ],
      ),
    );
  }

  /// The three lines, [struck] of the way through being struck out.
  Widget _text(BuildContext context, double struck) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final dim = 1 - (1 - TaskaraMetrics.motionCompleteDimOpacity) * struck;
    final titleSpan = this.titleSpan;
    final colorDim = titleSpan == null ? dim : 1.0;
    Color dimmed(Color color) => color.withValues(alpha: color.a * colorDim);

    final titleStyle = TaskaraText.rowTitle.copyWith(color: dimmed(tokens.ink));
    final metaStyle = TaskaraText.meta.copyWith(color: dimmed(tokens.mut2));

    Widget line(String text, TextStyle style) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }

    // Its own width times [struck]: the line grows from the left end of the
    // title to the right end.
    Widget struckCopy() {
      return ClipRect(
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: struck,
          // The text is clear: only the strike-through shows, in the full
          // title colour.
          child: line(
            title,
            titleStyle.copyWith(
              color: tokens.ink.withValues(alpha: 0),
              decoration: TextDecoration.lineThrough,
              decorationColor: tokens.ink,
              decorationThickness: TaskaraMetrics.taskRowStrikeThickness,
            ),
          ),
        ),
      );
    }

    final lines = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            if (titleSpan == null)
              line(title, titleStyle)
            else
              Text.rich(
                titleSpan,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: titleStyle,
              ),
            if (struck > 0)
              Positioned(
                left: 0,
                top: 0,
                // A rich title's line stops where the title is cut off.
                right: titleSpan == null ? null : 0,
                child: ExcludeSemantics(
                  child: titleSpan == null
                      ? struckCopy()
                      : Align(
                          alignment: Alignment.centerLeft,
                          child: struckCopy(),
                        ),
                ),
              ),
          ],
        ),
        const SizedBox(height: TaskaraMetrics.taskRowLineGap),
        line(firstMeta, metaStyle),
        const SizedBox(height: TaskaraMetrics.taskRowLineGap),
        line(secondMeta, metaStyle),
      ],
    );

    if (titleSpan == null) return lines;
    return Opacity(opacity: dim, child: lines);
  }
}
