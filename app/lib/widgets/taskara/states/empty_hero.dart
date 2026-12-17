import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:taskara/theme/taskara_metrics.dart';
import 'package:taskara/theme/taskara_text.dart';
import 'package:taskara/theme/taskara_tokens.dart';
import 'package:taskara/widgets/taskara/frosted_card.dart';
import 'package:taskara/widgets/taskara/hero/hero_carousel.dart';
import 'package:taskara/widgets/taskara/motion/art_player.dart';
import 'package:taskara/widgets/taskara/states/empty_art.dart';
import 'package:taskara/widgets/taskara/task_tiles.dart';
import 'package:taskara/widgets/taskara/taskara_shadow.dart';

// The plus from the mockup's button (18 x 18 view box).
const String _plus = '<svg viewBox="0 0 18 18" fill="none" '
    'stroke="currentColor" stroke-width="2.4" stroke-linecap="round">'
    '<path d="M9 3v12M3 9h12"/>'
    '</svg>';

/// The indigo block in the hero's place when there is nothing to show in it:
/// fanned-cards art, a title, one line and a white "Add a task" button. As it
/// stands it is the state with no task at all.
class EmptyHero extends StatelessWidget {
  const EmptyHero({
    super.key,
    required this.onAdd,
    this.art = EmptyArtKind.blankTasks,
    this.title = 'No tasks yet',
    this.line = 'Add your first one and your day starts to take shape here.',
  });

  /// Called by the button. It does what the add button does.
  final VoidCallback onAdd;

  /// What the front card of the art shows.
  final EmptyArtKind art;
  final String title;
  final String line;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        TaskaraMetrics.screenMarginCard,
        TaskaraMetrics.heroTopGap,
        TaskaraMetrics.screenMarginCard,
        0,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(TaskaraMetrics.radiusHero),
          gradient: _CssLinearGradient(
            degrees: TaskaraTokens.heroGradientAngle,
            colors: [tokens.heroTop, tokens.heroBottom],
          ),
          boxShadow: [
            for (final shadow in tokens.heroShadow)
              taskaraShadow(
                x: shadow.offset.dx,
                y: shadow.offset.dy,
                blur: shadow.blurRadius, // tokens hold the CSS blur value
                color: shadow.color,
              ),
          ],
        ),
        child: Padding(
          padding: TaskaraMetrics.emptyHeroPadding,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              EmptyArt(kind: art),
              const SizedBox(height: TaskaraMetrics.emptyArtTitleGap),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TaskaraText.emptyStateTitle
                    .copyWith(color: TaskaraAccents.heroText),
              ),
              const SizedBox(height: TaskaraMetrics.emptyTitleLineGap),
              ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: TaskaraMetrics.emptyLineMaxWidth,
                ),
                child: Text(
                  line,
                  textAlign: TextAlign.center,
                  style: TaskaraText.greetingDate.copyWith(
                    height: 1.4,
                    color: TaskaraAccents.emptyHeroLine,
                  ),
                ),
              ),
              const SizedBox(height: TaskaraMetrics.emptyLineButtonGap),
              // Slides up and fades in after the art has started.
              MotionUp(
                id: 'scene.empty.button',
                delayMs: TaskaraMetrics.motionButtonDelay,
                child: AddTaskPill(onTap: onAdd),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A linear gradient at a CSS angle, laid out over whatever size it is
/// painted at. The hero's height here follows its content, so the gradient
/// line cannot be worked out ahead of the paint.
class _CssLinearGradient extends LinearGradient {
  const _CssLinearGradient({required this.degrees, required super.colors});

  final double degrees;

  @override
  Shader createShader(Rect rect, {TextDirection? textDirection}) {
    final (begin, end) = heroGradientLine(degrees, rect.size);
    return LinearGradient(begin: begin, end: end, colors: colors)
        .createShader(rect, textDirection: textDirection);
  }
}

/// The white pill: a plus and "Add a task". The dashboard's and the Calendar's
/// empty states share it.
class AddTaskPill extends StatelessWidget {
  const AddTaskPill({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(TaskaraMetrics.emptyButtonRadius);

    return Semantics(
      button: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            for (final shadow in TaskaraMetrics.emptyButtonShadow)
              taskaraShadow(
                x: shadow.offset.dx,
                y: shadow.offset.dy,
                blur: shadow.blurRadius, // the metrics hold the CSS blur value
                color: shadow.color,
              ),
          ],
        ),
        child: Material(
          color: TaskaraAccents.heroText,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              height: TaskaraMetrics.emptyButtonHeight,
              padding: TaskaraMetrics.emptyButtonPadding,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SvgPicture.string(
                    _plus,
                    width: TaskaraMetrics.emptyButtonIconSize,
                    height: TaskaraMetrics.emptyButtonIconSize,
                    theme: const SvgTheme(
                      currentColor: TaskaraAccents.heroButtonText,
                    ),
                  ),
                  const SizedBox(width: TaskaraMetrics.emptyButtonIconGap),
                  Text(
                    'Add a task',
                    style: TaskaraText.body.copyWith(
                      fontWeight: FontWeight.w700,
                      color: TaskaraAccents.heroButtonText,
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

/// "What Taskara does for you": three rows, each a tile, a title and a line.
/// Plain information: no trailing control and nothing to tap.
class EmptyFeaturesCard extends StatelessWidget {
  const EmptyFeaturesCard({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    const rows = <Widget>[
      _FeatureRow(
        tile: ListTileArt(),
        title: 'Plans your day',
        line: 'Everything due today, in one place',
      ),
      _FeatureRow(
        tile: CalendarTile(),
        title: 'Catches what slips',
        line: 'Overdue tasks rise to the top',
      ),
      _FeatureRow(
        tile: LoopTile(),
        title: 'Repeats the routine',
        line: 'Daily and weekly tasks come back',
      ),
    ];

    return FrostedCard(
      padding: TaskaraMetrics.featureCardPadding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              TaskaraMetrics.sectionTitleInset,
              0,
              TaskaraMetrics.sectionTitleInset,
              TaskaraMetrics.featureTitleBottom,
            ),
            child: Text(
              'What Taskara does for you',
              style: TaskaraText.sectionTitle.copyWith(color: tokens.ink),
            ),
          ),
          for (final (index, row) in rows.indexed) ...[
            if (index > 0)
              Container(
                height: TaskaraMetrics.sectionDividerHeight,
                margin: const EdgeInsets.only(
                  left: TaskaraMetrics.featureDividerInset,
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

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({
    required this.tile,
    required this.title,
    required this.line,
  });

  final Widget tile;
  final String title;
  final String line;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: TaskaraMetrics.featureRowVerticalPadding,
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
                Text(
                  title,
                  style: TaskaraText.rowTitle.copyWith(color: tokens.ink),
                ),
                const SizedBox(height: TaskaraMetrics.featureRowLineGap),
                Text(line, style: TaskaraText.meta.copyWith(color: tokens.mut2)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
