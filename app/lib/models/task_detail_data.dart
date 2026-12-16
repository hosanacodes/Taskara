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
String detailDurationLabel(Task task) {
  final minutes = task.durationMins;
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
/// "Finished" when it has no completion time.
String detailStatusLabel(Task task, DateTime now) {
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

String _time(DateTime time) => DateFormat('HH:mm').format(time);

String _day(DateTime day, DateTime now) =>
    DateFormat(day.year == now.year ? 'EEE d MMM' : 'EEE d MMM y').format(day);
