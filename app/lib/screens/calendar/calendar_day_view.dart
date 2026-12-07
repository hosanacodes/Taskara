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
import '../../widgets/taskara/calendar/calendar_empty.dart';
import '../../widgets/taskara/calendar/calendar_morph.dart';
import '../../widgets/taskara/calendar/day_timeline.dart';
import '../../widgets/taskara/calendar/week_strip.dart';
import '../../widgets/taskara/frosted_card.dart';
import '../dashboard/dashboard_screen.dart' show TasksErrorCard;

/// The Calendar's Day view: the selected day's week as a strip, and under it a
/// frosted sheet with that day's tasks along a timeline, or an indigo block
/// when the day has none.
///
/// Both come from one result, the week holding the selected day. The view
/// sits in the Calendar screen, which gives it the background and the header.
class CalendarDayView extends ConsumerStatefulWidget {
  const CalendarDayView({super.key});

  @override
  ConsumerState<CalendarDayView> createState() => _CalendarDayViewState();
}

/// A week as the view draws it.
typedef _Week = ({
  CalendarRange range,
  List<CalendarDay> days,
  DateTime selected,
});

class _CalendarDayViewState extends ConsumerState<CalendarDayView> {
  /// The week on screen, or null. It stays there while the next one loads.
  _Week? _shown;

  @override
  Widget build(BuildContext context) {
    final selected = ref.watch(calendarSelectedDayProvider);
    final range = calendarWeekRange(selected);
    final week = ref.watch(calendarDaysProvider(range));
    final now = ref.watch(dashboardClockProvider);
    final categories = <String, Category>{
      for (final category
          in ref.watch(categoriesProvider).value ?? const <Category>[])
        category.id: category,
    };

    // What the view draws: this week, as it is now or as it was last drawn, or
    // the week still on screen.
    final known = week.value ?? ref.watch(calendarLastDaysProvider)[range];
    final shown = week.hasError
        ? null
        : known != null
            ? (range: range, days: known, selected: selected)
            : _shown;
    _shown = shown;
    final days = shown?.days;
    final shownDay = shown?.selected ?? selected;
    final day = days?.where((day) => day.date == shownDay).firstOrNull;
    final hasBlock = !week.hasError && day != null && day.entries.isEmpty;

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: TaskaraMetrics.minTextScale,
      maxScaleFactor: TaskaraMetrics.maxTextScale,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // With tasks the day has no indigo card: on a change of view the
          // card comes out of the strip's place, and goes back into it.
          CalendarMorphFade(
            origin: !hasBlock,
            originInset: const EdgeInsets.symmetric(
              horizontal: TaskaraMetrics.screenMarginCard,
            ),
            child: WeekStrip(
              range: shown?.range ?? range,
              days: days,
              selected: shownDay,
              today: DateUtils.dateOnly(now),
              categories: categories,
              onSelect: _select,
            ),
          ),
          Expanded(
            child: week.hasError
                ? const CalendarMorphBelow(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          TaskaraMetrics.screenMarginCard,
                          TaskaraMetrics.calendarSheetTop,
                          TaskaraMetrics.screenMarginCard,
                          0,
                        ),
                        child: TasksErrorCard(),
                      ),
                    ),
                  )
                // Nothing under the strip while the first week loads.
                : day == null
                    ? const SizedBox.shrink()
                    : day.entries.isEmpty
                        ? _Empty(
                            isToday: day.date == DateUtils.dateOnly(now),
                            onAdd: () => context.push(
                              AppRoutes.taskNewDuePath(
                                ref.read(calendarSelectedDayProvider),
                              ),
                            ),
                          )
                        : CalendarMorphBelow(
                            child: _Sheet(
                              // Each day starts at the top of its own list.
                              key: ValueKey(day.date),
                              child: DayTimeline(
                                day: day,
                                categories: categories,
                                now: now,
                              ),
                            ),
                          ),
          ),
        ],
      ),
    );
  }

  /// Selects [date], kept within the days the Calendar can hold.
  void _select(DateTime date) {
    final day = date.isBefore(calendarFirstDay)
        ? calendarFirstDay
        : date.isAfter(calendarLastDay)
            ? calendarLastDay
            : date;
    ref.read(calendarSelectedDayProvider.notifier).select(day);
  }
}

/// The block for a day without entries. It scrolls where the screen is too
/// short for it.
class _Empty extends StatelessWidget {
  const _Empty({required this.isToday, required this.onAdd});

  final bool isToday;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      // On a change of view the block leaves this space for the next view's.
      clipBehavior: CalendarMorphScope.movingOf(context)
          ? Clip.none
          : Clip.hardEdge,
      padding: EdgeInsets.fromLTRB(
        TaskaraMetrics.screenMarginCard,
        TaskaraMetrics.calendarEmptyDayTop,
        TaskaraMetrics.screenMarginCard,
        TaskaraMetrics.fabClearance(context),
      ),
      child: CalendarEmptyBlock(
        padding: TaskaraMetrics.calendarEmptyDayPadding,
        child: CalendarEmptyMessage(
          art: const EmptyDayArt(),
          title: isToday ? 'Nothing planned today' : 'Nothing planned',
          line: 'A clear day. Add a task and it lands on your timeline.',
          onAdd: onAdd,
        ),
      ),
    );
  }
}

/// The frosted sheet: it runs off the bottom of the screen, and its content
/// scrolls inside it, under the nav bar.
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
        TaskaraMetrics.calendarSheetTop,
        TaskaraMetrics.screenMarginCard,
        0,
      ),
      child: Stack(
        // The card's shadow, and its own foot, reach past the view.
        clipBehavior: Clip.none,
        children: [
          // Behind the list rather than round it: a card that does not scroll
          // keeps one picture of itself, however long the day is. Its bottom
          // corners are off the screen.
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
                  padding: TaskaraMetrics.calendarSheetPadding.copyWith(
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
