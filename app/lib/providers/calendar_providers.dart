import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskara/models/calendar_data.dart';
import 'package:taskara/providers/auth_providers.dart';
import 'package:taskara/providers/task_providers.dart';
import 'package:taskara/repositories/task_repository.dart';

/// The first and last day the Calendar can hold: the range of its date picker,
/// the same as the task form's.
final DateTime calendarFirstDay = DateTime(2020);
final DateTime calendarLastDay = DateTime(2100);

/// The day the Calendar shows, date only. Day, Week and Month share it, and it
/// is today until another day is chosen.
final calendarSelectedDayProvider =
    NotifierProvider<CalendarSelectedDayNotifier, DateTime>(
  CalendarSelectedDayNotifier.new,
);

class CalendarSelectedDayNotifier extends Notifier<DateTime> {
  @override
  DateTime build() => _dateOnly(DateTime.now());

  void select(DateTime day) => state = _dateOnly(day);

  void selectToday() => select(DateTime.now());
}

DateTime _dateOnly(DateTime day) => DateTime(day.year, day.month, day.day);

/// A day as the `YYYY-MM-DD` of a route query.
String formatCalendarDate(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

/// Reads the `YYYY-MM-DD` of a route query. Null for anything else, including
/// a day that does not exist and one outside the Calendar's range.
DateTime? parseCalendarDate(String? value) {
  if (value == null) return null;
  final day = DateTime.tryParse(value);
  // Parsing accepts other shapes and rolls 30 February over into March; only
  // a value that reads back as itself is a real day in the expected shape.
  if (day == null || formatCalendarDate(day) != value) return null;
  if (day.isBefore(calendarFirstDay) || day.isAfter(calendarLastDay)) {
    return null;
  }
  return _dateOnly(day);
}

/// The last result of each range the Calendar has drawn, the newest last. It
/// outlives [calendarDaysProvider], which starts again from nothing each time
/// the Calendar opens, so a view has its days in its first frame. Emptied when
/// the user changes.
final calendarLastDaysProvider =
    Provider<Map<CalendarRange, List<CalendarDay>>>((ref) {
  ref.watch(currentUserIdProvider);
  return <CalendarRange, List<CalendarDay>>{};
});

/// How many ranges [calendarLastDaysProvider] keeps.
const int _keptRanges = 12;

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
  final kept = ref.watch(calendarLastDaysProvider);
  CalendarTasks? latest;
  final days = StreamController<List<CalendarDay>>();

  void emit() {
    final data = latest;
    if (data == null) return;
    final built = buildCalendarDays(
      data.tasks,
      rules: data.rules,
      range: range,
      now: now,
      seriesCounts: data.seriesCounts,
    );
    kept
      ..remove(range)
      ..[range] = built;
    if (kept.length > _keptRanges) kept.remove(kept.keys.first);
    days.add(built);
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
