import 'package:taskara/models/recurrence_rule.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/repositories/recurrence_repository.dart'
    show RecurrenceSettings;

const int _minutesInDay = 24 * 60;

/// The shortest timed event, which is also one step of the time wheels.
const int eventMinMinutes = 15;

/// When an event in the form starts and ends. It never ends before it starts:
/// a timed event is at least [eventMinMinutes] long, and an all-day one ends on
/// its first day or later.
class EventTimes {
  const EventTimes._(
    this.startDay,
    this.startMinutes,
    this.endDay,
    this.endMinutes,
    this.allDay,
  );

  /// A timed event without its times takes 09:00 to 10:00. An end that is too
  /// early is moved to the first that is allowed.
  factory EventTimes({
    required DateTime startDay,
    int? startMinutes,
    required DateTime endDay,
    int? endMinutes,
    bool allDay = false,
  }) {
    final first = DateTime(startDay.year, startDay.month, startDay.day);
    final last = DateTime(endDay.year, endDay.month, endDay.day);
    if (allDay) {
      return EventTimes._(
        first,
        startMinutes,
        last.isBefore(first) ? first : last,
        endMinutes,
        true,
      );
    }
    final start = startMinutes ?? 9 * 60;
    var end = _wall(last, endMinutes ?? 10 * 60);
    if (end <= _wall(first, start)) end = _wall(first, start) + eventMinMinutes;
    return EventTimes._(first, start, _dayOf(end), end % _minutesInDay, false);
  }

  /// What a new event opens with: an hour from the next full hour after [now],
  /// on [day], or today with none. Late today that hour is tomorrow's first.
  factory EventTimes.opening(DateTime? day, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final on = day == null ? today : DateTime(day.year, day.month, day.day);
    final hour = on == today ? now.hour + 1 : (now.hour + 1) % 24;
    final start = _wall(on, hour * 60);
    final end = start + 60;
    return EventTimes(
      startDay: _dayOf(start),
      startMinutes: start % _minutesInDay,
      endDay: _dayOf(end),
      endMinutes: end % _minutesInDay,
    );
  }

  /// The first and the last day, at local midnight.
  final DateTime startDay;
  final DateTime endDay;

  /// In minutes after midnight. An all-day event keeps the times it had, or
  /// null, for when it is timed again.
  final int? startMinutes;
  final int? endMinutes;

  final bool allDay;

  /// As stored: an all-day event's first and last day at local midnight.
  DateTime get start => _moment(startDay, allDay ? null : startMinutes);
  DateTime get end => _moment(endDay, allDay ? null : endMinutes);

  /// This event starting on [day] at [minutes]; what is left out stays. Its end
  /// moves with it, so it stays as long as it was.
  EventTimes startingAt({DateTime? day, int? minutes}) {
    final newDay = day ?? startDay;
    final newMinutes = minutes ?? startMinutes;
    final by = _wall(newDay, newMinutes ?? 0) - _wall(startDay, startMinutes ?? 0);
    final end = _wall(endDay, endMinutes ?? 0) + by;
    return EventTimes(
      startDay: newDay,
      startMinutes: newMinutes,
      endDay: _dayOf(end),
      endMinutes: endMinutes == null ? null : end % _minutesInDay,
      allDay: allDay,
    );
  }

  /// This event ending on [day] at [minutes]; what is left out stays.
  EventTimes endingAt({DateTime? day, int? minutes}) => EventTimes(
        startDay: startDay,
        startMinutes: startMinutes,
        endDay: day ?? endDay,
        endMinutes: minutes ?? endMinutes,
        allDay: allDay,
      );

  EventTimes withAllDay(bool allDay) => EventTimes(
        startDay: startDay,
        startMinutes: startMinutes,
        endDay: endDay,
        endMinutes: endMinutes,
        allDay: allDay,
      );

  // Built from parts, so a daylight-saving change never shifts the time.
  static DateTime _moment(DateTime day, int? minutes) =>
      DateTime(day.year, day.month, day.day, 0, minutes ?? 0);

  /// Minutes on a clock that no daylight-saving change touches, for lengths.
  static int _wall(DateTime day, int minutes) =>
      formDayNumber(day) * _minutesInDay + minutes;

  static DateTime _dayOf(int wall) => formDayOf(wall ~/ _minutesInDay);

