import 'task.dart';

/// The hour of the day, local time, that a reminder for an all-day task counts
/// back from: such a task has a day and no time.
const int allDayReminderHour = 9;

/// When the notification for [task]'s reminder should show, in local time, or
/// null when it should not show at all: the task is deleted, is not pending,
/// has no reminder, or has no due date.
///
/// A reminder counts back from the task's start, which is its due moment
/// ([Task.dueAt]); for an all-day task that is [allDayReminderHour] on its day.
/// Whether the time has passed is not decided here.
DateTime? reminderFireTime(Task task) {
  if (task.deletedAt != null || !task.isPending) return null;
  final minutes = task.reminderMins;
  final due = task.dueAt;
  if (minutes == null || due == null) return null;

  final start = due.toLocal();
  final base = task.isAllDay
      ? DateTime(start.year, start.month, start.day, allDayReminderHour)
      : start;
  return base.subtract(Duration(minutes: minutes));
}

/// When the "Task overdue" alert for [task] should show, in local time, or
/// null when it should not show at all: the task is deleted, is done, has no
/// due date, is an all-day task, or its due time is not after [now].
DateTime? overdueAlertTime(Task task, DateTime now) {
  final due = task.dueAt;
  if (task.deletedAt != null || task.isDone || due == null) return null;
  if (task.isAllDay || !due.isAfter(now)) return null;
  return due.toLocal();
}

/// The text under the title of [task]'s notification, which shows at
/// [fireTime].
///
/// A timed task says when it starts, as "Starts at 10:30" on the day of the
/// notification and as "Starts Fri 11 Dec at 10:30" on any other. An all-day
/// task says "Due today" on its day and "Due Fri 11 Dec" before it, and an
/// all-day event "All day today" and "All day on Fri 11 Dec".
String reminderBody(Task task, DateTime fireTime) {
  final due = task.dueAt?.toLocal();
  if (due == null) return '';

  final fire = fireTime.toLocal();
  final sameDay =
      due.year == fire.year && due.month == fire.month && due.day == fire.day;

  if (task.isAllDay) {
    if (task.isEvent) {
      return sameDay ? 'All day today' : 'All day on ${_dayLabel(due)}';
    }
    return sameDay ? 'Due today' : 'Due ${_dayLabel(due)}';
  }
  final time = '${_two(due.hour)}:${_two(due.minute)}';
  return sameDay ? 'Starts at $time' : 'Starts ${_dayLabel(due)} at $time';
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "Fri 11 Dec".
String _dayLabel(DateTime day) =>
    '${_weekdays[day.weekday - 1]} ${day.day} ${_months[day.month - 1]}';

String _two(int value) => value.toString().padLeft(2, '0');
