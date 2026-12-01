// The dashboard rules, as pure Dart: no database, provider or Flutter code.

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

/// Everything the dashboard shows at one moment. Built by [buildDashboardData].
class DashboardData {
  /// Oldest due first.
  final List<OverdueTask> overdue;

  /// Timed tasks by due time, then all-day, then undated.
  final List<Task> today;

  /// Latest finished first.
  final List<Task> doneToday;

  /// Open high and urgent tasks, oldest due first, undated last.
  final List<Task> needsAttention;

  /// The next three days in order, including days with no tasks.
  final List<UpcomingDay> upcoming;

  /// Oldest due first.
  final List<Task> recurringDueSoon;

  /// Whether the user has any task at all, of any status.
  final bool hasAnyTask;

  DashboardData({
    required List<OverdueTask> overdue,
    required List<Task> today,
    required List<Task> doneToday,
    required List<Task> needsAttention,
    required List<UpcomingDay> upcoming,
    required List<Task> recurringDueSoon,
    required this.hasAnyTask,
  })  : overdue = List.unmodifiable(overdue),
        today = List.unmodifiable(today),
        doneToday = List.unmodifiable(doneToday),
        needsAttention = List.unmodifiable(needsAttention),
        upcoming = List.unmodifiable(upcoming),
        recurringDueSoon = List.unmodifiable(recurringDueSoon);

  // ── Today counts ──────────────────────────────────────────────────────────

  int get pendingCount => today.where((t) => t.isPending).length;
  int get ongoingCount => today.where((t) => t.isOngoing).length;
  int get doneCount => doneToday.length;
  int get totalCount => pendingCount + ongoingCount + doneCount;

  int get recurringDueSoonCount => recurringDueSoon.length;

  /// The user has tasks, and none are overdue or left for today.
  bool get caughtUp => hasAnyTask && overdue.isEmpty && today.isEmpty;
}

/// Applies the dashboard rules to [tasks] as of [now].
///
/// [tasks] are the user's non-deleted tasks: all open ones, plus at least those
/// finished today. [hasAnyTask] is passed in because [tasks] leaves out older
/// finished ones.
DashboardData buildDashboardData(
  List<Task> tasks,
  DateTime now,
  bool hasAnyTask,
) {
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
    today: todayTasks,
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
    hasAnyTask: hasAnyTask,
  );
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
  if (task.isDone || due == null) return false;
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
int _compareWithinDay(Task a, Task b) {
  int group(Task t) => t.dueAt == null ? 2 : (t.isAllDay ? 1 : 0);
  final byGroup = group(a).compareTo(group(b));
  return byGroup != 0 ? byGroup : _compareByDue(a, b);
}
