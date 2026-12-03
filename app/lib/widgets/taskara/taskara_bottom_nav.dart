import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_text.dart';
import '../../theme/taskara_tokens.dart';
import 'frosted_card.dart';

// How the mockup paints an icon: lines for inactive items, solid for the
// active Dashboard item.
const String _lineStyle = 'fill="none" stroke="currentColor" '
    'stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"';
const String _solidStyle = 'fill="currentColor" stroke="currentColor" '
    'stroke-width="1.6" stroke-linejoin="round"';

// Labels and icon shapes copied from dashboard-light.html (24 x 24 view box).
// The mockup has solid artwork for Dashboard only, so the other items keep
// their line shapes when active.
const List<({String label, String shapes, String activeStyle})> _items = [
  (
    label: 'Dashboard',
    shapes: '<rect x="3.5" y="3.5" width="7" height="9" rx="2"/>'
        '<rect x="13.5" y="3.5" width="7" height="5" rx="2"/>'
        '<rect x="13.5" y="11.5" width="7" height="9" rx="2"/>'
        '<rect x="3.5" y="15.5" width="7" height="5" rx="2"/>',
    activeStyle: _solidStyle,
  ),
  (
    label: 'Calendar',
    shapes: '<rect x="3" y="4" width="18" height="17" rx="3"/>'
        '<path d="M8 2v4M16 2v4M3 10h18"/>',
    activeStyle: _lineStyle,
  ),
  (
    label: 'Search',
    shapes: '<circle cx="11" cy="11" r="7"/><path d="M20 20l-3.5-3.5"/>',
    activeStyle: _lineStyle,
  ),
  (
    label: 'Settings',
    shapes: '<path d="M4 7h10M18 7h2M4 17h2M10 17h10"/>'
        '<circle cx="16" cy="7" r="2"/><circle cx="8" cy="17" r="2"/>',
    activeStyle: _lineStyle,
  ),
];

/// Floating frosted navigation bar. The active item is tinted and has a pill
/// behind its icon.
///
/// It fills the width it is given; the screen decides where it floats.
class TaskaraBottomNav extends StatelessWidget {
  const TaskaraBottomNav({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  /// 0 Dashboard, 1 Calendar, 2 Search, 3 Settings.
  final int currentIndex;

  /// Called with the tapped item's index.
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: TaskaraMetrics.navBarHeight,
      // The card's recipe and corner radius are the nav bar's too; its blur and a
      // colour under the glass are its own.
      child: FrostedCard(
        blurSigma: TaskaraMetrics.navBlurSigma,
        underlay: Theme.of(context)
            .extension<TaskaraTokens>()!
            .pageBottom
            .withValues(alpha: TaskaraMetrics.navUnderlayOpacity),
        padding: const EdgeInsets.symmetric(
          horizontal: TaskaraMetrics.navBarSidePadding,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, item) in _items.indexed)
                // Lets the items narrow together on a very narrow screen.
                Flexible(
                  child: _NavButton(
                    label: item.label,
                    shapes: item.shapes,
                    activeStyle: item.activeStyle,
                    selected: index == currentIndex,
                    onTap: () => onTap(index),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One item: the icon in its pill with the label under it. The whole height of
/// the bar takes the tap.
class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.label,
    required this.shapes,
    required this.activeStyle,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String shapes;
  final String activeStyle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final color = selected ? tokens.indt : tokens.navoff;
    final labelStyle =
        selected ? TaskaraText.navLabelActive : TaskaraText.navLabelInactive;
    final style = selected ? activeStyle : _lineStyle;

    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(TaskaraMetrics.radiusNavPill),
          child: SizedBox(
            width: TaskaraMetrics.navItemWidth,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: TaskaraMetrics.navPillWidth,
                  height: TaskaraMetrics.navPillHeight,
                  alignment: Alignment.center,
                  decoration: selected
                      ? BoxDecoration(
                          color: tokens.chipind,
                          borderRadius: BorderRadius.circular(
                            TaskaraMetrics.radiusNavPill,
                          ),
                        )
                      : null,
                  child: SvgPicture.string(
                    '<svg viewBox="0 0 24 24" $style>$shapes</svg>',
                    width: TaskaraMetrics.navIconSize,
                    height: TaskaraMetrics.navIconSize,
                    theme: SvgTheme(currentColor: color),
                    excludeFromSemantics: true,
                  ),
                ),
                const SizedBox(height: TaskaraMetrics.navPillLabelGap),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: labelStyle.copyWith(color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
