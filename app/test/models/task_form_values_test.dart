import 'package:flutter_test/flutter_test.dart';

import 'package:taskara/models/recurrence_rule.dart';
import 'package:taskara/models/tag.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/models/task_form_values.dart';
import 'package:taskara/repositories/recurrence_repository.dart';
import 'package:taskara/screens/task/task_form_pickers.dart'
    show reminderCellLabel, reminderLeadLabel;

Task task({
  DateTime? dueAt,
  int? durationMins,
  int? reminderMins,
  bool isRecurring = false,
  String? recurrenceId,
}) {
  final created = DateTime(2027, 1, 1, 8);
  return Task(
    id: 't',
    userId: 'u',
    title: 'Pay rent',
    description: 'From the joint account',
    status: 'pending',
    priority: 'high',
    dueAt: dueAt,
    durationMins: durationMins,
    reminderMins: reminderMins,
    categoryId: 'c',
    recurrenceId: recurrenceId,
    isRecurring: isRecurring,
    createdAt: created,
    updatedAt: created,
    tags: const [
      Tag(id: 'a', userId: 'u', name: 'home'),
      Tag(id: 'b', userId: 'u', name: 'bills'),
    ],
  );
}

RecurrenceRule rule({
  required String frequency,
  int interval = 1,
  List<String>? daysOfWeek,
  int? dayOfMonth,
  int? weekOfMonth,
  int? maxCount,
}) {
  return RecurrenceRule(
    id: 'r',
    userId: 'u',
    frequency: frequency,
    interval: interval,
    daysOfWeek: daysOfWeek,
    dayOfMonth: dayOfMonth,
    weekOfMonth: weekOfMonth,
    maxCount: maxCount,
    createdAt: DateTime(2027, 1, 1),
  );
}

