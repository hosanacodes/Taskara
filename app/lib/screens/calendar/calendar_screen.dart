import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../router/app_router.dart' show AppRoutes;
import '../../theme/taskara_metrics.dart';
import '../../widgets/taskara/calendar/calendar_header.dart';
import '../../widgets/taskara/calendar/calendar_morph.dart';
import '../../widgets/taskara/status_bar_strip.dart';
import '../../widgets/taskara/taskara_background.dart';
import '../dashboard/dashboard_screen.dart' show headerTopSpace;
import 'calendar_day_view.dart';
import 'calendar_month_view.dart';
import 'calendar_week_view.dart';

/// The Calendar: the background, the header with the month and the view
/// switch, and under it the Day, Week or Month view.
///
/// The three views are one screen. `/calendar/day`, `/calendar/week` and
/// `/calendar/month` each show it with their [view], and going from one to
/// another keeps the screen and changes the view: the header stays where it is
/// and the indigo card moves from the old view's to the new one's.
///
/// A view's page starts level with the header and is painted over it, so that
/// nothing cuts the shadow its card casts upwards. The view itself starts
/// [TaskaraMetrics.calendarViewTop] further down, or about there. The header's
/// own shadow falls under the view, and the header still takes its touches.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key, required this.view});

  final CalendarView view;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen>
    with SingleTickerProviderStateMixin {
  late final CalendarMorph _morph = CalendarMorph(
    vsync: this,
    view: widget.view,
  );

  @override
  void didUpdateWidget(CalendarScreen old) {
    super.didUpdateWidget(old);
    // With the system's remove animations setting on, the view changes at once.
    _morph.go(
      widget.view,
      animate: !MediaQuery.disableAnimationsOf(context),
    );
  }

  @override
  void dispose() {
    _morph.dispose();
    super.dispose();
  }

  /// [view] on its page. Day and Week start under the header; Month scrolls
  /// as a whole, so it leaves that room itself.
  Widget _page(BuildContext context, CalendarView view) {
    return switch (view) {
      CalendarView.day => const Padding(
          padding: EdgeInsets.only(top: TaskaraMetrics.calendarViewTop),
          child: CalendarDayView(),
        ),
      CalendarView.week => const Padding(
          padding: EdgeInsets.only(top: TaskaraMetrics.calendarViewTop),
          child: CalendarWeekView(),
        ),
      CalendarView.month => const CalendarMonthView(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final top = headerTopSpace(context);

    return TaskaraBackground(
      child: Material(
        type: MaterialType.transparency,
        child: StatusBarStrip(
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: top,
                right: 0,
                child: CalendarHeader(
                  view: widget.view,
                  onViewSelected: (view) => context.go(switch (view) {
                    CalendarView.day => AppRoutes.calendarDay,
                    CalendarView.week => AppRoutes.calendarWeek,
                    CalendarView.month => AppRoutes.calendarMonth,
                  }),
                ),
              ),
              Positioned.fill(
                top: top,
                // Nothing is cut off when painting. The clip is for touches:
                // beside the header they pass through the view's page, which
                // would otherwise take them all.
                child: ClipRect(
                  clipper: const _BelowHeader(),
                  clipBehavior: Clip.none,
                  // The space above has taken the top inset.
                  child: MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    // A view scrolls under the header, never under the status
                    // bar, so its scrolling must not bring in the strip.
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (_) => true,
                      child: NotificationListener<ScrollMetricsNotification>(
                        onNotification: (_) => true,
                        child: CalendarMorphHost(morph: _morph, builder: _page),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Where a view's page takes touches: everywhere below the header.
class _BelowHeader extends CustomClipper<Rect> {
  const _BelowHeader();

  @override
  Rect getClip(Size size) => Rect.fromLTRB(
        0,
        TaskaraMetrics.calendarHeaderHeight,
        size.width,
        size.height,
      );

  @override
  bool shouldReclip(_BelowHeader old) => false;
}
