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
class TaskaraTaskRow extends StatelessWidget {
  const TaskaraTaskRow({
    super.key,
    required this.tile,
    required this.title,
    required this.firstMeta,
    required this.secondMeta,
    required this.trailing,
  });

  final Widget tile;
  final String title;
  final String firstMeta;
  final String secondMeta;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final metaStyle = TaskaraText.meta.copyWith(color: tokens.mut2);

    Widget line(String text, TextStyle style) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: TaskaraMetrics.taskRowVerticalPadding,
      ),
      child: Row(
        children: [
          tile,
          const SizedBox(width: TaskaraMetrics.taskRowGap),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                line(title, TaskaraText.rowTitle.copyWith(color: tokens.ink)),
                const SizedBox(height: TaskaraMetrics.taskRowLineGap),
                line(firstMeta, metaStyle),
                const SizedBox(height: TaskaraMetrics.taskRowLineGap),
                line(secondMeta, metaStyle),
              ],
            ),
          ),
          const SizedBox(width: TaskaraMetrics.taskRowGap),
          trailing,
        ],
      ),
    );
  }
}
