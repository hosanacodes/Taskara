import 'package:flutter_test/flutter_test.dart';

import 'package:taskara/models/recurrence_rule.dart';
import 'package:taskara/models/subtask.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/models/task_detail_data.dart';

/// Tuesday 1 December 2026, 14:30 local.
final now = DateTime(2026, 12, 1, 14, 30);

/// The given day of December 2026.
DateTime dec(int day, [int hour = 0, int minute = 0]) =>
    DateTime(2026, 12, day, hour, minute);

Task task({
  String status = 'pending',
  String priority = 'medium',
  DateTime? dueAt,
  int? durationMins,
  DateTime? completedAt,
  RecurrenceRule? rule,
  bool? isRecurring,
  List<Subtask> subtasks = const [],
}) {
  return Task(
    id: 'task',
    userId: 'user',
    title: 'Task',
    status: status,
    priority: priority,
    dueAt: dueAt,
    durationMins: durationMins,
    completedAt: completedAt,
    recurrenceId: rule?.id,
    isRecurring: isRecurring ?? rule != null,
    recurrence: rule,
    subtasks: subtasks,
    createdAt: DateTime(2026, 11, 1),
    updatedAt: DateTime(2026, 11, 1),
  );
}

Task event(DateTime start, DateTime? end, {bool allDay = false}) {
  return Task(
    id: 'event',
    userId: 'user',
    title: 'Event',
    status: 'pending',
    priority: 'medium',
    kind: 'event',
    dueAt: start,
    endAt: end,
    eventAllDay: allDay,
    isRecurring: false,
    createdAt: DateTime(2026, 11, 1),
    updatedAt: DateTime(2026, 11, 1),
  );
}

RecurrenceRule rule(
  String frequency, {
  int interval = 1,
  List<String>? days,
  DateTime? endDate,
  int? maxCount,
}) {
  return RecurrenceRule(
    id: 'rule',
    userId: 'user',
    frequency: frequency,
    interval: interval,
    daysOfWeek: days,
    endDate: endDate,
    maxCount: maxCount,
    createdAt: DateTime(2026, 11, 1),
  );
}

Subtask subtask(int position, {bool isDone = false}) {
  return Subtask(
    id: 'subtask-$position',
    taskId: 'task',
    title: 'Step $position',
    isDone: isDone,
    position: position,
    createdAt: DateTime(2026, 11, 1),
    updatedAt: DateTime(2026, 11, 1),
  );
}

