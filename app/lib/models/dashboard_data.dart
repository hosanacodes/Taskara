// The dashboard rules, as pure Dart: no database, provider or Flutter code.

import 'calendar_data.dart';
import 'task.dart';

/// A task on the Overdue list.
class OverdueTask {
  final Task task;

  /// Whole calendar days between the due day and today. 0 if due earlier today.
  final int daysLate;

  const OverdueTask(this.task, this.daysLate);
}

/// One day of the Upcoming list.
class UpcomingDay {
  /// Local midnight at the start of the day.
  final DateTime date;

  /// Timed tasks by due time, then all-day.
  final List<Task> tasks;

  UpcomingDay(this.date, List<Task> tasks) : tasks = List.unmodifiable(tasks);
}

/// How a day of the Recurring week stands.
enum RecurringDayState {
  /// Recurring tasks were due that day and all of them are done.
  done,

  /// A recurring task is still to do that day.
  due,

  /// Nothing recurring that day.
  none,
}

/// Everything the dashboard shows at one moment. Built by [buildDashboardData].
class DashboardData {
  /// Oldest due first.
  final List<OverdueTask> overdue;

  /// Timed tasks by due time, then all-day, then undated. The events that cover
  /// today and are not over are among them.
  final List<Task> today;

  /// Today's entry of each event in [today], by id.
  final Map<String, CalendarEntry> todayEvents;

  /// Latest finished first.
  final List<Task> doneToday;

  /// Open high and urgent tasks, oldest due first, undated last.
  final List<Task> needsAttention;

  /// The next three days in order, including days with no tasks.
  final List<UpcomingDay> upcoming;

  /// Oldest due first.
  final List<Task> recurringDueSoon;

  /// Monday to Sunday of the current week.
  final List<RecurringDayState> recurringWeek;

  /// Whether the user has any task at all, of any status.
  final bool hasAnyTask;

  DashboardData({
    required List<OverdueTask> overdue,
    required List<Task> today,
    Map<String, CalendarEntry> todayEvents = const {},
    required List<Task> doneToday,
    required List<Task> needsAttention,
    required List<UpcomingDay> upcoming,
    required List<Task> recurringDueSoon,
    List<RecurringDayState>? recurringWeek,
    required this.hasAnyTask,
  })  : recurringWeek = List.unmodifiable(
          recurringWeek ?? List.filled(7, RecurringDayState.none),
        ),
        overdue = List.unmodifiable(overdue),
        today = List.unmodifiable(today),
        todayEvents = Map.unmodifiable(todayEvents),
        doneToday = List.unmodifiable(doneToday),
        needsAttention = List.unmodifiable(needsAttention),
        upcoming = List.unmodifiable(upcoming),
        recurringDueSoon = List.unmodifiable(recurringDueSoon);

  // ── Today counts, of tasks only ───────────────────────────────────────────

  int get pendingCount =>
      today.where((t) => !t.isEvent && t.isPending).length;
  int get ongoingCount =>
      today.where((t) => !t.isEvent && t.isOngoing).length;
  int get doneCount => doneToday.length;
  int get totalCount => pendingCount + ongoingCount + doneCount;

  int get recurringDueSoonCount => recurringDueSoon.length;

  /// The user has tasks, and none are overdue or left for today. Events do not
  /// count.
  bool get caughtUp =>
      hasAnyTask && overdue.isEmpty && today.every((t) => t.isEvent);
}

/// Applies the dashboard rules to [tasks] as of [now].
///
/// [tasks] are the user's non-deleted tasks: all open ones, plus at least those
/// finished today. [hasAnyTask] is passed in because [tasks] leaves out older
/// finished ones.
///
/// [recurringWeekTasks] are the user's recurring tasks due this week, any
/// status. [projectedRecurringDates] are the dates the rules of the open ones
/// produce, counted from each one's due date.
///
/// Those of [events] that cover today and are not over at [now] are added to the
/// Today list. Events among the other lists are ignored.
DashboardData buildDashboardData(
  List<Task> tasks,
  DateTime now,
  bool hasAnyTask, {
  List<Task> events = const [],
  List<Task> recurringWeekTasks = const [],
  List<DateTime> projectedRecurringDates = const [],
}) {
  tasks = tasks.where((t) => !t.isEvent).toList();
  recurringWeekTasks = recurringWeekTasks.where((t) => !t.isEvent).toList();

  final today = _dayOf(now);
  final nextDays = [
    for (var i = 1; i <= 3; i++)
      DateTime(today.year, today.month, today.day + i),
  ];
  // Start of the first day after the three-day window.
  final windowEnd = DateTime(today.year, today.month, today.day + 4);

  final open = tasks.where((t) => !t.isDone).toList()..sort(_compareWithinDay);

  final overdue = open.where((t) => _isOverdue(t, now)).toList()
    ..sort(_compareByDue);

  final todayTasks = open
      .where((t) =>
          !_isOverdue(t, now) &&
          (_isDueOn(t, today) ||
              t.isOngoing ||
              (t.isPending && t.dueAt == null)))
      .toList();
  final inToday = todayTasks.toSet();

  final todayEvents = {
    for (final entry in buildCalendarDays(
      events.where((t) => t.isEvent && !t.hasEnded(now)).toList(),
      rules: const {},
      range: calendarDayRange(today),
      now: now,
    ).single.entries)
      entry.task.id: entry,
  };
  // A later day of an event stands with the all-day tasks.
  int compareInToday(Task a, Task b) => _compareWithinDay(
        a,
        b,
        isAllDay: (t) => t.isAllDay || (todayEvents[t.id]?.spanDay ?? 1) > 1,
      );

  final doneToday = tasks.where((t) {
    final completed = t.completedAt;
    return t.isDone && completed != null && _dayOf(completed) == today;
  }).toList()
    ..sort((a, b) => b.completedAt!.compareTo(a.completedAt!));

  final needsAttention = open
      .where((t) => t.priority == 'high' || t.priority == 'urgent')
      .toList()
    ..sort(_compareByDue);

  final recurringDueSoon = open.where((t) {
    final due = t.dueAt;
    return t.isRecurring &&
        due != null &&
        !due.isBefore(today) &&
        due.isBefore(windowEnd);
  }).toList()
    ..sort(_compareByDue);

  return DashboardData(
    overdue: [
      for (final t in overdue)
        OverdueTask(t, _calendarDaysBetween(_dayOf(t.dueAt!), today)),
    ],
    today: [
      ...todayTasks,
      for (final entry in todayEvents.values) entry.task,
    ]..sort(compareInToday),
    todayEvents: todayEvents,
    doneToday: doneToday,
    needsAttention: needsAttention,
    upcoming: [
      for (final day in nextDays)
        UpcomingDay(
          day,
          open
              .where((t) => !inToday.contains(t) && _isDueOn(t, day))
              .toList(),
        ),
    ],
    recurringDueSoon: recurringDueSoon,
    recurringWeek: _recurringWeek(
      recurringWeekTasks,
      projectedRecurringDates,
      today,
    ),
    hasAnyTask: hasAnyTask,
  );
}

