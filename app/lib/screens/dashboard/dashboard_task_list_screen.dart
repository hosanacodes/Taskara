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

/// The dashboard lists that open in full.
enum DashboardTaskList {
  overdue('Overdue'),
  needsAttention('Needs attention'),
  recurring('Recurring');

  const DashboardTaskList(this.title);

  final String title;
}

/// Every task of one dashboard list, with the rows of the dashboard cards.
class DashboardTaskListScreen extends ConsumerWidget {
  const DashboardTaskListScreen({super.key, required this.list});

  final DashboardTaskList list;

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
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.only(top: headerTopSpace(context)),
                  sliver: SliverToBoxAdapter(child: _header(context, tokens)),
                ),
                ...data.when(
                  loading: () => const <Widget>[],
                  error: (_, __) => const [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: _cardMargin,
                        child: TasksErrorCard(),
                      ),
                    ),
                  ],
                  data: (data) {
                    final rows = _rows(data);
                    if (rows.isEmpty) {
                      return [
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Center(
                            child: Text(
                              'Nothing here now.',
                              textAlign: TextAlign.center,
                              style: TaskaraText.body
                                  .copyWith(color: tokens.mut),
                            ),
                          ),
                        ),
                      ];
                    }
                    return [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: _cardMargin,
                          child: _RowsCard(rows: rows),
                        ),
                      ),
                    ];
                  },
                ),
                SliverPadding(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.paddingOf(context).bottom +
                        TaskaraMetrics.cardGap,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context, TaskaraTokens tokens) {
    return Padding(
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
              list.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TaskaraText.greeting.copyWith(color: tokens.ink),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _rows(DashboardData data) {
    switch (list) {
      case DashboardTaskList.overdue:
        return [
          for (final (index, item) in data.overdue.indexed)
            OverdueTaskRow(
              key: ValueKey(item.task.id),
              item: item,
              alternate: index.isOdd,
            ),
        ];
      case DashboardTaskList.needsAttention:
        final overdue = {for (final item in data.overdue) item.task.id: item};
        return [
          for (final (index, task) in data.needsAttention.indexed)
            AttentionTaskRow(
              key: ValueKey(task.id),
              task: task,
              overdue: overdue[task.id],
              alternate: index.isOdd,
            ),
        ];
      case DashboardTaskList.recurring:
        final overdue = {for (final item in data.overdue) item.task.id: item};
        return [
          for (final task in data.recurringDueSoon)
            RecurringTaskRow(
              key: ValueKey(task.id),
              task: task,
              overdue: overdue[task.id],
            ),
        ];
    }
  }
}

/// One card holding every row, separated by hairlines.
class _RowsCard extends StatelessWidget {
  const _RowsCard({required this.rows});

  final List<Widget> rows;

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
