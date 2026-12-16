import 'package:flutter_test/flutter_test.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/models/task_reminder.dart';

Task task({
  String status = 'pending',
  DateTime? dueAt,
  int? reminderMins,
  DateTime? deletedAt,
}) {
  return Task(
    id: 't1',
    userId: 'u1',
    title: 'Call the supplier',
    status: status,
    priority: 'medium',
    dueAt: dueAt,
    reminderMins: reminderMins,
    isRecurring: false,
    createdAt: DateTime(2026, 12, 1),
    updatedAt: DateTime(2026, 12, 1),
    deletedAt: deletedAt,
  );
}

/// An event from Friday 11 December 2026.
Task event({bool allDay = true, int? reminderMins}) {
  return Task(
    id: 'e1',
    userId: 'u1',
    title: 'Design conference',
    status: 'pending',
    priority: 'medium',
    kind: 'event',
    dueAt: allDay ? DateTime(2026, 12, 11) : DateTime(2026, 12, 11, 10, 30),
    endAt: allDay ? DateTime(2026, 12, 12) : DateTime(2026, 12, 11, 11, 30),
    eventAllDay: allDay,
    reminderMins: reminderMins,
    isRecurring: false,
    createdAt: DateTime(2026, 12, 1),
    updatedAt: DateTime(2026, 12, 1),
  );
}