/// The state of each day, Monday to Sunday, of the week holding [today].
List<RecurringDayState> _recurringWeek(
  List<Task> tasks,
  List<DateTime> projected,
  DateTime today,
) {
  final monday =
      DateTime(today.year, today.month, today.day - (today.weekday - 1));
  final counted = tasks.where(
    (t) => t.deletedAt == null && t.isRecurring && t.recurrenceId != null,
  );
  final projectedDays = projected.map(_dayOf).toSet();

  return [
    for (var i = 0; i < 7; i++)
      () {
        final day = DateTime(monday.year, monday.month, monday.day + i);
        final dueThatDay = counted.where((t) => _isDueOn(t, day)).toList();
        if (dueThatDay.any((t) => !t.isDone)) return RecurringDayState.due;
        if (day.isAfter(today) && projectedDays.contains(day)) {
          return RecurringDayState.due;
        }
        if (dueThatDay.isNotEmpty) return RecurringDayState.done;
        return RecurringDayState.none;
      }(),
  ];
}

/// When one of today's events is: "Today, 13:00 – 14:00", "Today, all day", or
/// "Day 2 of 3" when it covers several days.
String todayEventText(CalendarEntry entry) {
  final time = eventTimeText(entry);
  if (entry.spanDays > 1) return time;
  return 'Today, ${entry.isAllDay ? 'all day' : time}';
}

// ── Dates ───────────────────────────────────────────────────────────────────

/// Local midnight at the start of the day [time] falls on.
DateTime _dayOf(DateTime time) {
  final local = time.toLocal();
  return DateTime(local.year, local.month, local.day);
}

/// Counted on UTC dates, so a 23 or 25 hour day still counts as one day.
int _calendarDaysBetween(DateTime from, DateTime to) {
  return DateTime.utc(to.year, to.month, to.day)
      .difference(DateTime.utc(from.year, from.month, from.day))
      .inDays;
}

bool _isDueOn(Task task, DateTime day) {
  final due = task.dueAt;
  return due != null && _dayOf(due) == day;
}

/// The rule behind [Task.isOverdue], measured against [now] instead of the
/// device clock.
bool _isOverdue(Task task, DateTime now) {
  final due = task.dueAt;
  if (task.isEvent || task.isDone || due == null) return false;
  return task.isAllDay ? _dayOf(due).isBefore(_dayOf(now)) : due.isBefore(now);
}

// ── Ordering ────────────────────────────────────────────────────────────────

/// Oldest due first, undated last. Ties go to the task created first, so the
/// order does not shift between rebuilds.
int _compareByDue(Task a, Task b) {
  final aDue = a.dueAt;
  final bDue = b.dueAt;
  if (aDue == null || bDue == null) {
    if (aDue != null) return -1;
    if (bDue != null) return 1;
  } else {
    final byDue = aDue.compareTo(bDue);
    if (byDue != 0) return byDue;
  }
  final byCreated = a.createdAt.compareTo(b.createdAt);
  return byCreated != 0 ? byCreated : a.id.compareTo(b.id);
}

/// Timed tasks by due time, then all-day, then undated.
int _compareWithinDay(
  Task a,
  Task b, {
  bool Function(Task task) isAllDay = _isAllDay,
}) {
  int group(Task t) => t.dueAt == null ? 2 : (isAllDay(t) ? 1 : 0);
  final byGroup = group(a).compareTo(group(b));
  return byGroup != 0 ? byGroup : _compareByDue(a, b);
}

bool _isAllDay(Task task) => task.isAllDay;