void main() {
  group('detailDateLabel', () {
    test('says there is no date for an undated task', () {
      expect(detailDateLabel(task(), now), 'No date set');
    });

    test('gives weekday, day and month in the current year', () {
      expect(detailDateLabel(task(dueAt: dec(1, 10, 30)), now), 'Tue 1 Dec');
      expect(detailDateLabel(task(dueAt: dec(14)), now), 'Mon 14 Dec');
    });

    test('adds the year when it is not the current one', () {
      expect(
        detailDateLabel(task(dueAt: DateTime(2027, 12, 1, 9)), now),
        'Wed 1 Dec 2027',
      );
      expect(
        detailDateLabel(task(dueAt: DateTime(2025, 12, 31)), now),
        'Wed 31 Dec 2025',
      );
    });

    test('reads a UTC due time as local', () {
      expect(
        detailDateLabel(task(dueAt: dec(1, 10, 30).toUtc()), now),
        'Tue 1 Dec',
      );
    });
  });

  group('detailTimeLabel', () {
    test('is null for an undated task', () {
      expect(detailTimeLabel(task()), isNull);
    });

    test('says all day for a task due at local midnight', () {
      expect(detailTimeLabel(task(dueAt: dec(1))), 'All day');
      expect(detailTimeLabel(task(dueAt: dec(1), durationMins: 60)), 'All day');
    });

    test('gives the due time when there is no duration', () {
      expect(detailTimeLabel(task(dueAt: dec(1, 10, 30))), '10:30');
      expect(
        detailTimeLabel(task(dueAt: dec(1, 10, 30), durationMins: 0)),
        '10:30',
      );
    });

    test('gives start and end, 24-hour, when there is a duration', () {
      expect(
        detailTimeLabel(task(dueAt: dec(1, 10, 30), durationMins: 90)),
        '10:30 – 12:00',
      );
      expect(
        detailTimeLabel(task(dueAt: dec(1, 9, 5), durationMins: 480)),
        '09:05 – 17:05',
      );
    });
  });

  group('detailDurationLabel', () {
    test('says none for no duration', () {
      expect(detailDurationLabel(task()), 'None');
      expect(detailDurationLabel(task(durationMins: 0)), 'None');
    });

    test('gives minutes, hours, or both', () {
      expect(detailDurationLabel(task(durationMins: 45)), '45m');
      expect(detailDurationLabel(task(durationMins: 120)), '2h');
      expect(detailDurationLabel(task(durationMins: 90)), '1h 30m');
    });
  });

  test('detailPriorityLabel names each priority', () {
    expect(detailPriorityLabel(task(priority: 'low')), 'Low');
    expect(detailPriorityLabel(task(priority: 'medium')), 'Medium');
    expect(detailPriorityLabel(task(priority: 'high')), 'High');
    expect(detailPriorityLabel(task(priority: 'urgent')), 'Urgent');
  });

  group('detailRepeatLabel', () {
    test('says never for a task that does not repeat', () {
      expect(detailRepeatLabel(task()), 'Never');
    });

    test('says never for a stopped series that still has its rule', () {
      expect(
        detailRepeatLabel(task(rule: rule('weekly'), isRecurring: false)),
        'Never',
      );
    });

    test('says never for a repeating task whose rule is missing', () {
      expect(detailRepeatLabel(task(isRecurring: true)), 'Never');
    });

    test('names each frequency at interval 1', () {
      expect(detailRepeatLabel(task(rule: rule('daily'))), 'Daily');
      expect(detailRepeatLabel(task(rule: rule('weekly'))), 'Weekly');
      expect(detailRepeatLabel(task(rule: rule('monthly'))), 'Monthly');
    });

    test('counts the units at an interval above 1', () {
      expect(
        detailRepeatLabel(task(rule: rule('daily', interval: 2))),
        'Every 2 days',
      );
      expect(
        detailRepeatLabel(task(rule: rule('weekly', interval: 2))),
        'Every 2 weeks',
      );
      expect(
        detailRepeatLabel(task(rule: rule('monthly', interval: 3))),
        'Every 3 months',
      );
    });

    test('leaves out weekdays and the end of the series', () {
      expect(
        detailRepeatLabel(task(
          rule: rule(
            'weekly',
            days: ['mon', 'wed'],
            endDate: DateTime(2027, 1, 31),
            maxCount: 10,
          ),
        )),
        'Weekly',
      );
      expect(
        detailRepeatLabel(task(
          rule: rule('weekly', interval: 2, days: ['fri'], maxCount: 4),
        )),
        'Every 2 weeks',
      );
    });
  });

  group('detailStatusLabel', () {
    test('names pending and ongoing', () {
      expect(detailStatusLabel(task(), now), 'Pending');
      expect(detailStatusLabel(task(status: 'ongoing'), now), 'Ongoing');
    });

    test('gives the time for a task finished today', () {
      expect(
        detailStatusLabel(
          task(status: 'done', completedAt: dec(1, 11, 48)),
          now,
        ),
        'Finished at 11:48',
      );
    });

    test('gives the day for a task finished on another day', () {
      expect(
        detailStatusLabel(
          task(status: 'done', completedAt: DateTime(2026, 11, 30, 23, 59)),
          now,
        ),
        'Finished on Mon 30 Nov',
      );
    });

    test('adds the year for a task finished in another year', () {
      expect(
        detailStatusLabel(
          task(status: 'done', completedAt: DateTime(2025, 12, 1, 11, 48)),
          now,
        ),
        'Finished on Mon 1 Dec 2025',
      );
    });

    test('says only finished when there is no completion time', () {
      expect(detailStatusLabel(task(status: 'done'), now), 'Finished');
    });
  });

  group('detailIsOverdue', () {
    test('is false for an undated task', () {
      expect(detailIsOverdue(task(), now), isFalse);
    });

    test('is false for a done task past its due time', () {
      expect(
        detailIsOverdue(task(status: 'done', dueAt: dec(1, 9)), now),
        isFalse,
      );
    });

    test('follows the due time for a timed task', () {
      expect(detailIsOverdue(task(dueAt: dec(1, 14, 29)), now), isTrue);
      expect(detailIsOverdue(task(dueAt: dec(1, 14, 30)), now), isFalse);
      expect(detailIsOverdue(task(dueAt: dec(1, 16)), now), isFalse);
    });

    test('holds an all-day task until its day has ended', () {
      expect(detailIsOverdue(task(dueAt: dec(1)), now), isFalse);
      expect(
        detailIsOverdue(task(dueAt: DateTime(2026, 11, 30)), now),
        isTrue,
      );
    });

    test('uses the given time, not the clock', () {
      final due = task(status: 'ongoing', dueAt: DateTime(2100, 1, 1, 9));
      expect(detailIsOverdue(due, DateTime(2100, 1, 1, 10)), isTrue);
      expect(detailIsOverdue(due, now), isFalse);
    });
  });

  group('an event', () {
    test('says Event until it is over, then Ended', () {
      expect(detailStatusLabel(event(dec(1, 15), dec(1, 16)), now), 'Event');
      expect(detailStatusLabel(event(dec(1, 14), dec(1, 15)), now), 'Event');
      expect(detailStatusLabel(event(dec(1, 13), dec(1, 14)), now), 'Ended');
    });

    test('an all-day one is over once its last day is', () {
      final days = event(dec(1), dec(2), allDay: true);

      expect(detailStatusLabel(days, dec(2, 23, 59)), 'Event');
      expect(detailStatusLabel(days, dec(3)), 'Ended');
    });

    test('When: timed on one day', () {
      expect(
        detailEventWhen(event(dec(1, 13), dec(1, 14)), now),
        ('Tue 1 Dec', '13:00 – 14:00'),
      );
      expect(
        detailEventWhen(event(dec(1, 22), dec(2)), now),
        ('Tue 1 Dec', '22:00 – 00:00'),
      );
    });

    test('When: all day on one day', () {
      expect(
        detailEventWhen(event(dec(1), dec(1), allDay: true), now),
        ('Tue 1 Dec', 'All day'),
      );
    });

    test('When: all day on several days', () {
      expect(
        detailEventWhen(event(dec(1), dec(3), allDay: true), now),
        ('Tue 1 Dec – Thu 3 Dec', 'All day'),
      );
    });

    test('When: timed across days', () {
      expect(
        detailEventWhen(event(dec(1, 22), dec(2, 1, 30)), now),
        ('Tue 1 Dec, 22:00', 'Wed 2 Dec, 01:30'),
      );
    });

    test('When: a timed one with no end shows its start', () {
      expect(
        detailEventWhen(event(dec(1, 13), null), now),
        ('Tue 1 Dec', '13:00'),
      );
    });

    test('Length gives minutes, hours, or both', () {
      String length(DateTime end) => detailEventLength(event(dec(1, 13), end));

      expect(length(dec(1, 13, 45)), '45m');
      expect(length(dec(1, 14)), '1h');
      expect(length(dec(1, 14, 30)), '1h 30m');
    });

    test('Length gives all day, or the days of a longer one', () {
      String length(DateTime end) =>
          detailEventLength(event(dec(1), end, allDay: true));

      expect(length(dec(1)), 'All day');
      expect(length(dec(2)), '2 days');
      expect(length(dec(3)), '3 days');
    });

    test('is never overdue', () {
      expect(detailIsOverdue(event(dec(1, 9), dec(1, 10)), now), isFalse);
      expect(
        detailIsOverdue(
          event(DateTime(2026, 11, 2), DateTime(2026, 11, 3), allDay: true),
          now,
        ),
        isFalse,
      );
    });

    test('has no actions, and a task has', () {
      expect(detailHasActions(event(dec(1, 13), dec(1, 14))), isFalse);
      expect(detailHasActions(task()), isTrue);
    });
  });

  test('detailSubtaskCount gives the done ones of all', () {
    expect(detailSubtaskCount(task()), '0 of 0');
    expect(
      detailSubtaskCount(task(subtasks: [
        subtask(0, isDone: true),
        subtask(1),
        subtask(2),
      ])),
      '1 of 3',
    );
  });
}
