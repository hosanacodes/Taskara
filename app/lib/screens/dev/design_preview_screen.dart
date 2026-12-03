import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_text.dart';
import '../../theme/taskara_tokens.dart';
import '../../widgets/taskara/complete_circle.dart';
import '../../widgets/taskara/frosted_card.dart';
import '../../widgets/taskara/logo/taskara_logo.dart';
import '../../widgets/taskara/section_card.dart';
import '../../widgets/taskara/task_row.dart';
import '../../widgets/taskara/task_tiles.dart';
import '../../widgets/taskara/taskara_background.dart';
import '../../widgets/taskara/taskara_bottom_nav.dart';
import '../../widgets/taskara/taskara_fab.dart';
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
class DesignPreviewScreen extends StatefulWidget {
  const DesignPreviewScreen({super.key});

  @override
  State<DesignPreviewScreen> createState() => _DesignPreviewScreenState();
}

class _DesignPreviewScreenState extends State<DesignPreviewScreen> {
  /// The nav item shown as active. Tapping one changes only this page.
  int _navIndex = 0;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    // The system's gesture or navigation bar, if it covers the page.
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return MediaQuery.withNoTextScaling(
      child: TaskaraBackground(
        child: Material(
          type: MaterialType.transparency,
          child: Stack(
            children: [
              Positioned.fill(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Header(tokens: tokens),
                      // Left empty for the hero.
                      const SizedBox(
                        height: TaskaraMetrics.heroTopGap +
                            TaskaraMetrics.heroHeight,
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          TaskaraMetrics.screenMarginCard,
                          TaskaraMetrics.cardGap,
                          TaskaraMetrics.screenMarginCard,
                          // Lets the last row scroll clear of the add button,
                          // and so of the nav bar under it.
                          TaskaraMetrics.fabBottom +
                              TaskaraMetrics.fabSize +
                              TaskaraMetrics.cardGap +
                              bottomInset,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _OverdueCard(tokens: tokens),
                            const SizedBox(height: TaskaraMetrics.cardGap),
                            _TodayCard(tokens: tokens),
                            const SizedBox(height: TaskaraMetrics.cardGap),
                            _LogoCard(tokens: tokens),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: TaskaraMetrics.navBarInset,
                right: TaskaraMetrics.navBarInset,
                bottom: TaskaraMetrics.navBarInset + bottomInset,
                child: TaskaraBottomNav(
                  currentIndex: _navIndex,
                  onTap: (index) => setState(() => _navIndex = index),
                ),
              ),
              Positioned(
                right: TaskaraMetrics.fabRight,
                bottom: TaskaraMetrics.fabBottom + bottomInset,
                child: TaskaraFab(onTap: () {}),
              ),
            ],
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

/// The tile sizes on the logo sheet, large to small (the first is the splash
/// tile), and the bare mark's size.
const List<double> _tileSizes = [112, 64, 40];
const double _markSize = 96;

/// The logo: the app tile at three sizes, and the bare mark on the hero colour.
class _LogoCard extends StatelessWidget {
  const _LogoCard({required this.tokens});

  final TaskaraTokens tokens;

  @override
  Widget build(BuildContext context) {
    return FrostedCard(
      padding: TaskaraMetrics.sectionCardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Logo',
            style: TaskaraText.sectionTitle.copyWith(color: tokens.ink),
          ),
          const SizedBox(height: TaskaraMetrics.cardGap),
          Wrap(
            spacing: TaskaraMetrics.cardGap,
            runSpacing: TaskaraMetrics.cardGap,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              for (final size in _tileSizes) TaskaraLogoTile(size: size),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: tokens.heroTop,
                  borderRadius:
                      BorderRadius.circular(TaskaraMetrics.radiusRowTile),
                ),
                child: const Padding(
                  padding: EdgeInsets.all(TaskaraMetrics.heroTitleRowInset),
                  child: TaskaraLogo(size: _markSize),
                ),
              ),
            ],
          ),
          const SizedBox(height: TaskaraMetrics.cardGap),
        ],
      ),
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