  @override
  bool operator ==(Object other) =>
      other is EventTimes &&
      other.startDay == startDay &&
      other.startMinutes == startMinutes &&
      other.endDay == endDay &&
      other.endMinutes == endMinutes &&
      other.allDay == allDay;

  @override
  int get hashCode =>
      Object.hash(startDay, startMinutes, endDay, endMinutes, allDay);
}

/// [day] as a count of days, and back as local midnight. The date wheels turn
/// through these.
int formDayNumber(DateTime day) =>
    DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch ~/
    Duration.millisecondsPerDay;

DateTime formDayOf(int number) => DateTime(1970, 1, 1 + number);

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
    this.event,
    this.location,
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

  /// When an event starts and ends; null for a task. An event's [date] and
  /// [startMinutes] are not read, and it has no priority, duration or sub-tasks
  /// of its own.
  final EventTimes? event;

  /// Where an event is. Not read for a task.
  final String? location;

  bool get isEvent => event != null;

  /// 'task' | 'event'
  String get kind => isEvent ? 'event' : 'task';

  DateTime? get endAt => event?.end;
  bool get eventAllDay => event?.allDay ?? false;

  /// An event's start. For a task, null with no [date]; [date] at local
  /// midnight when it takes all day; otherwise [date] at [startMinutes].
  DateTime? get dueAt {
    if (event case final event?) return event.start;
    final day = date;
    if (day == null) return null;
    // Built from parts, so a daylight-saving change never shifts the time.
    return DateTime(day.year, day.month, day.day, 0, startMinutes ?? 0);
  }

  /// Whether saving these over the event [other] would change nothing. Times an
  /// all-day event keeps for later are not saved, so they do not count.
  bool sameEventAs(TaskFormValues other) {
    final tags = tagNames.toSet();
    final otherTags = other.tagNames.toSet();
    return title.trim() == other.title.trim() &&
        (description?.trim() ?? '') == (other.description?.trim() ?? '') &&
        (location?.trim() ?? '') == (other.location?.trim() ?? '') &&
        dueAt == other.dueAt &&
        endAt == other.endAt &&
        eventAllDay == other.eventAllDay &&
        reminderMins == other.reminderMins &&
        categoryId == other.categoryId &&
        tags.length == otherTags.length &&
        tags.containsAll(otherTags) &&
        _sameRepeat(repeat, other.repeat);
  }

  static bool _sameRepeat(RecurrenceSettings? a, RecurrenceSettings? b) {
    if (a == null || b == null) return a == b;
    final days = a.daysOfWeek?.toSet() ?? const <String>{};
    final otherDays = b.daysOfWeek?.toSet() ?? const <String>{};
    return a.frequency == b.frequency &&
        a.interval == b.interval &&
        days.length == otherDays.length &&
        days.containsAll(otherDays) &&
        a.dayOfMonth == b.dayOfMonth &&
        a.weekOfMonth == b.weekOfMonth &&
        a.endDate == b.endDate &&
        a.maxCount == b.maxCount;
  }

  /// The form values of [task]. A task due at 00:00 is all day. [rule] is the
  /// task's recurrence rule, and is only read while the task repeats.
  /// [subtaskTitles] is left empty: a saved task's sub-tasks are not edited
  /// through these values. An event's times are in [event], and it has no
  /// priority or duration of its own.
  factory TaskFormValues.fromTask(Task task, RecurrenceRule? rule) {
    final due = task.dueAt?.toLocal();
    final event = task.isEvent && due != null ? _eventTimes(task, due) : null;
    final isTask = event == null;
    return TaskFormValues(
      title: task.title,
      description: task.description,
      priority: isTask ? task.priority : 'medium',
      date: due == null || !isTask
          ? null
          : DateTime(due.year, due.month, due.day),
      startMinutes: due == null || !isTask || task.isAllDay
          ? null
          : due.hour * 60 + due.minute,
      durationMins: isTask ? task.durationMins : null,
      event: event,
      location: isTask ? null : task.location,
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

  /// When the saved event [task], which starts at [start], is. One with no end
  /// gets the first that is allowed.
  static EventTimes _eventTimes(Task task, DateTime start) {
    final end = task.endAt?.toLocal() ?? start;
    int? minutes(DateTime time) =>
        task.isAllDay ? null : time.hour * 60 + time.minute;
    return EventTimes(
      startDay: start,
      startMinutes: minutes(start),
      endDay: end,
      endMinutes: minutes(end),
      allDay: task.isAllDay,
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