void main() {
  // Friday 11 December 2026.
  final timed = DateTime(2026, 12, 11, 10, 30);
  final allDay = DateTime(2026, 12, 11);

  group('reminderFireTime', () {
    test('a timed task is reminded its lead before it starts', () {
      expect(reminderFireTime(task(dueAt: timed, reminderMins: 15)),
          DateTime(2026, 12, 11, 10, 15));
      expect(reminderFireTime(task(dueAt: timed, reminderMins: 120)),
          DateTime(2026, 12, 11, 8, 30));
    });

    test('a lead can reach back over midnight', () {
      final early = DateTime(2026, 12, 11, 0, 30);
      expect(reminderFireTime(task(dueAt: early, reminderMins: 60)),
          DateTime(2026, 12, 10, 23, 30));
    });

    test('a day before is the same time on the day before', () {
      expect(reminderFireTime(task(dueAt: timed, reminderMins: 1440)),
          DateTime(2026, 12, 10, 10, 30));
    });

    test('an all-day task counts from 09:00 on its day', () {
      expect(reminderFireTime(task(dueAt: allDay, reminderMins: 15)),
          DateTime(2026, 12, 11, 8, 45));
      expect(reminderFireTime(task(dueAt: allDay, reminderMins: 60)),
          DateTime(2026, 12, 11, 8, 0));
    });

    test('an all-day task a day before is 09:00 on the day before', () {
      expect(reminderFireTime(task(dueAt: allDay, reminderMins: 1440)),
          DateTime(2026, 12, 10, 9, 0));
    });

    test('an all-day event an hour before is 08:00 on its first day', () {
      expect(reminderFireTime(event(reminderMins: 60)),
          DateTime(2026, 12, 11, 8));
    });

    test('a due time stored in UTC is read as the same moment', () {
      final stored = timed.toUtc();
      expect(reminderFireTime(task(dueAt: stored, reminderMins: 15)),
          DateTime(2026, 12, 11, 10, 15));
      final storedDay = allDay.toUtc();
      expect(reminderFireTime(task(dueAt: storedDay, reminderMins: 1440)),
          DateTime(2026, 12, 10, 9, 0));
    });

    test('the time is local', () {
      final fire = reminderFireTime(task(dueAt: timed, reminderMins: 15));
      expect(fire!.isUtc, isFalse);
    });

    test('a done task has none', () {
      expect(
          reminderFireTime(task(status: 'done', dueAt: timed, reminderMins: 15)),
          isNull);
    });

    test('an ongoing task has none', () {
      expect(
          reminderFireTime(
              task(status: 'ongoing', dueAt: timed, reminderMins: 15)),
          isNull);
    });

    test('a deleted task has none', () {
      expect(
          reminderFireTime(task(
            dueAt: timed,
            reminderMins: 15,
            deletedAt: DateTime(2026, 12, 9),
          )),
          isNull);
    });

    test('a task with no date has none', () {
      expect(reminderFireTime(task(reminderMins: 15)), isNull);
    });

    test('a task with no reminder has none', () {
      expect(reminderFireTime(task(dueAt: timed)), isNull);
    });

    test('a time that has passed is still given, not hidden', () {
      final past = DateTime(2020, 1, 1, 10, 30);
      expect(reminderFireTime(task(dueAt: past, reminderMins: 15)),
          DateTime(2020, 1, 1, 10, 15));
    });
  });

  group('overdueAlertTime', () {
    final now = DateTime(2026, 12, 11, 9);

    test('a timed task still ahead is alerted at its due time', () {
      expect(overdueAlertTime(task(dueAt: timed), now), timed);
    });

    test('a due time stored in UTC is given as the same moment, local', () {
      final at = overdueAlertTime(task(dueAt: timed.toUtc()), now)!;
      expect(at, timed);
      expect(at.isUtc, isFalse);
    });

    test('it needs no reminder, and one does not move it', () {
      expect(overdueAlertTime(task(dueAt: timed, reminderMins: 60), now), timed);
    });

    test('an ongoing task is alerted too', () {
      expect(overdueAlertTime(task(status: 'ongoing', dueAt: timed), now),
          timed);
    });

    test('a due time that has passed has none', () {
      final later = timed.add(const Duration(minutes: 1));
      expect(overdueAlertTime(task(dueAt: timed), later), isNull);
    });

    test('a due time that is now has none', () {
      expect(overdueAlertTime(task(dueAt: timed), timed), isNull);
    });

    test('an all-day task has none, even before its day', () {
      final dayBefore = DateTime(2026, 12, 10, 9);
      expect(overdueAlertTime(task(dueAt: allDay), dayBefore), isNull);
    });

    test('a done task has none', () {
      expect(overdueAlertTime(task(status: 'done', dueAt: timed), now), isNull);
    });

    test('a deleted task has none', () {
      expect(overdueAlertTime(task(dueAt: timed, deletedAt: now), now), isNull);
    });

    test('a task with no due date has none', () {
      expect(overdueAlertTime(task(), now), isNull);
    });
  });

  group('reminderBody', () {
    test('a timed task starting on the day of the notification', () {
      final t = task(dueAt: timed, reminderMins: 15);
      expect(reminderBody(t, reminderFireTime(t)!), 'Starts at 10:30');
    });

    test('a timed task starting on a later day', () {
      final t = task(dueAt: timed, reminderMins: 1440);
      expect(reminderBody(t, reminderFireTime(t)!),
          'Starts Fri 11 Dec at 10:30');
    });

    test('a time is shown with two digits', () {
      final t = task(dueAt: DateTime(2026, 12, 11, 9, 5), reminderMins: 15);
      expect(reminderBody(t, reminderFireTime(t)!), 'Starts at 09:05');
    });

    test('an all-day task on its own day', () {
      final t = task(dueAt: allDay, reminderMins: 15);
      expect(reminderBody(t, reminderFireTime(t)!), 'Due today');
    });

    test('an all-day task on a later day', () {
      final t = task(dueAt: allDay, reminderMins: 1440);
      expect(reminderBody(t, reminderFireTime(t)!), 'Due Fri 11 Dec');
    });

    test('an all-day event on its first day', () {
      final e = event(reminderMins: 60);
      expect(reminderBody(e, reminderFireTime(e)!), 'All day today');
    });

    test('an all-day event on a later day', () {
      final e = event(reminderMins: 1440);
      expect(reminderBody(e, reminderFireTime(e)!), 'All day on Fri 11 Dec');
    });

    test('a timed event reads as a timed task', () {
      final e = event(allDay: false, reminderMins: 15);
      expect(reminderBody(e, reminderFireTime(e)!), 'Starts at 10:30');
    });

    test('a task with no due date has no text', () {
      expect(reminderBody(task(reminderMins: 15), DateTime(2026, 12, 11)), '');
    });
  });
}