void main() {
  group('dueAt', () {
    test('is null with no date', () {
      const values = TaskFormValues(title: 'A', startMinutes: 600);
      expect(values.dueAt, isNull);
    });

    test('is the date at local midnight for an all-day task', () {
      final values = TaskFormValues(title: 'A', date: DateTime(2027, 3, 5, 17));
      expect(values.dueAt, DateTime(2027, 3, 5));
    });

    test('is the date at the start time', () {
      final values = TaskFormValues(
        title: 'A',
        date: DateTime(2027, 3, 5),
        startMinutes: 14 * 60 + 45,
      );
      expect(values.dueAt, DateTime(2027, 3, 5, 14, 45));
    });
  });

  group('fromTask', () {
    test('reads a timed task and gives its due time back', () {
      final source = task(dueAt: DateTime(2027, 3, 5, 14, 45), durationMins: 90);
      final values = TaskFormValues.fromTask(source, null);

      expect(values.title, 'Pay rent');
      expect(values.description, 'From the joint account');
      expect(values.priority, 'high');
      expect(values.date, DateTime(2027, 3, 5));
      expect(values.startMinutes, 14 * 60 + 45);
      expect(values.durationMins, 90);
      expect(values.categoryId, 'c');
      expect(values.tagNames, ['home', 'bills']);
      expect(values.subtaskTitles, isEmpty);
      expect(values.repeat, isNull);
      expect(values.dueAt, source.dueAt);
    });

    test('reads a task due at 00:00 as all day', () {
      final source = task(dueAt: DateTime(2027, 3, 5));
      final values = TaskFormValues.fromTask(source, null);

      expect(values.date, DateTime(2027, 3, 5));
      expect(values.startMinutes, isNull);
      expect(values.dueAt, source.dueAt);
    });

    test('reads a task with no due date', () {
      final values = TaskFormValues.fromTask(task(), null);
      expect(values.date, isNull);
      expect(values.startMinutes, isNull);
      expect(values.dueAt, isNull);
    });

    test('reads the rule of a task that repeats', () {
      final values = TaskFormValues.fromTask(
        task(dueAt: DateTime(2027, 3, 5), isRecurring: true, recurrenceId: 'r'),
        rule(
          frequency: 'weekly',
          interval: 2,
          daysOfWeek: ['mon', 'fri'],
          maxCount: 6,
        ),
      );

      final repeat = values.repeat!;
      expect(repeat.frequency, 'weekly');
      expect(repeat.interval, 2);
      expect(repeat.daysOfWeek, ['mon', 'fri']);
      expect(repeat.weekOfMonth, isNull);
      expect(repeat.maxCount, 6);
    });

    test('reads a relative monthly rule without its weekday', () {
      final values = TaskFormValues.fromTask(
        task(dueAt: DateTime(2027, 1, 29), isRecurring: true, recurrenceId: 'r'),
        rule(frequency: 'monthly', daysOfWeek: ['fri'], weekOfMonth: -1),
      );

      final repeat = values.repeat!;
      expect(repeat.frequency, 'monthly');
      expect(repeat.weekOfMonth, -1);
      expect(repeat.dayOfMonth, isNull);
      expect(repeat.daysOfWeek, isNull);
    });

    test('gives no repeat for a task whose series was stopped', () {
      final values = TaskFormValues.fromTask(
        task(dueAt: DateTime(2027, 3, 5), recurrenceId: 'r'),
        rule(frequency: 'daily'),
      );
      expect(values.repeat, isNull);
    });
  });

  group('reminderMins', () {
    test('fromTask reads the reminder, or none', () {
      final due = DateTime(2027, 3, 5, 14, 45);

      expect(
        TaskFormValues.fromTask(task(dueAt: due, reminderMins: 60), null)
            .reminderMins,
        60,
      );
      expect(
        TaskFormValues.fromTask(task(dueAt: due), null).reminderMins,
        isNull,
      );
    });

    test('a form with none has none', () {
      expect(const TaskFormValues(title: 'A').reminderMins, isNull);
      expect(const TaskFormValues(title: 'A', reminderMins: 15).reminderMins,
          15);
    });

    test('a task keeps it through its JSON', () {
      final source = task(dueAt: DateTime(2027, 3, 5, 9), reminderMins: 1440);

      final json = source.toJson();
      expect(json['reminder_mins'], 1440);

      final back = Task.fromJson(json);
      expect(back.reminderMins, 1440);
      expect(TaskFormValues.fromTask(back, null).reminderMins, 1440);
    });

    test('a task with none sends a null, with the key', () {
      final json = task().toJson();

      expect(json.containsKey('reminder_mins'), isTrue);
      expect(json['reminder_mins'], isNull);
      expect(Task.fromJson(json).reminderMins, isNull);
    });

    test('fromJson reads 1 and 10080, and nothing else out of range', () {
      Task read(Object? value) {
        final json = task().toJson()..['reminder_mins'] = value;
        return Task.fromJson(json);
      }

      expect(read(1).reminderMins, 1);
      expect(read(10080).reminderMins, 10080);
      for (final bad in <Object?>[0, -15, 10081, 1.5, '60', true, null]) {
        expect(read(bad).reminderMins, isNull, reason: '$bad');
      }
    });

    test('fromJson reads none from a copy with no key', () {
      final json = task().toJson()..remove('reminder_mins');
      expect(Task.fromJson(json).reminderMins, isNull);
    });

    test('copyWith keeps it, and takes a new one', () {
      final source = task(reminderMins: 30);

      expect(source.copyWith(title: 'B').reminderMins, 30);
      expect(source.copyWith(reminderMins: 120).reminderMins, 120);
    });

    test('the cell and pills read minutes, hours and days', () {
      expect(reminderCellLabel(null), 'None');
      expect(reminderCellLabel(15), '15 min before');
      expect(reminderCellLabel(30), '30 min before');
      expect(reminderCellLabel(60), '1 hour before');
      expect(reminderCellLabel(120), '2 hours before');
      expect(reminderCellLabel(1440), '1 day before');
      // Saved values that are not a pill.
      expect(reminderCellLabel(45), '45 min before');
      expect(reminderCellLabel(90), '90 min before');
      expect(reminderCellLabel(180), '3 hours before');
      expect(reminderCellLabel(2880), '2 days before');
      expect(reminderCellLabel(10080), '7 days before');
      expect(reminderCellLabel(1), '1 min before');
      expect(reminderLeadLabel(60), '1 hour');
      expect(reminderLeadLabel(1440), '1 day');
    });
  });

  group('time range', () {
    test('endMinutes adds the duration', () {
      expect(endMinutes(9 * 60, 90), 10 * 60 + 30);
    });

    test('endMinutes wraps past midnight', () {
      expect(endMinutes(23 * 60, 120), 60);
      expect(endMinutes(23 * 60, 60), 0);
    });

    test('durationFromRange measures a range within the day', () {
      expect(durationFromRange(9 * 60, 10 * 60 + 30), 90);
    });

    test('durationFromRange takes an earlier end as the next day', () {
      expect(durationFromRange(23 * 60, 60), 120);
    });

    test('durationFromRange takes an end at the start as a whole day', () {
      expect(durationFromRange(9 * 60, 9 * 60), 24 * 60);
    });

    test('the two are each other\'s reverse', () {
      const start = 22 * 60 + 15;
      expect(durationFromRange(start, endMinutes(start, 200)), 200);
    });
  });

  group('event', () {
    EventTimes timed(DateTime start, DateTime end) => EventTimes(
          startDay: start,
          startMinutes: start.hour * 60 + start.minute,
          endDay: end,
          endMinutes: end.hour * 60 + end.minute,
        );
    final lunch = timed(DateTime(2027, 3, 5, 13), DateTime(2027, 3, 5, 14, 30));

    /// What is stored of it: due_at, end_at and is_all_day.
    (DateTime?, DateTime?, bool) stored(EventTimes event) {
      final values = TaskFormValues(title: 'A', event: event);
      expect(values.kind, 'event');
      return (values.dueAt, values.endAt, values.eventAllDay);
    }

    test('a task has no end and is none', () {
      final values = TaskFormValues(title: 'A', date: DateTime(2027, 3, 5));

      expect(values.kind, 'task');
      expect(values.endAt, isNull);
      expect(values.eventAllDay, isFalse);
    });

    test('a timed event is stored with its start and end', () {
      expect(
        stored(lunch),
        (DateTime(2027, 3, 5, 13), DateTime(2027, 3, 5, 14, 30), false),
      );
    });

    test('a one-day all-day event is stored at the midnight of its day', () {
      final day = DateTime(2027, 3, 5);

      expect(stored(lunch.withAllDay(true)), (day, day, true));
    });

    test('a three-day all-day event ends at the midnight of its last day', () {
      final event =
          lunch.withAllDay(true).endingAt(day: DateTime(2027, 3, 7));

      expect(
        stored(event),
        (DateTime(2027, 3, 5), DateTime(2027, 3, 7), true),
      );
    });

    /// [event] saved, then read back as the edit form does.
    TaskFormValues reread(TaskFormValues event) {
      final created = DateTime(2027, 1, 1, 8);
      return TaskFormValues.fromTask(
        Task(
          id: 'e',
          userId: 'u',
          title: event.title,
          status: 'pending',
          priority: 'medium',
          kind: event.kind,
          dueAt: event.dueAt?.toUtc(),
          endAt: event.endAt?.toUtc(),
          eventAllDay: event.eventAllDay,
          location: event.location,
          reminderMins: event.reminderMins,
          isRecurring: false,
          createdAt: created,
          updatedAt: created,
        ),
        null,
      );
    }

    test('fromTask reads a timed event as it was saved', () {
      final saved = TaskFormValues(
        title: 'Lunch',
        event: lunch,
        location: 'Java House',
        reminderMins: 15,
      );
      final back = reread(saved);

      expect(back.kind, 'event');
      expect(back.event, lunch);
      expect(back.location, 'Java House');
      expect(back.reminderMins, 15);
      expect(
        (back.dueAt, back.endAt, back.eventAllDay),
        (saved.dueAt, saved.endAt, false),
      );
      expect(back.sameEventAs(saved), isTrue);
    });

    test('fromTask reads a three-day all-day event as it was saved', () {
      final saved = TaskFormValues(
        title: 'Conference',
        event: lunch.withAllDay(true).endingAt(day: DateTime(2027, 3, 7)),
      );
      final back = reread(saved);

      expect(back.event!.startDay, DateTime(2027, 3, 5));
      expect(back.event!.endDay, DateTime(2027, 3, 7));
      expect(
        (back.dueAt, back.endAt, back.eventAllDay),
        (DateTime(2027, 3, 5), DateTime(2027, 3, 7), true),
      );
      expect(back.sameEventAs(saved), isTrue);
    });

    test('moving the start keeps the length', () {
      final later = lunch.startingAt(minutes: 23 * 60);
      expect(later.start, DateTime(2027, 3, 5, 23));
      expect(later.end, DateTime(2027, 3, 6, 0, 30));

      final moved = later.startingAt(day: DateTime(2027, 2, 28));
      expect(moved.start, DateTime(2027, 2, 28, 23));
      expect(moved.end, DateTime(2027, 3, 1, 0, 30));

      final days = lunch
          .withAllDay(true)
          .endingAt(day: DateTime(2027, 3, 7))
          .startingAt(day: DateTime(2027, 3, 30));
      expect(days.start, DateTime(2027, 3, 30));
      expect(days.end, DateTime(2027, 4, 1));
    });

    test('an end at or before the start snaps to 15 minutes after it', () {
      final snapped = DateTime(2027, 3, 5, 13, 15);

      expect(lunch.endingAt(minutes: 13 * 60).end, snapped);
      expect(lunch.endingAt(minutes: 9 * 60).end, snapped);
      expect(lunch.endingAt(day: DateTime(2027, 3, 4)).end, snapped);
      expect(lunch.endingAt(minutes: 13 * 60 + 15).end, snapped);

      final late = timed(DateTime(2027, 3, 5, 23, 45), DateTime(2027, 3, 6, 1));
      expect(
        late.endingAt(day: DateTime(2027, 3, 5)).end,
        DateTime(2027, 3, 6),
      );
    });

    test('an all-day end before the start snaps to the first day', () {
      final event =
          lunch.withAllDay(true).endingAt(day: DateTime(2027, 3, 1));

      expect(event.end, DateTime(2027, 3, 5));
    });

    test('turning all day off brings the times back on the dates', () {
      final event = lunch
          .withAllDay(true)
          .startingAt(day: DateTime(2027, 3, 8))
          .endingAt(day: DateTime(2027, 3, 9))
          .withAllDay(false);

      expect(event.start, DateTime(2027, 3, 8, 13));
      expect(event.end, DateTime(2027, 3, 9, 14, 30));
      expect(lunch.withAllDay(true).withAllDay(false), lunch);
    });

    test('turning all day off with no times gives 09:00 to 10:00', () {
      final event = EventTimes(
        startDay: DateTime(2027, 3, 5),
        endDay: DateTime(2027, 3, 6),
        allDay: true,
      ).withAllDay(false);

      expect(event.start, DateTime(2027, 3, 5, 9));
      expect(event.end, DateTime(2027, 3, 6, 10));
    });

    test('opens at the next full hour of the day, for an hour', () {
      final now = DateTime(2027, 3, 5, 12, 20);
      final today = EventTimes.opening(null, now);
      final other = EventTimes.opening(DateTime(2027, 3, 9), now);

      expect(today.start, DateTime(2027, 3, 5, 13));
      expect(today.end, DateTime(2027, 3, 5, 14));
      expect(today.allDay, isFalse);
      expect(other.start, DateTime(2027, 3, 9, 13));
      expect(other.end, DateTime(2027, 3, 9, 14));
    });

    test('late in the evening it opens at midnight', () {
      final now = DateTime(2027, 3, 5, 23, 20);

      // Today's next hour is tomorrow; another day is not left.
      expect(EventTimes.opening(now, now).start, DateTime(2027, 3, 6));
      expect(
        EventTimes.opening(DateTime(2027, 3, 9), now).start,
        DateTime(2027, 3, 9),
      );
      expect(
        EventTimes.opening(null, DateTime(2027, 3, 5, 22, 20)).end,
        DateTime(2027, 3, 6),
      );
    });
  });

  group('cleanTagName', () {
    test('trims, strips the leading # and lower-cases', () {
      expect(cleanTagName('  #Work '), 'work');
      expect(cleanTagName('##Deep Work'), 'deep work');
      expect(cleanTagName('# home'), 'home');
    });

    test('keeps a # that is not leading', () {
      expect(cleanTagName('c#'), 'c#');
    });

    test('gives null when nothing is left', () {
      expect(cleanTagName(''), isNull);
      expect(cleanTagName('   '), isNull);
      expect(cleanTagName(' # '), isNull);
    });
  });

  group('monthlyWeekOf', () {
    test('gives 1 for the first of its weekday', () {
      expect(monthlyWeekOf(DateTime(2026, 12, 4)), 1);
      expect(monthlyWeekOf(DateTime(2026, 12, 7)), 1);
    });

    test('gives 2 and 3 for the second and third', () {
      expect(monthlyWeekOf(DateTime(2026, 12, 8)), 2);
      expect(monthlyWeekOf(DateTime(2027, 2, 21)), 3);
    });

    test('gives 4 for the fourth when a fifth follows', () {
      expect(monthlyWeekOf(DateTime(2026, 12, 22)), 4);
      expect(monthlyWeekOf(DateTime(2026, 12, 24)), 4);
    });

    test('gives -1 within the last 7 days of the month', () {
      expect(monthlyWeekOf(DateTime(2026, 12, 25)), -1);
      expect(monthlyWeekOf(DateTime(2026, 12, 31)), -1);
    });

    test('gives -1 for a date that is both the fourth and the last', () {
      // February 2027 has 28 days: the 22nd is its fourth and last Monday.
      expect(monthlyWeekOf(DateTime(2027, 2, 22)), -1);
      expect(monthlyWeekOf(DateTime(2027, 2, 28)), -1);
    });
  });

  test('RecurrenceSettings matches a rule by its week of the month', () {
    final last = rule(frequency: 'monthly', daysOfWeek: ['fri'], weekOfMonth: -1);
    expect(
      const RecurrenceSettings(
        frequency: 'monthly',
        daysOfWeek: ['fri'],
        weekOfMonth: -1,
      ).matches(last),
      isTrue,
    );
    expect(
      const RecurrenceSettings(
        frequency: 'monthly',
        daysOfWeek: ['fri'],
        weekOfMonth: 4,
      ).matches(last),
      isFalse,
    );
  });
}
