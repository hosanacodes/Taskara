import 'package:taskara/models/recurrence_rule.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/repositories/recurrence_repository.dart'
    show RecurrenceSettings;

const int _minutesInDay = 24 * 60;

/// What the task form holds: the values a user can set on a task, as the
/// form shows them. A null value means "none", and saving it clears what was
/// stored.
class TaskFormValues {
  const TaskFormValues({
    required this.title,
    this.description,
    this.priority = 'medium',
    this.date,
    this.startMinutes,
    this.durationMins,
    this.reminderMins,
    this.categoryId,
    this.tagNames = const [],
    this.subtaskTitles = const [],
    this.repeat,
  });

  final String title;
  final String? description;

  /// 'low' | 'medium' | 'high' | 'urgent'
  final String priority;

  /// The day the task is due; its time of day is ignored.
  final DateTime? date;

  /// When the task starts on [date], in minutes after midnight. Null for a
  /// task that takes all day.
  final int? startMinutes;

  final int? durationMins;

  /// Minutes before the start that the user is reminded. Null for no reminder.
  final int? reminderMins;
  final String? categoryId;
  final List<String> tagNames;

  /// Used on create only.
  final List<String> subtaskTitles;

  /// Null means the task does not repeat.
  final RecurrenceSettings? repeat;

  /// Null with no [date]; [date] at local midnight for an all-day task;
  /// otherwise [date] at [startMinutes].
  DateTime? get dueAt {
    final day = date;
    if (day == null) return null;
    // Built from parts, so a daylight-saving change never shifts the time.
    return DateTime(day.year, day.month, day.day, 0, startMinutes ?? 0);
  }

  /// The form values of [task]. A task due at 00:00 is all day. [rule] is the
  /// task's recurrence rule, and is only read while the task repeats.
  /// [subtaskTitles] is left empty: a saved task's sub-tasks are not edited
  /// through these values.
  factory TaskFormValues.fromTask(Task task, RecurrenceRule? rule) {
    final due = task.dueAt?.toLocal();
    return TaskFormValues(
      title: task.title,
      description: task.description,
      priority: task.priority,
      date: due == null ? null : DateTime(due.year, due.month, due.day),
      startMinutes:
          due == null || task.isAllDay ? null : due.hour * 60 + due.minute,
      durationMins: task.durationMins,
      reminderMins: task.reminderMins,
      categoryId: task.categoryId,
      tagNames: [for (final tag in task.tags) tag.name],
      repeat: !task.isRecurring || rule == null
          ? null
          : RecurrenceSettings(
              frequency: rule.frequency,
              interval: rule.interval,
              daysOfWeek: rule.frequency == 'weekly' ? rule.daysOfWeek : null,
              dayOfMonth: rule.dayOfMonth,
              weekOfMonth: rule.weekOfMonth,
              endDate: rule.endDate,
              maxCount: rule.maxCount,
            ),
    );
  }
}

/// When a task that starts at [startMinutes] and lasts [durationMins] ends,
/// in minutes after midnight of the day it ends on.
int endMinutes(int startMinutes, int durationMins) =>
    (startMinutes + durationMins) % _minutesInDay;

/// How long a task from [startMinutes] to [endMinutes] lasts. An end at or
/// before the start is on the next day.
int durationFromRange(int startMinutes, int endMinutes) => endMinutes >
        startMinutes
    ? endMinutes - startMinutes
    : endMinutes + _minutesInDay - startMinutes;

/// A tag name as it is saved: trimmed, without leading '#', in lower case.
/// Null when nothing is left.
String? cleanTagName(String name) {
  final clean =
      name.trim().replaceFirst(RegExp(r'^#+'), '').trim().toLowerCase();
  return clean.isEmpty ? null : clean;
}

/// Which of its weekday in the month [date] is, for a monthly rule: -1 when
/// it is the last one (within the last 7 days of the month), otherwise 1 to 4
/// for the first to the fourth.
int monthlyWeekOf(DateTime date) {
  final daysInMonth = DateTime(date.year, date.month + 1, 0).day;
  if (daysInMonth - date.day < 7) return -1;
  return (date.day - 1) ~/ 7 + 1;
}
