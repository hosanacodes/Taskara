import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:taskara/models/dashboard_data.dart';
import 'package:taskara/providers/task_providers.dart';
import 'package:taskara/router/app_router.dart';
import 'package:taskara/screens/dashboard/dashboard_screen.dart';
import 'package:taskara/theme/taskara_metrics.dart';
import 'package:taskara/theme/taskara_text.dart';
import 'package:taskara/theme/taskara_tokens.dart';
import 'package:taskara/widgets/taskara/frosted_card.dart';
import 'package:taskara/widgets/taskara/status_bar_strip.dart';
import 'package:taskara/widgets/taskara/taskara_background.dart';
import 'package:taskara/widgets/taskara/taskara_icon_buttons.dart';

// The back arrow from the email sign-in mockup (24 x 24 view box).
const String _backShapes = '<path d="M19 12H5M11 6l-6 6 6 6"/>';

const EdgeInsets _cardMargin = EdgeInsets.fromLTRB(
  TaskaraMetrics.screenMarginCard,
  TaskaraMetrics.heroTopGap,
  TaskaraMetrics.screenMarginCard,
  0,
);

/// Every overdue task, with the rows of the dashboard's Overdue card.
class OverdueListScreen extends ConsumerWidget {
  const OverdueListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final data = ref.watch(dashboardDataProvider);

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: TaskaraMetrics.minTextScale,
      maxScaleFactor: TaskaraMetrics.maxTextScale,
      child: TaskaraBackground(
        child: Material(
          type: MaterialType.transparency,
          child: StatusBarStrip(
            child: ListView(
              padding: EdgeInsets.only(
                top: headerTopSpace(context),
                bottom: MediaQuery.paddingOf(context).bottom +
                    TaskaraMetrics.cardGap,
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: TaskaraMetrics.screenMarginHeader,
                  ),
                  child: Row(
                    children: [
                      HeaderIconButton(
                        onTap: () => context.canPop()
                            ? context.pop()
                            : context.go(AppRoutes.dashboard),
                        icon: const HeaderLineIcon(
                          _backShapes,
                          label: 'Back',
                          size: TaskaraMetrics.backIconSize,
                          strokeWidth: 2.2,
                        ),
                      ),
                      const SizedBox(width: TaskaraMetrics.headerButtonGap),
                      Expanded(
                        child: Text(
                          'Overdue',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              TaskaraText.greeting.copyWith(color: tokens.ink),
                        ),
                      ),
                    ],
                  ),
                ),
                ...data.when(
                  loading: () => const <Widget>[],
                  error: (_, __) => const [
                    Padding(padding: _cardMargin, child: TasksErrorCard()),
                  ],
                  data: (data) => [
                    if (data.overdue.isNotEmpty)
                      Padding(
                        padding: _cardMargin,
                        child: _OverdueRows(items: data.overdue),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One card holding every row, separated by hairlines.
class _OverdueRows extends StatelessWidget {
  const _OverdueRows({required this.items});

  final List<OverdueTask> items;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    const padding = TaskaraMetrics.sectionCardPadding;

    return FrostedCard(
      // With no title row, the top matches the bottom of a section card.
      padding: padding.copyWith(top: padding.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, item) in items.indexed) ...[
            if (index > 0)
              Container(
                height: TaskaraMetrics.sectionDividerHeight,
                margin: const EdgeInsets.only(
                  left: TaskaraMetrics.sectionDividerInset,
                ),
                color: tokens.btnline,
              ),
            OverdueTaskRow(
              key: ValueKey(item.task.id),
              item: item,
              alternate: index.isOdd,
            ),
          ],
        ],
      ),
    );
  }
}
