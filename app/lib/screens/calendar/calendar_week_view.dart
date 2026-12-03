import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/calendar_data.dart';
import '../../models/category.dart';
import '../../providers/calendar_providers.dart';
import '../../providers/category_providers.dart';
import '../../providers/task_providers.dart';
import '../../router/app_router.dart' show AppRoutes;
import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_tokens.dart';
import '../../widgets/taskara/calendar/week_hero.dart';
import '../../widgets/taskara/calendar/week_rows.dart';
import '../../widgets/taskara/frosted_card.dart';
import '../dashboard/dashboard_screen.dart' show TasksErrorCard;

/// The Calendar's Week view: a hero with the week's totals and a bar for each
/// day, and under it a frosted sheet with a row of tasks for each day.
///
/// Both come from one result, the Monday to Sunday week holding the selected
/// day. The view sits in [CalendarShell], which gives it the background and the
/// header.
class CalendarWeekView extends ConsumerWidget {
  const CalendarWeekView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(calendarSelectedDayProvider);
    final range = calendarWeekRange(selected);
    final week = ref.watch(calendarDaysProvider(range));
    final today = DateUtils.dateOnly(ref.watch(dashboardClockProvider));
    final categories = <String, Category>{
      for (final category
          in ref.watch(categoriesProvider).value ?? const <Category>[])
        category.id: category,
    };
    final days = week.value;

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: TaskaraMetrics.minTextScale,
      maxScaleFactor: TaskaraMetrics.maxTextScale,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WeekHero(
            range: range,
            days: days,
            today: today,
            onSwipe: (shift) => _select(
              ref,
              DateTime(selected.year, selected.month, selected.day + shift),
            ),
          ),
          Expanded(
            child: week.hasError
                ? const Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        TaskaraMetrics.screenMarginCard,
                        TaskaraMetrics.calendarWeekSheetTop,
                        TaskaraMetrics.screenMarginCard,
                        0,
                      ),
                      child: TasksErrorCard(),
                    ),
                  )
                : days == null
                    ? const SizedBox.shrink()
                    : _Sheet(
                        // Each week starts at its first row and first chip.
                        key: ValueKey(range.first),
                        child: WeekRows(
                          days: days,
                          today: today,
                          categories: categories,
                          onOpenDay: (date) {
                            _select(ref, date);
                            context.go(AppRoutes.calendarDay);
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  /// Selects [date], kept within the days the Calendar can hold.
  void _select(WidgetRef ref, DateTime date) {
    final day = date.isBefore(calendarFirstDay)
        ? calendarFirstDay
        : date.isAfter(calendarLastDay)
            ? calendarLastDay
            : date;
    ref.read(calendarSelectedDayProvider.notifier).select(day);
  }
}

/// The frosted sheet: it runs off the bottom of the screen, and its rows scroll
/// up and down inside it, under the nav bar, when they do not fit.
class _Sheet extends StatelessWidget {
  const _Sheet({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    const radius = TaskaraMetrics.radiusSectionCard;
    const border = TaskaraFrost.borderWidth;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        TaskaraMetrics.screenMarginCard,
        TaskaraMetrics.calendarWeekSheetTop,
        TaskaraMetrics.screenMarginCard,
        0,
      ),
      child: Stack(
        // The card's shadow, and its own foot, reach past the view.
        clipBehavior: Clip.none,
        children: [
          // Behind the rows rather than round them, so a card that does not
          // scroll keeps one picture of itself. Its bottom corners are off the
          // screen.
          const Positioned(
            left: 0,
            top: 0,
            right: 0,
            bottom: -radius,
            child: FrostedCard(
              blurSigma: TaskaraMetrics.calendarSheetBlurSigma,
              child: SizedBox.expand(),
            ),
          ),
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(border, border, border, 0),
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(radius - border),
                ),
                child: SingleChildScrollView(
                  padding: TaskaraMetrics.calendarWeekSheetPadding.copyWith(
                    bottom: TaskaraMetrics.fabClearance(context),
                  ),
                  child: child,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
