// The morning summary rules, as pure Dart: no clock, database, provider or
// Flutter code.

import 'task.dart';

/// What the morning summary says at one moment. Built by [buildMorningSummary].
class MorningSummary {
  /// Open tasks due that day and not overdue yet.
  final int todayCount;

  /// Open tasks that are overdue.
  final int overdueCount;

  /// The titles of the tasks that have just been overdue for a week, longest
  /// overdue first.
  final List<String> weekTitles;

  MorningSummary({
    required this.todayCount,
    required this.overdueCount,
    required List<String> weekTitles,
  }) : weekTitles = List.unmodifiable(weekTitles);

  /// "3 tasks today, 2 overdue", "3 tasks today" or "2 tasks overdue".
  String get countsLine {
    if (todayCount == 0) return '${_tasks(overdueCount)} overdue';
    final today = '${_tasks(todayCount)} today';
    return overdueCount == 0 ? today : '$today, $overdueCount overdue';
  }

  /// "Waiting a week: Pay rent", with "and 2 more" after it for several; null
  /// when no task has just reached a week.
  String? get weekLine {
    if (weekTitles.isEmpty) return null;
    final line = 'Waiting a week: ${weekTitles.first}';
    final more = weekTitles.length - 1;
    return more == 0 ? line : '$line and $more more';
  }

  static String _tasks(int count) => count == 1 ? '1 task' : '$count tasks';
}

/// The summary of [tasks] for the moment [morning], or null when no task is due
/// that day or overdue by then. Events, and done and deleted tasks, are ignored.
MorningSummary? buildMorningSummary(List<Task> tasks, DateTime morning) {
  final at = morning.toLocal();
  // Counted in calendar days, so that a 23 or 25 hour day neither repeats a
  // task on a second morning nor skips it.
  final weekAgo = _daysBefore(at, 7);
  final eightDaysAgo = _daysBefore(at, 8);

  var today = 0;
  var overdue = 0;
  final week = <({DateTime since, String title})>[];

  for (final task in tasks) {
    if (task.isEvent) continue;
    final due = task.dueAt?.toLocal();
    if (due == null || task.isDone || task.deletedAt != null) continue;

    if (_isOverdue(task, due, at)) {
      overdue++;
      final since =
          task.isAllDay ? DateTime(due.year, due.month, due.day + 1) : due;
      if (!since.isAfter(weekAgo) && since.isAfter(eightDaysAgo)) {
        week.add((since: since, title: task.title));
      }
    } else if (_dayOf(due) == _dayOf(at)) {
      today++;
    }
  }
  if (today == 0 && overdue == 0) return null;

  week.sort((a, b) {
    final bySince = a.since.compareTo(b.since);
    return bySince != 0 ? bySince : a.title.compareTo(b.title);
  });
  return MorningSummary(
    todayCount: today,
    overdueCount: overdue,
    weekTitles: [for (final task in week) task.title],
  );
}

/// The rule behind [Task.isOverdue], measured against [at] instead of the
/// device clock.
bool _isOverdue(Task task, DateTime due, DateTime at) =>
    !task.isEvent &&
    (task.isAllDay ? due.isBefore(_dayOf(at)) : due.isBefore(at));

DateTime _dayOf(DateTime time) => DateTime(time.year, time.month, time.day);

/// The same time of day, [days] calendar days before [time].
DateTime _daysBefore(DateTime time, int days) => DateTime(
      time.year,
      time.month,
      time.day - days,
      time.hour,
      time.minute,
      time.second,
      time.millisecond,
      time.microsecond,
    );
