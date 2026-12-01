import 'package:flutter/material.dart';

import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_text.dart';
import '../../theme/taskara_tokens.dart';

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
