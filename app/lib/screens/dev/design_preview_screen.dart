import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_text.dart';
import '../../theme/taskara_tokens.dart';
import '../../widgets/taskara/complete_circle.dart';
import '../../widgets/taskara/section_card.dart';
import '../../widgets/taskara/task_row.dart';
import '../../widgets/taskara/task_tiles.dart';
import '../../widgets/taskara/taskara_background.dart';
import '../../widgets/taskara/taskara_icon_buttons.dart';

// Icon shapes copied from dashboard-light.html (24 x 24 view box).
const String _syncedShapes =
    '<path d="M7 18a4 4 0 010-8 5.5 5.5 0 0110.6 1.5A3.3 3.3 0 0117 18z"/>'
    '<path d="M9.5 13.5l2 2 3.5-3.5"/>';
const String _accountShapes = '<circle cx="12" cy="8.5" r="3.6"/>'
    '<path d="M5 20c.6-3.6 3.6-5.6 7-5.6s6.4 2 7 5.6"/>';

/// Debug-only page that shows the redesign building blocks where the dashboard
/// mockup puts them. The sample text is the mockup's.
///
/// It ignores the device's font size setting, so it can be compared with the
/// mockup.
class DesignPreviewScreen extends StatelessWidget {
  const DesignPreviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return MediaQuery.withNoTextScaling(
      child: TaskaraBackground(
        child: Material(
          type: MaterialType.transparency,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Header(tokens: tokens),
                // Left empty for the hero.
                const SizedBox(
                  height: TaskaraMetrics.heroTopGap + TaskaraMetrics.heroHeight,
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    TaskaraMetrics.screenMarginCard,
                    TaskaraMetrics.cardGap,
                    TaskaraMetrics.screenMarginCard,
                    // Lets the last card scroll clear of the navigation bar.
                    TaskaraMetrics.cardGap +
                        MediaQuery.paddingOf(context).bottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _OverdueCard(tokens: tokens),
                      const SizedBox(height: TaskaraMetrics.cardGap),
                      _TodayCard(tokens: tokens),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.tokens});

  final TaskaraTokens tokens;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        TaskaraMetrics.screenMarginHeader,
        TaskaraMetrics.headerTopPadding,
        TaskaraMetrics.screenMarginHeader,
        0,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Good morning, Eword',
                  softWrap: false,
                  overflow: TextOverflow.visible,
                  style: TaskaraText.greeting.copyWith(color: tokens.ink),
                ),
                const SizedBox(height: TaskaraMetrics.greetingDateGap),
                Text(
                  'Monday, 30 November',
                  style: TaskaraText.greetingDate.copyWith(color: tokens.mut),
                ),
              ],
            ),
          ),
          HeaderIconButton(
            onTap: () {},
            icon: const _OutlineIcon(
              _syncedShapes,
              size: TaskaraMetrics.headerIconSize,
              strokeWidth: 1.8,
              label: 'Synced just now',
            ),
          ),
          const SizedBox(width: TaskaraMetrics.headerButtonGap),
          HeaderIconButton(
            onTap: () {},
            icon: const _OutlineIcon(
              _accountShapes,
              size: TaskaraMetrics.headerIconSize,
              strokeWidth: 1.8,
              label: 'Account',
            ),
          ),
        ],
      ),
    );
  }
}

class _OverdueCard extends StatelessWidget {
  const _OverdueCard({required this.tokens});

  final TaskaraTokens tokens;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: 'Overdue',
      onArrowTap: () {},
      rows: [
        TaskaraTaskRow(
          tile: const CalendarTile(),
          title: 'Submit tax documents',
          firstMeta: 'Finance',
          secondMeta: '2 days overdue',
          trailing: CompleteCircle(color: tokens.red, onTap: () {}),
        ),
        TaskaraTaskRow(
          tile: const CalendarTile(alternate: true),
          title: 'Reply to landlord',
          firstMeta: 'Home',
          secondMeta: '1 day overdue',
          trailing: CompleteCircle(color: tokens.red, onTap: () {}),
        ),
      ],
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.tokens});

  final TaskaraTokens tokens;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: 'Today',
      onArrowTap: () {},
      rows: [
        TaskaraTaskRow(
          tile: const ListTileArt(),
          title: 'Prepare client proposal',
          firstMeta: 'Work',
          secondMeta: 'Today, 10:00',
          trailing: CompleteCircle(color: tokens.amb, onTap: () {}),
        ),
      ],
    );
  }
}

/// A mockup line icon, stroked in the surrounding [IconTheme] colour.
class _OutlineIcon extends StatelessWidget {
  const _OutlineIcon(
    this.shapes, {
    required this.size,
    required this.strokeWidth,
    required this.label,
  });

  final String shapes;
  final double size;
  final double strokeWidth;
  final String label;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.string(
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" '
      'stroke-width="$strokeWidth" stroke-linecap="round" '
      'stroke-linejoin="round">$shapes</svg>',
      width: size,
      height: size,
      theme: SvgTheme(currentColor: IconTheme.of(context).color!),
      semanticsLabel: label,
    );
  }
}
