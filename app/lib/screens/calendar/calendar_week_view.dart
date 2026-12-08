import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
// Only the formatter: intl has a TextDirection of its own.
import 'package:intl/intl.dart' show DateFormat;

import '../../models/calendar_data.dart';
import '../../models/category.dart';
import '../../providers/auth_providers.dart';
import '../../providers/calendar_providers.dart';
import '../../providers/category_providers.dart';
import '../../providers/task_providers.dart';
import '../../router/app_router.dart' show AppRoutes;
import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_tokens.dart';
import '../../widgets/taskara/calendar/calendar_empty.dart';
import '../../widgets/taskara/calendar/calendar_morph.dart';
import '../../widgets/taskara/calendar/week_hero.dart';
import '../../widgets/taskara/calendar/week_rows.dart';
import '../../widgets/taskara/frosted_card.dart';
import '../../widgets/taskara/motion/taskara_motion.dart';
import '../dashboard/dashboard_screen.dart' show TasksErrorCard;
import '../task/task_form_sheet.dart';

/// The Calendar's Week view: a hero with the week's totals and a bar for each
/// day, and under it a frosted sheet with a row of tasks for each day. A week
/// without entries has one indigo block in place of both.
///
/// Both come from one result, the Monday to Sunday week holding the selected
/// day. The view sits in the Calendar screen, which gives it the background and
/// the header.
class CalendarWeekView extends ConsumerStatefulWidget {
  const CalendarWeekView({super.key});

  @override
  ConsumerState<CalendarWeekView> createState() => _CalendarWeekViewState();
}

/// A week as the view draws it.
typedef _Week = ({CalendarRange range, List<CalendarDay> days});

class _CalendarWeekViewState extends ConsumerState<CalendarWeekView> {
  /// The week on screen, or null. It stays there while the next one loads, so
  /// nothing empties for a moment between two weeks.
  _Week? _shown;

  @override
  Widget build(BuildContext context) {
    final selected = ref.watch(calendarSelectedDayProvider);
    final range = calendarWeekRange(selected);
    final week = ref.watch(calendarDaysProvider(range));
    final today = DateUtils.dateOnly(ref.watch(dashboardClockProvider));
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
            ? (range: range, days: known)
            : _shown;
    _shown = shown;
    final days = shown?.days;
    final shownRange = shown?.range ?? range;
    // The dashboard's memory of what has animated, so the hero's bars do not
    // grow again when the Calendar is opened on the same week once more.
    final motion = ref.watch(
      dashboardMotionProvider(ref.watch(currentUserIdProvider) ?? 'guest'),
    );

    if (days != null && days.every((day) => day.entries.isEmpty)) {
      return MediaQuery.withClampedTextScaling(
        minScaleFactor: TaskaraMetrics.minTextScale,
        maxScaleFactor: TaskaraMetrics.maxTextScale,
        child: _Empty(
          range: shownRange,
          onSwipe: (weeks) => _select(
            DateTime(
              selected.year,
              selected.month,
              selected.day + weeks * DateTime.daysPerWeek,
            ),
          ),
          onAdd: () => showTaskFormSheet(
            context,
            initialDueDate: ref.read(calendarSelectedDayProvider),
          ),
        ),
      );
    }

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: TaskaraMetrics.minTextScale,
      maxScaleFactor: TaskaraMetrics.maxTextScale,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DashboardMotionScope(
            memory: motion,
            child: WeekHero(
              range: shownRange,
              days: days,
              today: today,
              onSwipe: (shift) => _select(
                DateTime(selected.year, selected.month, selected.day + shift),
              ),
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
                          TaskaraMetrics.calendarWeekSheetTop,
                          TaskaraMetrics.screenMarginCard,
                          0,
                        ),
                        child: TasksErrorCard(),
                      ),
                    ),
                  )
                : days == null
                    ? const SizedBox.shrink()
                    : CalendarMorphBelow(
                        child: _Sheet(
                          // Each week starts at its first row and first chip.
                          key: ValueKey(shownRange.first),
                          child: WeekRows(
                            days: days,
                            today: today,
                            categories: categories,
                            onOpenDay: (date) {
                              _select(date);
                              context.go(AppRoutes.calendarDay);
                            },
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

/// The block for a week without entries, where the hero stands. It scrolls
/// where the screen is too short for it.
class _Empty extends StatelessWidget {
  const _Empty({
    required this.range,
    required this.onSwipe,
    required this.onAdd,
  });

  final CalendarRange range;

  /// Move by this many weeks, one either way.
  final ValueChanged<int> onSwipe;

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    // The hero's own format.
    final date = DateFormat('d MMM');

    return ClipRect(
      clipper: const _BelowHeader(),
      child: SingleChildScrollView(
        // The block's shadow reaches up into the gap under the header.
        clipBehavior: Clip.none,
        padding: EdgeInsets.fromLTRB(
          TaskaraMetrics.screenMarginCard,
          0,
          TaskaraMetrics.screenMarginCard,
          TaskaraMetrics.fabClearance(context),
        ),
        child: CalendarEmptyBlock(
          padding: TaskaraMetrics.calendarEmptyWeekPadding,
          onSwipe: onSwipe,
          child: CalendarEmptyMessage(
            art: const EmptyWeekArt(),
            title: 'A clear week',
            line: 'Nothing planned from ${date.format(range.first)} to '
                '${date.format(range.last)}. Add a task and it shows up on '
                'its day.',
            onAdd: onAdd,
          ),
        ),
      ),
    );
  }
}

/// Cuts the page off at the header's lower edge, a gap above the view.
class _BelowHeader extends CustomClipper<Rect> {
  const _BelowHeader();

  @override
  Rect getClip(Size size) => Rect.fromLTRB(
        0,
        -TaskaraMetrics.calendarHeaderBottomGap,
        size.width,
        size.height,
      );

  @override
  bool shouldReclip(_BelowHeader old) => false;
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
