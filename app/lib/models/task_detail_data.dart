import 'package:intl/intl.dart';

import 'task.dart';

// What the task detail sheet says about a task. All times are device-local.

/// One reading of a task. Two snapshots are never equal, even of the same
/// task, so a watcher is told of each new one.
class TaskDetailSnapshot {
  TaskDetailSnapshot(this.task);

  final Task task;
}

/// "Tue 1 Dec", or "Tue 1 Dec 2027" when the due day is not in [now]'s year.
/// "No date set" for a task with no due date.
String detailDateLabel(Task task, DateTime now) {
  final due = task.dueAt?.toLocal();
  if (due == null) return 'No date set';
  return _day(due, now);
}

/// Null for a task with no due date, "All day" for an all-day one, else
/// "10:30", or "10:30 – 12:00" when the task has a duration.
String? detailTimeLabel(Task task) {
  final due = task.dueAt?.toLocal();
  if (due == null) return null;
  if (task.isAllDay) return 'All day';
  final minutes = task.durationMins;
  if (minutes == null || minutes <= 0) return _time(due);
  return '${_time(due)} – ${_time(due.add(Duration(minutes: minutes)))}';
}

/// "None" for no duration, else "45m", "2h" or "1h 30m".
String detailDurationLabel(Task task) => _length(task.durationMins);

/// When an event is, in the two parts its sheet shows side by side:
///
///   timed, on one day      "Tue 1 Dec"              "13:00 – 14:00"
///   timed, across days     "Tue 1 Dec, 22:00"       "Wed 2 Dec, 01:00"
///   all day, one day       "Tue 1 Dec"              "All day"
///   all day, several days  "Tue 1 Dec – Wed 2 Dec"  "All day"
///
/// An end at midnight is the end of the day before, as on the calendar. With no
/// end after its start, a timed event shows its start alone.
(String, String) detailEventWhen(Task event, DateTime now) {
  final start = event.dueAt?.toLocal();
  if (start == null) return ('No date set', '');
  final end = event.endAt?.toLocal() ?? start;
  final first = _day(start, now);

  if (event.isAllDay) {
    return _daysFrom(start, end) > 0
        ? ('$first – ${_day(end, now)}', 'All day')
        : (first, 'All day');
  }
  if (!end.isAfter(start)) return (first, _time(start));
  final days = _daysFrom(start, end);
  if (days == 0 || (days == 1 && end.hour == 0 && end.minute == 0)) {
    return (first, '${_time(start)} – ${_time(end)}');
  }
  return ('$first, ${_time(start)}', '${_day(end, now)}, ${_time(end)}');
}

/// How long an event is: "45m", "2h" or "1h 30m" for a timed one, "All day" for
/// an all-day one on a single day, and "3 days" for a longer one.
String detailEventLength(Task event) {
  final start = event.dueAt?.toLocal();
  final end = event.endAt?.toLocal();
  if (event.isAllDay) {
    final days =
        start == null || end == null ? 1 : _daysFrom(start, end) + 1;
    return days <= 1 ? 'All day' : '$days days';
  }
  return _length(
    start == null || end == null ? null : end.difference(start).inMinutes,
  );
}

/// Whether the sheet offers to start, complete or re-open [task]. An event is
/// never ticked.
bool detailHasActions(Task task) => !task.isEvent;

String _length(int? minutes) {
  if (minutes == null || minutes <= 0) return 'None';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  if (hours == 0) return '${rest}m';
  if (rest == 0) return '${hours}h';
  return '${hours}h ${rest}m';
}

/// "Low", "Medium", "High" or "Urgent".
String detailPriorityLabel(Task task) {
  return switch (task.priority) {
    'low' => 'Low',
    'high' => 'High',
    'urgent' => 'Urgent',
    _ => 'Medium',
  };
}

/// "Never" for a task that does not repeat, including one whose series was
/// stopped and still has its rule. Otherwise how often it repeats: "Daily",
/// "Every 2 weeks". Says nothing of weekdays or of when the series ends.
String detailRepeatLabel(Task task) {
  final rule = task.recurrence;
  if (!task.isRecurring || rule == null) return 'Never';
  final every = rule.interval;
  return switch (rule.frequency) {
    'daily' => every <= 1 ? 'Daily' : 'Every $every days',
    'weekly' => every <= 1 ? 'Weekly' : 'Every $every weeks',
    'monthly' => every <= 1 ? 'Monthly' : 'Every $every months',
    _ => 'Never',
  };
}

/// "Pending" or "Ongoing". For a done task, "Finished at 11:48" when it was
/// completed on [now]'s day, "Finished on Tue 1 Dec" on another day, and
/// "Finished" when it has no completion time. An event says "Event", and "Ended"
/// once it is over.
String detailStatusLabel(Task task, DateTime now) {
  if (task.isEvent) return task.hasEnded(now) ? 'Ended' : 'Event';
  if (task.isOngoing) return 'Ongoing';
  if (!task.isDone) return 'Pending';
  final completed = task.completedAt?.toLocal();
  if (completed == null) return 'Finished';
  final sameDay = completed.year == now.year &&
      completed.month == now.month &&
      completed.day == now.day;
  return sameDay
      ? 'Finished at ${_time(completed)}'
      : 'Finished on ${_day(completed, now)}';
}

/// [Task.isOverdue] measured against [now]: an all-day task is overdue once
/// its due day has ended, a timed one once its due time has passed, and a
/// done task or an event never.
bool detailIsOverdue(Task task, DateTime now) {
  final due = task.dueAt;
  if (task.isEvent || task.isDone || due == null) return false;
  if (!task.isAllDay) return due.isBefore(now);
  return due.toLocal().isBefore(DateTime(now.year, now.month, now.day));
}

/// "1 of 3": the sub-tasks done, of all the task's sub-tasks.
String detailSubtaskCount(Task task) {
  final done = task.subtasks.where((s) => s.isDone).length;
  return '$done of ${task.subtasks.length}';
}

/// How many days after [first]'s day [last]'s is. Counted in UTC, where every
/// day has 24 hours.
int _daysFrom(DateTime first, DateTime last) =>
    DateTime.utc(last.year, last.month, last.day)
        .difference(DateTime.utc(first.year, first.month, first.day))
        .inDays;

String _time(DateTime time) => DateFormat('HH:mm').format(time);

String _day(DateTime day, DateTime now) =>
    DateFormat(day.year == now.year ? 'EEE d MMM' : 'EEE d MMM y').format(day);
