// The calendar rules, as pure Dart: no database, provider or Flutter code.

import '../services/recurrence_service.dart';
import 'recurrence_rule.dart';
import 'task.dart';

/// A span of days, both ends included, each at local midnight.
typedef CalendarRange = ({DateTime first, DateTime last});

/// One task on one day.
class CalendarEntry {
  /// The task. For a projected entry this is the open task the occurrence was
  /// projected from: its due date is not this entry's day, and completing or
  /// editing it changes that task, not this occurrence.
  final Task task;

  /// Local midnight at the start of the entry's day.
  final DateTime date;

  final bool isAllDay;

  /// Null for an all-day entry.
  final DateTime? start;

  /// Null for an all-day entry, and for a task without a duration.
  final DateTime? end;

  final bool isDone;
  final bool isOverdue;
  final bool isRecurring;

  /// A later occurrence of a repeating task, with no task of its own yet.
  final bool isProjected;

  final bool isEvent;

  /// Which day of an event's span this is, from 1. Always 1 for a task.
  final int spanDay;

  /// How many days an event covers, the ones outside the range included.
  /// Always 1 for a task.
  final int spanDays;

  const CalendarEntry({
    required this.task,
    required this.date,
    required this.isAllDay,
    required this.start,
    required this.end,
    required this.isDone,
    required this.isOverdue,
    required this.isRecurring,
    required this.isProjected,
    this.isEvent = false,
    this.spanDay = 1,
    this.spanDays = 1,
  });
}

/// One day of the calendar.
class CalendarDay {
  /// Local midnight at the start of the day.
  final DateTime date;

  /// All-day entries and the later days of events first, then by time, then by
  /// title.
  final List<CalendarEntry> entries;

  CalendarDay(this.date, List<CalendarEntry> entries)
      : entries = List.unmodifiable(entries);

  /// Projected entries included.
  int get totalCount => entries.length;

  /// A projected entry is never done.
  int get doneCount => entries.where((e) => e.isDone).length;
}

// ── Ranges ──────────────────────────────────────────────────────────────────

/// The range holding only [day].
CalendarRange calendarDayRange(DateTime day) {
  final date = _dateOf(day);
  return (first: date, last: date);
}

/// Monday to Sunday of the week holding [day].
CalendarRange calendarWeekRange(DateTime day) {
  final date = _dateOf(day);
  final monday = DateTime(
    date.year,
    date.month,
    date.day - (date.weekday - DateTime.monday),
  );
  return (
    first: monday,
    last: DateTime(monday.year, monday.month, monday.day + 6),
  );
}

/// The whole Monday to Sunday weeks that cover the month of [month], so the
/// range can start in the month before and end in the month after.
CalendarRange calendarMonthRange(DateTime month) {
  final date = _dateOf(month);
  return (
    first: calendarWeekRange(DateTime(date.year, date.month, 1)).first,
    // Day 0 of the next month is the last day of this one.
    last: calendarWeekRange(DateTime(date.year, date.month + 1, 0)).last,
  );
}

// ── Days ────────────────────────────────────────────────────────────────────

/// One [CalendarDay] for every day of [range], empty ones included, as of
/// [now].
///
/// A task belongs to the local day of its due date, whatever its status. Tasks
/// without a due date, and deleted tasks, are left out. The start date plays no
/// part.
///
/// An event has an entry on every day it covers that is in the range. It is
/// never projected.
///
/// [rules] are the repeat rules by id. Each open repeating task also gets a
/// projected entry for every later occurrence of its rule that falls in the
/// range, except on a day that already has a task of its series. Projections
/// start the day after [now]'s: none falls on today or a past day, and the
/// occurrences skipped that way do not count towards the number of times.
///
/// [seriesCounts] is how many tasks a rule already has, by rule id; they count
/// towards its number of times. A rule left out is counted from [tasks].
List<CalendarDay> buildCalendarDays(
  List<Task> tasks, {
  required Map<String, RecurrenceRule> rules,
  required CalendarRange range,
  required DateTime now,
  Map<String, int> seriesCounts = const {},
  RecurrenceService engine = const RecurrenceService(),
}) {
  final first = _dateOf(range.first);
  final last = _dateOf(range.last);
  final byDate = <DateTime, List<CalendarEntry>>{
    for (var date = first;
        !date.isAfter(last);
        date = DateTime(date.year, date.month, date.day + 1))
      date: [],
  };

  final live = tasks.where((t) => t.deletedAt == null).toList();
  final dated = live.where((t) => t.dueAt != null).toList();

  // The days each series already has an entry on.
  final taken = <(String, DateTime)>{};

  for (final task in dated) {
    final due = task.dueAt!.toLocal();
    final date = _dateOf(due);
    if (task.isEvent) {
      final spanDays = _dayNumber(date, _lastDayOf(task, due));
      for (final MapEntry(key: day, value: entries) in byDate.entries) {
        final spanDay = _dayNumber(date, day);
        if (spanDay < 1 || spanDay > spanDays) continue;
        entries.add(_eventEntry(task, due, day, spanDay, spanDays));
      }
      continue;
    }
    final ruleId = task.recurrenceId;
    if (ruleId != null) taken.add((ruleId, date));
    byDate[date]?.add(_entry(task, due, now: now, isProjected: false));
  }

  // Latest due first: should a series have two open tasks, the later one is
  // projected on the days both would reach.
  final repeating = dated
      .where((t) => !t.isEvent && t.isRecurring && !t.isDone)
      .toList()
    ..sort((a, b) => b.dueAt!.compareTo(a.dueAt!));

  final today = _dateOf(now);
  final tomorrow = DateTime(today.year, today.month, today.day + 1);
  // A range that ends by today has nothing to step through.
  if (last.isBefore(tomorrow)) repeating.clear();

  for (final task in repeating) {
    final ruleId = task.recurrenceId;
    final rule = rules[ruleId];
    if (ruleId == null || rule == null) continue;

    final existing = seriesCounts[ruleId] ??
        live.where((t) => t.recurrenceId == ruleId).length;
    var cursor = task.dueAt!.toLocal();
    var projected = 0;

    while (true) {
      final next = engine.nextOccurrence(
        rule,
        after: cursor,
        existingCount: existing + projected,
        notBefore: tomorrow,
      );
      if (next == null || _dateOf(next).isAfter(last)) break;
      cursor = next;

      final date = _dateOf(next);
      if (!taken.add((ruleId, date))) continue;
      // Those between tomorrow and the range count towards the number too.
      projected++;
      byDate[date]?.add(_entry(task, next, now: now, isProjected: true));
    }
  }

  return [
    for (final MapEntry(key: date, value: entries) in byDate.entries)
      CalendarDay(date, entries..sort(_compareEntries)),
  ];
}

