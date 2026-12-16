import 'package:uuid/uuid.dart';

import 'package:taskara/models/recurrence_rule.dart';
import 'package:taskara/models/subtask.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/services/recurrence_service.dart';

/// The task that follows [completed] in its series, or null when the series
/// has ended.
///
/// Its due date is the first occurrence after [completed]'s due date that is
/// still ahead of [now]: later than [now] for a timed task, on a later day than
/// [now] for an all-day task (due at local midnight). Occurrences missed in
/// between are skipped. [existingCount] is the number of non-deleted tasks of
/// the rule, which counts towards its number of times.
///
/// The new task copies the title, description, priority, kind, all-day flag,
/// location, category, tags, duration, reminder and rule; it is pending, not
/// completed, and its start and end move by the same amount as its due date.
/// Subtasks are copied unchecked. Ids come
/// from [newId]. Pure: no database and no clock.
Task? nextRecurringTask({
  required Task completed,
  required RecurrenceRule rule,
  required int existingCount,
  required DateTime now,
  required String Function() newId,
  RecurrenceService engine = const RecurrenceService(),
}) {
  final due = completed.dueAt;
  if (due == null) return null;

  final nextDue = _nextDueAhead(
    engine: engine,
    rule: rule,
    due: due,
    existingCount: existingCount,
    now: now,
  );
  if (nextDue == null) return null;

  final startAt = completed.startAt?.add(nextDue.difference(due));
  final endAt = completed.endAt;
  final id = newId();

  return Task(
    id: id,
    userId: completed.userId,
    title: completed.title,
    description: completed.description,
    status: 'pending',
    priority: completed.priority,
    kind: completed.kind,
    startAt: startAt,
    dueAt: nextDue,
    endAt: endAt == null ? null : nextDue.add(endAt.difference(due)),
    eventAllDay: completed.eventAllDay,
    location: completed.location,
    durationMins: completed.durationMins,
    reminderMins: completed.reminderMins,
    categoryId: completed.categoryId,
    recurrenceId: rule.id,
    isRecurring: true,
    createdAt: now,
    updatedAt: now,
    tags: completed.tags,
    subtasks: [
      for (final subtask in completed.subtasks)
        Subtask(
          id: newId(),
          taskId: id,
          title: subtask.title,
          isDone: false,
          position: subtask.position,
          createdAt: now,
          updatedAt: now,
        ),
    ],
    recurrence: rule,
  );
}

/// The event that follows [latest] in its series, or null when the series has
/// ended.
///
/// It is the first occurrence after [latest]'s start that is not over at [now],
/// so one under way is taken and the ones missed in between are skipped.
/// [existingCount] is the number of non-deleted events of the rule, which counts
/// towards its number of times.
///
/// Every device gets the same event from the same [latest]: the id is
/// [eventOccurrenceId]'s, and its times of creation and change are the moment
/// [latest] was over, or [now] while it is not. A change made to the event on
/// any device is therefore newer than another device's creating it. The other
/// fields are copied as [nextRecurringTask] does; an event has no sub-tasks.
/// Pure: no database and no clock.
Task? nextRecurringEvent({
  required Task latest,
  required RecurrenceRule rule,
  required int existingCount,
  required DateTime now,
  RecurrenceService engine = const RecurrenceService(),
}) {
  final over = latest.eventOverAt;
  var start = latest.dueAt?.toLocal();
  if (over == null) return null;

  while (start != null) {
    start = engine.nextOccurrence(
      rule,
      after: start,
      existingCount: existingCount,
    );
    if (start == null) break;
    final next = eventAt(latest, start);
    if (next.hasEnded(now)) continue;

    final made = over.isBefore(now) ? over : now;
    return Task(
      id: eventOccurrenceId(rule.id, start),
      userId: latest.userId,
      title: latest.title,
      description: latest.description,
      status: 'pending',
      priority: latest.priority,
      kind: latest.kind,
      startAt: next.startAt,
      dueAt: next.dueAt,
      endAt: next.endAt,
      eventAllDay: latest.eventAllDay,
      location: latest.location,
      durationMins: latest.durationMins,
      reminderMins: latest.reminderMins,
      categoryId: latest.categoryId,
      recurrenceId: rule.id,
      isRecurring: true,
      createdAt: made,
      updatedAt: made,
      tags: latest.tags,
      recurrence: rule,
    );
  }
  return null;
}

/// The id of the event of rule [ruleId] that starts at [start], the same on
/// every device.
String eventOccurrenceId(String ruleId, DateTime start) => const Uuid().v5(
      Namespace.url.value,
      'taskara:event:$ruleId:${start.toUtc().toIso8601String()}',
    );

/// [event] moved to start at [start], in local time: as long as it was, or over
/// as many days when it is all-day.
Task eventAt(Task event, DateTime start) {
  final due = event.dueAt!.toLocal();
  final end = event.endAt?.toLocal();
  final DateTime? movedEnd;
  if (end == null) {
    movedEnd = null;
  } else if (event.eventAllDay) {
    // Counted in days, which a clock change does not shift.
    final days = DateTime.utc(end.year, end.month, end.day)
        .difference(DateTime.utc(due.year, due.month, due.day))
        .inDays;
    movedEnd = DateTime(start.year, start.month, start.day + days);
  } else {
    movedEnd = start.add(end.difference(due));
  }
  return event.copyWith(
    startAt: event.startAt?.add(start.difference(due)),
    dueAt: start,
    endAt: movedEnd,
  );
}

/// An all-day task is due at exactly local midnight.
bool _isAllDay(DateTime due) {
  final local = due.toLocal();
  return local.hour == 0 &&
      local.minute == 0 &&
      local.second == 0 &&
      local.millisecond == 0 &&
      local.microsecond == 0;
}

DateTime? _nextDueAhead({
  required RecurrenceService engine,
  required RecurrenceRule rule,
  required DateTime due,
  required int existingCount,
  required DateTime now,
}) {
  if (_isAllDay(due)) {
    // Later than today: on or after the start of tomorrow.
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    return engine.nextOccurrence(
      rule,
      after: due,
      existingCount: existingCount,
      notBefore: tomorrow,
    );
  }

  // Timed: jump to today's occurrences first, then step past [now].
  var next = engine.nextOccurrence(
    rule,
    after: due,
    existingCount: existingCount,
    notBefore: now,
  );
  for (var step = 0; next != null && !next.isAfter(now) && step < 1000; step++) {
    next = engine.nextOccurrence(
      rule,
      after: next,
      existingCount: existingCount,
    );
  }
  return next != null && next.isAfter(now) ? next : null;
}
