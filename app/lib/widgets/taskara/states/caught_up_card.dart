import 'package:flutter/material.dart';

import 'package:taskara/theme/taskara_metrics.dart';
import 'package:taskara/theme/taskara_text.dart';
import 'package:taskara/theme/taskara_tokens.dart';
import 'package:taskara/widgets/taskara/frosted_card.dart';
import 'package:taskara/widgets/taskara/states/caught_up_art.dart';

/// The compact caught-up card: the ticked-cards art beside a title and one
/// line.
class CaughtUpCard extends StatelessWidget {
  const CaughtUpCard({super.key, required this.title, required this.line});

  /// Such as "You're all caught up".
  final String title;

  /// What is under the title, such as "Nothing overdue, and nothing left for
  /// today."
  final String line;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return FrostedCard(
      padding: TaskaraMetrics.caughtUpCardPadding,
      child: Row(
        children: [
          const CaughtUpArt(),
          const SizedBox(width: TaskaraMetrics.caughtUpArtTextGap),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TaskaraText.sectionTitle.copyWith(color: tokens.ink),
                ),
                const SizedBox(height: TaskaraMetrics.caughtUpTitleLineGap),
                Text(
                  line,
                  style: TaskaraText.meta.copyWith(
                    fontSize: 13.5,
                    height: 1.4,
                    color: tokens.mut,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