/// [task] as it appears when due at [due], which is in local time.
CalendarEntry _entry(
  Task task,
  DateTime due, {
  required DateTime now,
  required bool isProjected,
}) {
  final isAllDay = task.isAllDay;
  final start = isAllDay ? null : due;
  final minutes = task.durationMins;

  return CalendarEntry(
    task: task,
    date: _dateOf(due),
    isAllDay: isAllDay,
    start: start,
    end: start == null || minutes == null
        ? null
        : start.add(Duration(minutes: minutes)),
    isDone: !isProjected && task.isDone,
    isOverdue: !isProjected && _isOverdue(task, now),
    isRecurring: task.isRecurring,
    isProjected: isProjected,
  );
}

/// The event [task], which starts at [due] in local time, as it appears on
/// [date], day [spanDay] of the [spanDays] it covers.
CalendarEntry _eventEntry(
  Task task,
  DateTime due,
  DateTime date,
  int spanDay,
  int spanDays,
) {
  return CalendarEntry(
    task: task,
    date: date,
    isAllDay: task.isAllDay,
    start: task.isAllDay ? null : due,
    end: null,
    isDone: task.isDone,
    isOverdue: false,
    isRecurring: task.isRecurring,
    isProjected: false,
    isEvent: true,
    spanDay: spanDay,
    spanDays: spanDays,
  );
}

/// The last day the event [task], which starts at [due] in local time, covers.
/// A timed one that ends at midnight does not reach into that day.
DateTime _lastDayOf(Task task, DateTime due) {
  final end = task.endAt?.toLocal();
  if (end == null || !end.isAfter(due)) return _dateOf(due);

  final day = _dateOf(end);
  return !task.isAllDay && end == day
      ? DateTime(day.year, day.month, day.day - 1)
      : day;
}

/// [date]'s number counted from [first], which is 1. Both are local midnights;
/// counted in UTC, where every day has 24 hours.
int _dayNumber(DateTime first, DateTime date) =>
    DateTime.utc(date.year, date.month, date.day)
        .difference(DateTime.utc(first.year, first.month, first.day))
        .inDays +
    1;

/// Local midnight at the start of the day [time] falls on.
DateTime _dateOf(DateTime time) {
  final local = time.toLocal();
  return DateTime(local.year, local.month, local.day);
}

/// The rule behind [Task.isOverdue], measured against [now] instead of the
/// device clock.
bool _isOverdue(Task task, DateTime now) {
  final due = task.dueAt;
  if (task.isEvent || task.isDone || due == null) return false;
  return task.isAllDay
      ? _dateOf(due).isBefore(_dateOf(now))
      : due.isBefore(now);
}

/// All-day entries first, then by time, then by title. An event's days after
/// its first go with the all-day ones.
int _compareEntries(CalendarEntry a, CalendarEntry b) {
  final aAllDay = a.isAllDay || a.spanDay > 1;
  final bAllDay = b.isAllDay || b.spanDay > 1;
  if (aAllDay != bAllDay) return aAllDay ? -1 : 1;
  if (!aAllDay) {
    final byTime = a.start!.compareTo(b.start!);
    if (byTime != 0) return byTime;
  }
  final byTitle =
      a.task.title.toLowerCase().compareTo(b.task.title.toLowerCase());
  return byTitle != 0 ? byTitle : a.task.id.compareTo(b.task.id);
}
