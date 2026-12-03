import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskara/models/calendar_data.dart';
import 'package:taskara/providers/auth_providers.dart';
import 'package:taskara/providers/task_providers.dart';
import 'package:taskara/repositories/task_repository.dart';

/// Every day of a range with its tasks and projected repeats, keyed by the
/// range's first and last day; [calendarDayRange], [calendarWeekRange] and
/// [calendarMonthRange] make the keys.
///
/// Recalculated when tasks change and when the dashboard clock moves: every
/// minute, midnight included, and when the app returns to the foreground. A new
/// day also re-runs the query, as it does for the dashboard.
final calendarDaysProvider = StreamProvider.autoDispose
    .family<List<CalendarDay>, CalendarRange>((ref, range) {
  final userId = ref.watch(currentUserIdProvider) ?? 'guest';
  ref.watch(dashboardClockProvider
      .select((now) => DateTime(now.year, now.month, now.day)));

  // One query for the day; the clock only recalculates from its last result.
  var now = ref.read(dashboardClockProvider);
  CalendarTasks? latest;
  final days = StreamController<List<CalendarDay>>();

  void emit() {
    final data = latest;
    if (data == null) return;
    days.add(buildCalendarDays(
      data.tasks,
      rules: data.rules,
      range: range,
      now: now,
      seriesCounts: data.seriesCounts,
    ));
  }

  ref.listen(dashboardClockProvider, (_, next) {
    now = next;
    emit();
  });
  final subscription = ref
      .watch(taskRepositoryProvider)
      .watchCalendarTasks(userId, range.first, range.last)
      .listen(
    (data) {
      latest = data;
      emit();
    },
    onError: days.addError,
  );
  ref.onDispose(() {
    subscription.cancel();
    days.close();
  });

  return days.stream;
});
