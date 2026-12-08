import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
// Only the formatter: intl has a TextDirection of its own.
import 'package:intl/intl.dart' show DateFormat;

import '../../models/calendar_data.dart';
import '../../models/category.dart';
import '../../providers/calendar_providers.dart';
import '../../providers/category_providers.dart';
import '../../providers/task_providers.dart';
import '../../router/app_router.dart' show AppRoutes;
import '../../theme/taskara_metrics.dart';
import '../../widgets/taskara/calendar/calendar_empty.dart';
import '../../widgets/taskara/calendar/calendar_morph.dart';
import '../../widgets/taskara/calendar/month_day_card.dart';
import '../../widgets/taskara/calendar/month_grid.dart';
import '../dashboard/dashboard_screen.dart' show TasksErrorCard;
import '../task/task_form_sheet.dart';

/// The Calendar's Month view: an indigo grid of the selected day's month and,
/// under it, a frosted card with that day's tasks. The two scroll as one page,
/// under the nav bar. A month without entries has no card: its message is inside
/// the grid's block.
///
/// Both come from one result, the whole weeks that cover the month. The view
/// sits in the Calendar screen, which gives it the background and the header. Its
/// page starts level with the header, so that the grid's shadow has room above
/// it, and the view cuts itself off at the header's lower edge as it scrolls.
class CalendarMonthView extends ConsumerStatefulWidget {
  const CalendarMonthView({super.key});

  @override
  ConsumerState<CalendarMonthView> createState() => _CalendarMonthViewState();
}

/// A month as the page draws it.
typedef _Month = ({
  CalendarRange range,
  List<CalendarDay> days,
  DateTime selected,
});

class _CalendarMonthViewState extends ConsumerState<CalendarMonthView> {
  /// How far the page has scrolled.
  final ValueNotifier<double> _scrolled = ValueNotifier(0);

  /// The month on screen, or null. It stays there while the next one loads, so
  /// nothing empties for a moment between two months.
  _Month? _shown;

  @override
  void dispose() {
    _scrolled.dispose();
    super.dispose();
  }

  bool _follow(ScrollMetrics metrics, int depth) {
    if (depth == 0) _scrolled.value = metrics.pixels;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final selected = ref.watch(calendarSelectedDayProvider);
    final range = calendarMonthRange(selected);
    final month = ref.watch(calendarDaysProvider(range));
    final today = DateUtils.dateOnly(ref.watch(dashboardClockProvider));
    final categories = <String, Category>{
      for (final category
          in ref.watch(categoriesProvider).value ?? const <Category>[])
        category.id: category,
    };
    // What the page draws: this month, as it is now or as it was last drawn,
    // or the month still on screen.
    final known = month.value ?? ref.watch(calendarLastDaysProvider)[range];
    final held = month.hasError
        ? null
        : known != null
            ? (range: range, days: known, selected: selected)
            : _shown;
    _shown = held;
    final shown = held?.selected ?? selected;
    final days = held?.days;
    final day = days?.where((day) => day.date == shown).firstOrNull;
    // The leading and trailing days of the months beside it do not count.
    final empty = !month.hasError &&
        days != null &&
        days.every(
          (day) =>
              day.date.year != shown.year ||
              day.date.month != shown.month ||
              day.entries.isEmpty,
        );

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: TaskaraMetrics.minTextScale,
      maxScaleFactor: TaskaraMetrics.maxTextScale,
      child: ClipRect(
        clipper: _BelowHeader(_scrolled),
        // The offset can be corrected without being scrolled, as when a day
        // with fewer tasks makes the page shorter.
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: (n) => _follow(n.metrics, n.depth),
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (n) => _follow(n.metrics, n.depth),
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                TaskaraMetrics.screenMarginCard,
                TaskaraMetrics.calendarHeaderHeight +
                    TaskaraMetrics.calendarMonthHeaderGap,
                TaskaraMetrics.screenMarginCard,
                TaskaraMetrics.fabClearance(context),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MonthGrid(
                    range: held?.range ?? range,
                    days: days,
                    selected: shown,
                    today: today,
                    onSelect: _select,
                    onSwipe: (months) => _shiftMonth(selected, months),
                    emptyState: empty
                        ? CalendarEmptyMonthFooter(
                            title: 'A clear month',
                            line: 'Nothing planned in '
                                '${DateFormat('MMMM').format(shown)}. Add '
                                'a task and it shows up on its day.',
                            onAdd: () => showTaskFormSheet(
                              context,
                              initialDueDate:
                                  ref.read(calendarSelectedDayProvider),
                            ),
                          )
                        : null,
                  ),
                  if (!empty)
                    CalendarMorphBelow(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: TaskaraMetrics.cardGap),
                          if (month.hasError)
                            const TasksErrorCard()
                          else
                            MonthDayCard(
                              date: shown,
                              entries: day?.entries,
                              categories: categories,
                              onOpenDay: () =>
                                  context.go(AppRoutes.calendarDay),
                            ),
                        ],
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

  /// The same day number [months] away, or that month's last day where it is
  /// shorter.
  void _shiftMonth(DateTime selected, int months) {
    // Day 0 of the month after is the last day of the month.
    final lastDay =
        DateTime(selected.year, selected.month + months + 1, 0).day;
    _select(
      DateTime(
        selected.year,
        selected.month + months,
        math.min(selected.day, lastDay),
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

/// Cuts the page off at the header's lower edge, where the other views begin.
///
/// At rest nothing is cut, so the grid's shadow reaches up over the header, as
/// it does in the mockup. The edge comes down over the first of the scroll, as
/// the grid rises towards it, and is there before the grid is.
class _BelowHeader extends CustomClipper<Rect> {
  _BelowHeader(this.scrolled) : super(reclip: scrolled);

  final ValueListenable<double> scrolled;

  @override
  Rect getClip(Size size) {
    final risen = (scrolled.value / TaskaraMetrics.calendarMonthHeaderGap)
        .clamp(0.0, 1.0);
    return Rect.fromLTRB(
      0,
      TaskaraMetrics.calendarHeaderHeight * risen,
      size.width,
      size.height,
    );
  }

  @override
  bool shouldReclip(_BelowHeader old) => old.scrolled != scrolled;
}
