import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_text.dart';
import '../../theme/taskara_tokens.dart';
import 'frosted_card.dart';
import 'taskara_icon_buttons.dart';

/// Frosted card with a title, an arrow button and rows separated by hairlines.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.title,
    required this.onArrowTap,
    required this.rows,
  });

  final String title;
  final VoidCallback onArrowTap;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return FrostedCard(
      padding: TaskaraMetrics.sectionCardPadding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: TaskaraMetrics.sectionTitleInset,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TaskaraText.sectionTitle.copyWith(color: tokens.ink),
                  ),
                ),
                CardArrowButton(
                  onTap: onArrowTap,
                  icon: _ArrowIcon(label: 'See all ${title.toLowerCase()}'),
                ),
              ],
            ),
          ),
          for (final (index, row) in rows.indexed) ...[
            if (index > 0)
              Container(
                height: TaskaraMetrics.sectionDividerHeight,
                margin: const EdgeInsets.only(
                  left: TaskaraMetrics.sectionDividerInset,
                ),
                color: tokens.btnline,
              ),
            row,
          ],
        ],
      ),
    );
  }
}

/// The mockup's arrow, stroked in the surrounding [IconTheme] colour.
class _ArrowIcon extends StatelessWidget {
  const _ArrowIcon({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.string(
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" '
      'stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M5 12h14M13 6l6 6-6 6"/>'
      '</svg>',
      width: TaskaraMetrics.cardArrowIconSize,
      height: TaskaraMetrics.cardArrowIconSize,
      theme: SvgTheme(currentColor: IconTheme.of(context).color!),
      semanticsLabel: label,
    );
  }
}
