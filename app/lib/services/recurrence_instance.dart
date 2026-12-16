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
