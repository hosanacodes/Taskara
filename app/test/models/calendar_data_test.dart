import 'package:flutter_test/flutter_test.dart';

import 'package:taskara/models/calendar_data.dart';
import 'package:taskara/models/recurrence_rule.dart';
import 'package:taskara/models/task.dart';

/// Tuesday 1 December 2026, 14:30 local.
final now = DateTime(2026, 12, 1, 14, 30);

/// The given day of December 2026; day 0 is Monday 30 November.
DateTime dec(int day, [int hour = 0, int minute = 0]) =>
    DateTime(2026, 12, day, hour, minute);

/// Monday 30 November to Sunday 6 December.
final week = calendarWeekRange(now);

Task task(
  String id, {
  String? title,
  String status = 'pending',
  DateTime? dueAt,
  DateTime? startAt,
  int? durationMins,
  String? categoryId,
  String? ruleId,
  bool? isRecurring,
  DateTime? deletedAt,
}) {
  return Task(
    id: id,
    userId: 'user',
    title: title ?? id,
    status: status,
    priority: 'medium',
    dueAt: dueAt,
    startAt: startAt,
    durationMins: durationMins,
    categoryId: categoryId,
    recurrenceId: ruleId,
    isRecurring: isRecurring ?? ruleId != null,
    completedAt: status == 'done' ? now : null,
    deletedAt: deletedAt,
    createdAt: DateTime(2026, 11, 1),
    updatedAt: DateTime(2026, 11, 1),
  );
}

Task event(
  String id,
  DateTime dueAt, {
  DateTime? endAt,
  bool allDay = false,
  String? ruleId,
}) {
  return task(id, dueAt: dueAt, ruleId: ruleId)
      .copyWith(kind: 'event', endAt: endAt, eventAllDay: allDay);
}

RecurrenceRule rule(
  String frequency, {
  List<String>? days,
  DateTime? endDate,
  int? maxCount,
}) {
  return RecurrenceRule(
    id: 'rule',
    userId: 'user',
    frequency: frequency,
    interval: 1,
    daysOfWeek: days,
    endDate: endDate,
    maxCount: maxCount,
    createdAt: DateTime(2026, 11, 1),
  );
}

List<CalendarDay> build(
  List<Task> tasks, {
  RecurrenceRule? repeat,
  CalendarRange? range,
  Map<String, int> seriesCounts = const {},
}) {
  return buildCalendarDays(
    tasks,
    rules: {if (repeat != null) repeat.id: repeat},
    range: range ?? week,
    now: now,
    seriesCounts: seriesCounts,
  );
}

List<CalendarEntry> entries(List<CalendarDay> days) =>
    [for (final day in days) ...day.entries];

List<DateTime> projectedDates(List<CalendarDay> days) => [
      for (final entry in entries(days))
        if (entry.isProjected) entry.date,
    ];

CalendarDay dayOf(List<CalendarDay> days, DateTime date) =>
    days.singleWhere((day) => day.date == date);

void main() {
  group('which day a task is on', () {
    test('a task with only a due date shows on that day', () {
      final days = build([task('a', dueAt: dec(3, 9))]);

      expect(dayOf(days, dec(3)).entries.single.task.id, 'a');
      expect(entries(days), hasLength(1));
    });

    test('every day of the range is returned, empty ones too', () {
      final days = build([]);

      expect(days.map((d) => d.date), [for (var i = 0; i <= 6; i++) dec(i)]);
      expect(days.every((d) => d.entries.isEmpty), isTrue);
      expect(days.every((d) => d.totalCount == 0 && d.doneCount == 0), isTrue);
    });

    test('a task with no due date is left out', () {
      final days = build([task('a', startAt: dec(2, 9))]);

      expect(entries(days), isEmpty);
    });

    test('the start date is ignored', () {
      final days = build([task('a', startAt: dec(2, 9), dueAt: dec(4, 9))]);

      expect(dayOf(days, dec(2)).entries, isEmpty);
      expect(dayOf(days, dec(4)).entries.single.start, dec(4, 9));
    });

    test('a done task stays on its due day and counts as done', () {
      final days = build([task('a', status: 'done', dueAt: dec(0, 9))]);
      final monday = dayOf(days, dec(0));

      expect(monday.entries.single.isDone, isTrue);
      expect(monday.entries.single.isOverdue, isFalse);
      expect(monday.totalCount, 1);
      expect(monday.doneCount, 1);
      expect(dayOf(days, dec(1)).entries, isEmpty);
    });

    test('pending and ongoing tasks are included and not done', () {
      final days = build([
        task('a', dueAt: dec(2, 9)),
        task('b', status: 'ongoing', dueAt: dec(2, 10)),
      ]);
      final wednesday = dayOf(days, dec(2));

      expect(wednesday.totalCount, 2);
      expect(wednesday.doneCount, 0);
    });

    test('a deleted task is left out', () {
      final days = build([task('a', dueAt: dec(2), deletedAt: dec(1))]);

      expect(entries(days), isEmpty);
    });

    test('a task due outside the range is left out', () {
      final days = build([
        task('before', dueAt: dec(-1, 23, 59)),
        task('after', dueAt: dec(7)),
      ]);

      expect(entries(days), isEmpty);
    });
  });

  group('time of day', () {
    test('all-day sorts first, then by time, then by title', () {
      final days = build([
        task('late', title: 'Apple', dueAt: dec(2, 18)),
        task('nine-b', title: 'beta', dueAt: dec(2, 9)),
        task('nine-a', title: 'Alpha', dueAt: dec(2, 9)),
        task('whole', title: 'Zebra', dueAt: dec(2)),
      ]);

      expect(
        dayOf(days, dec(2)).entries.map((e) => e.task.id),
        ['whole', 'nine-a', 'nine-b', 'late'],
      );
    });

    test('an all-day entry has no start or end', () {
      final entry =
          entries(build([task('a', dueAt: dec(2), durationMins: 30)])).single;

      expect(entry.isAllDay, isTrue);
      expect(entry.start, isNull);
      expect(entry.end, isNull);
    });

    test('the end time comes from the duration', () {
      final days = build([
        task('a', dueAt: dec(2, 10, 30), durationMins: 90),
        task('b', dueAt: dec(3, 10, 30)),
      ]);
      final withDuration = dayOf(days, dec(2)).entries.single;
      final without = dayOf(days, dec(3)).entries.single;

      expect(withDuration.isAllDay, isFalse);
      expect(withDuration.start, dec(2, 10, 30));
      expect(withDuration.end, dec(2, 12));
      expect(without.start, dec(3, 10, 30));
      expect(without.end, isNull);
    });
  });

  group('overdue', () {
    test('a timed task earlier today is overdue, a later one is not', () {
      final days = build([
        task('earlier', dueAt: dec(1, 9)),
        task('later', dueAt: dec(1, 15)),
      ]);

      expect(
        dayOf(days, dec(1)).entries.map((e) => e.isOverdue),
        [true, false],
      );
    });

    test('an all-day task due today is not overdue', () {
      final entry = entries(build([task('a', dueAt: dec(1))])).single;

      expect(entry.isAllDay, isTrue);
      expect(entry.isOverdue, isFalse);
    });

    test('an overdue task stays on its past day', () {
      final days = build([task('a', dueAt: dec(0))]);

      expect(dayOf(days, dec(0)).entries.single.isOverdue, isTrue);
      expect(dayOf(days, dec(1)).entries, isEmpty);
    });
  });

  group('projected occurrences', () {
    test('a daily repeat fills the rest of the week', () {
      final days = build(
        [
          task(
            'run',
            title: 'Morning run',
            dueAt: dec(0, 8),
            durationMins: 30,
            categoryId: 'health',
            ruleId: 'rule',
          ),
        ],
        repeat: rule('daily'),
      );

      expect(dayOf(days, dec(0)).entries.single.isProjected, isFalse);
      expect(projectedDates(days), [for (var i = 2; i <= 6; i++) dec(i)]);

      final tomorrow = dayOf(days, dec(2));
      final entry = tomorrow.entries.single;
      expect(entry.task.title, 'Morning run');
      expect(entry.task.categoryId, 'health');
      expect(entry.task.durationMins, 30);
      expect(entry.start, dec(2, 8));
      expect(entry.end, dec(2, 8, 30));
      expect(entry.isRecurring, isTrue);
      expect(entry.isDone, isFalse);
      expect(entry.isOverdue, isFalse);
      expect(tomorrow.totalCount, 1);
      expect(tomorrow.doneCount, 0);
    });

    test('a daily task open since 23 November projects from 2 December', () {
      final days = build(
        [task('a', dueAt: dec(-7, 8), ruleId: 'rule')],
        repeat: rule('daily'),
        range: (first: dec(-7), last: dec(6)),
      );

      expect(projectedDates(days), [for (var i = 2; i <= 6; i++) dec(i)]);
      // The open task itself stays on its own day, overdue.
      final own = dayOf(days, dec(-7)).entries.single;
      expect(own.isProjected, isFalse);
      expect(own.isOverdue, isTrue);
      // 24 November to today are empty.
      expect(
        [for (var i = -6; i <= 1; i++) ...dayOf(days, dec(i)).entries],
        isEmpty,
      );
    });

    test('nothing is projected onto today', () {
      // 18:00 today is still to come.
      final tasks = [task('a', dueAt: dec(0, 18), ruleId: 'rule')];

      final today = build(
        tasks,
        repeat: rule('daily'),
        range: calendarDayRange(now),
      );
      final fromToday = build(
        tasks,
        repeat: rule('daily'),
        range: (first: dec(1), last: dec(2)),
      );

      expect(entries(today), isEmpty);
      expect(projectedDates(fromToday), [dec(2)]);
    });

    test('a weekly repeat lands on its weekdays', () {
      final days = build(
        [task('a', dueAt: dec(0, 8), ruleId: 'rule')],
        repeat: rule('weekly', days: ['mon', 'thu', 'sat']),
      );

      expect(projectedDates(days), [dec(3), dec(5)]);
    });

    test('an all-day repeat is projected as all-day', () {
      final days = build(
        [task('a', dueAt: dec(5), ruleId: 'rule')],
        repeat: rule('daily'),
      );
      final entry = dayOf(days, dec(6)).entries.single;

      expect(entry.isProjected, isTrue);
      expect(entry.isAllDay, isTrue);
      expect(entry.start, isNull);
    });

    test('an open task due before the range still reaches into it', () {
      final days = build(
        [task('a', dueAt: dec(-7, 8), ruleId: 'rule')],
        repeat: rule('weekly'),
        range: calendarWeekRange(dec(8)),
      );

      expect(projectedDates(days), [dec(7)]);
      expect(entries(days), hasLength(1));
    });

    test('nothing is projected before the task\'s own due date', () {
      final days = build(
        [task('a', dueAt: dec(4, 8), ruleId: 'rule')],
        repeat: rule('daily'),
      );

      expect(projectedDates(days), [dec(5), dec(6)]);
    });

    test('stops at the rule\'s end date', () {
      final days = build(
        [task('a', dueAt: dec(0, 8), ruleId: 'rule')],
        repeat: rule('daily', endDate: dec(3)),
      );

      expect(projectedDates(days), [dec(2), dec(3)]);
    });

    test('stops at the rule\'s count', () {
      final days = build(
        [task('a', dueAt: dec(0, 8), ruleId: 'rule')],
        repeat: rule('daily', maxCount: 3),
      );

      expect(projectedDates(days), [dec(2), dec(3)]);
    });

    test('skipped past days do not use up the number', () {
      final days = build(
        [task('a', dueAt: dec(-7, 8), ruleId: 'rule')],
        repeat: rule('daily', maxCount: 3),
      );

      expect(projectedDates(days), [dec(2), dec(3)]);
    });

    test('tasks the series already has count towards the number', () {
      final days = build(
        [task('a', dueAt: dec(0, 8), ruleId: 'rule')],
        repeat: rule('daily', maxCount: 3),
        // One more than the range shows, made before it.
        seriesCounts: {'rule': 2},
      );

      expect(projectedDates(days), [dec(2)]);
    });

    test('occurrences between tomorrow and the range count towards the number',
        () {
      final days = build(
        [task('a', dueAt: dec(0, 8), ruleId: 'rule')],
        repeat: rule('daily', maxCount: 8),
        range: calendarWeekRange(dec(7)),
      );

      // 2 to 6 December use five of the seven that are left.
      expect(projectedDates(days), [dec(7), dec(8)]);
    });

    test('a done task projects nothing', () {
      final days = build(
        [task('a', status: 'done', dueAt: dec(0, 8), ruleId: 'rule')],
        repeat: rule('daily'),
      );

      expect(projectedDates(days), isEmpty);
    });

    test('a stopped series projects nothing', () {
      final days = build(
        [task('a', dueAt: dec(0, 8), ruleId: 'rule', isRecurring: false)],
        repeat: rule('daily'),
      );

      expect(projectedDates(days), isEmpty);
    });

    test('no duplicate on a day that has a real task of the series', () {
      final days = build(
        [
          task('open', dueAt: dec(0, 8), ruleId: 'rule'),
          task('real', status: 'done', dueAt: dec(2, 8), ruleId: 'rule'),
        ],
        repeat: rule('daily'),
      );

      expect(dayOf(days, dec(2)).entries.single.task.id, 'real');
      expect(projectedDates(days), [dec(3), dec(4), dec(5), dec(6)]);
    });

    test('two open tasks of a series do not double a day', () {
      final days = build(
        [
          task('older', dueAt: dec(0, 8), ruleId: 'rule'),
          task('newer', dueAt: dec(2, 8), ruleId: 'rule'),
        ],
        repeat: rule('daily'),
      );

      // Today, between the two, stays empty.
      expect(days.map((d) => d.totalCount), [1, 0, 1, 1, 1, 1, 1]);
    });
  });

  group('events', () {
    /// Each entry as (day of December, spanDay, spanDays).
    List<(int, int, int)> spans(List<CalendarDay> days) => [
          for (final entry in entries(days))
            (entry.date.difference(dec(0)).inDays, entry.spanDay, entry.spanDays),
        ];

    test('a timed one-day event is on its day only', () {
      final days = build([event('e', dec(3, 9), endAt: dec(3, 10))]);

      expect(spans(days), [(3, 1, 1)]);
      final entry = entries(days).single;
      expect(entry.isEvent, isTrue);
      expect(entry.isAllDay, isFalse);
      expect(entry.start, dec(3, 9));
    });

    test('a timed event without a later end is on its first day only', () {
      expect(spans(build([event('e', dec(3, 9))])), [(3, 1, 1)]);
      expect(
        spans(build([event('e', dec(3, 9), endAt: dec(3, 9))])),
        [(3, 1, 1)],
      );
    });

    test('an all-day event is on every day to its last', () {
      final days = build([event('e', dec(2), endAt: dec(4), allDay: true)]);

      expect(spans(days), [(2, 1, 3), (3, 2, 3), (4, 3, 3)]);
      expect(entries(days).every((e) => e.isEvent && e.isAllDay), isTrue);
    });

    test('a one-day all-day event is on its day only', () {
      final days = build([
        event('same', dec(2), endAt: dec(2), allDay: true),
        event('none', dec(4), allDay: true),
      ]);

      expect(spans(days), [(2, 1, 1), (4, 1, 1)]);
    });

    test('days before the range count in the span', () {
      final days = build([event('e', dec(-2), endAt: dec(1), allDay: true)]);

      expect(spans(days), [(0, 3, 4), (1, 4, 4)]);
    });

    test('days after the range count in the span', () {
      final days = build([event('e', dec(6), endAt: dec(8), allDay: true)]);

      expect(spans(days), [(6, 1, 3)]);
    });

    test('a timed event past midnight is on both days', () {
      final days = build([event('e', dec(2, 22), endAt: dec(3, 2))]);

      expect(spans(days), [(2, 1, 2), (3, 2, 2)]);
    });

    test('a timed event ending at midnight is on its first day only', () {
      final days = build([event('e', dec(2, 22), endAt: dec(3))]);

      expect(spans(days), [(2, 1, 1)]);
    });

    test('a repeating event is projected ahead, as an event', () {
      final days = build(
        [event('e', dec(2, 9), endAt: dec(2, 10), ruleId: 'rule')],
        repeat: rule('daily'),
      );

      expect(spans(days), [for (var i = 2; i <= 6; i++) (i, 1, 1)]);
      expect(projectedDates(days), [for (var i = 3; i <= 6; i++) dec(i)]);
      final last = entries(days).last;
      expect(last.isEvent, isTrue);
      expect(last.isEnded, isFalse);
      expect(last.start, dec(6, 9));
      expect(eventTimeText(last), '09:00 – 10:00');
      // What a tap opens.
      expect(last.task.id, 'e');
    });

    test('one from before the range is projected into it', () {
      final days = build(
        [event('e', dec(2, 9), endAt: dec(2, 10), ruleId: 'rule')],
        repeat: rule('daily'),
        range: calendarWeekRange(dec(9)),
      );

      expect(projectedDates(days), [for (var i = 7; i <= 13; i++) dec(i)]);
    });

    test('an all-day event of today is projected from tomorrow', () {
      final days = build(
        [event('e', dec(1), endAt: dec(1), allDay: true, ruleId: 'rule')],
        repeat: rule('daily'),
      );

      expect(spans(days), [for (var i = 1; i <= 6; i++) (i, 1, 1)]);
      expect(entries(days).every((e) => e.isAllDay), isTrue);
    });

    test('only the latest event projects, and only while it is open', () {
      final over = event('a', dec(1, 9), endAt: dec(1, 10), ruleId: 'rule');
      final open = event('b', dec(3, 9), endAt: dec(3, 10), ruleId: 'rule');

      expect(projectedDates(build([over], repeat: rule('daily'))), isEmpty);
      expect(
        projectedDates(build([open, over], repeat: rule('daily'))),
        [dec(4), dec(5), dec(6)],
      );
      // Two open ones do not double a day.
      final both = build(
        [event('c', dec(2, 9), endAt: dec(2, 10), ruleId: 'rule'), open],
        repeat: rule('daily'),
      );
      expect(spans(both), [for (var i = 2; i <= 6; i++) (i, 1, 1)]);
    });

    test('a latest event that no longer repeats projects nothing', () {
      final days = build(
        [
          event('a', dec(2, 9), endAt: dec(2, 10), ruleId: 'rule'),
          event('b', dec(3, 9), endAt: dec(3, 10), ruleId: 'rule')
              .copyWith(isRecurring: false),
        ],
        repeat: rule('daily'),
      );

      expect(projectedDates(days), isEmpty);
    });

    test('a projected event covers all its days', () {
      final days = build(
        [event('e', dec(-5), endAt: dec(-4), allDay: true, ruleId: 'rule')],
        repeat: rule('weekly'),
      );
      // Over by now: nothing comes of it.
      expect(spans(days), isEmpty);

      final open = build(
        [event('e', dec(2), endAt: dec(3), allDay: true, ruleId: 'rule')],
        repeat: rule('weekly'),
        range: calendarWeekRange(dec(9)),
      );
      expect(spans(open), [(9, 1, 2), (10, 2, 2)]);
      expect(projectedDates(open), [dec(9), dec(10)]);
    });

    test('occurrences that meet on a day are told apart', () {
      final days = build(
        [event('e', dec(2), endAt: dec(3), allDay: true, ruleId: 'rule')],
        repeat: rule('daily'),
      );

      expect(dayOf(days, dec(5)).entries, hasLength(2));
      for (final day in days) {
        final keys = day.entries.map(calendarEntryKey);
        expect(keys.toSet(), hasLength(day.entries.length));
      }
    });

    test('projected events stop at the end date and the number', () {
      List<DateTime> dates(RecurrenceRule repeat) => projectedDates(build(
            [event('e', dec(2, 9), endAt: dec(2, 10), ruleId: 'rule')],
            repeat: repeat,
          ));

      expect(dates(rule('daily', endDate: dec(4))), [dec(3), dec(4)]);
      expect(dates(rule('daily', maxCount: 2)), [dec(3)]);
    });

    test('later days of a timed event sort with the all-day entries', () {
      final days = build([
        task('early', dueAt: dec(2, 8)),
        task('next early', dueAt: dec(3, 1)),
        task('zebra', dueAt: dec(3)),
        event('party', dec(2, 22), endAt: dec(3, 2)),
      ]);
      List<String> idsOn(int day) =>
          [for (final entry in dayOf(days, dec(day)).entries) entry.task.id];

      expect(idsOn(2), ['early', 'party']);
      expect(idsOn(3), ['party', 'zebra', 'next early']);
    });

    test('the time text of a timed one-day event is its range', () {
      String text(DateTime? end) => eventTimeText(
            entries(build([event('e', dec(3, 13), endAt: end)])).single,
          );

      expect(text(dec(3, 14)), '13:00 – 14:00');
      expect(text(dec(4)), '13:00 – 00:00');
      expect(text(null), '13:00');
    });

    test('the time text of a one-day all-day event is All day', () {
      final days = build([event('e', dec(3), endAt: dec(3), allDay: true)]);

      expect(eventTimeText(entries(days).single), 'All day');
    });

    test('the time text of an event over several days counts them', () {
      List<String> texts(Task task) =>
          [for (final entry in entries(build([task]))) eventTimeText(entry)];

      expect(
        texts(event('all day', dec(2), endAt: dec(4), allDay: true)),
        ['Day 1 of 3', 'Day 2 of 3', 'Day 3 of 3'],
      );
      expect(
        texts(event('timed', dec(2, 22), endAt: dec(3, 2))),
        ['Day 1 of 2', 'Day 2 of 2'],
      );
    });

    test('an event has ended from its end, a task never has', () {
      final days = build([
        event('over', dec(1, 13), endAt: dec(1, 14)),
        event('on', dec(1, 14), endAt: dec(1, 15)),
        event('today', dec(1), endAt: dec(1), allDay: true),
        task('late', dueAt: dec(1, 9)),
      ]);

      expect(
        [
          for (final entry in entries(days))
            if (entry.isEnded) entry.task.id,
        ],
        ['over'],
      );
    });

    test('tasks are placed as they are without events', () {
      final tasks = [
        task('whole', dueAt: dec(2)),
        task('timed', dueAt: dec(2, 9), durationMins: 30),
        task('done', status: 'done', dueAt: dec(0, 9)),
        task('repeats', dueAt: dec(3, 8), ruleId: 'rule'),
      ];
      List<Object?> placed(List<CalendarDay> days) => [
            for (final e in entries(days))
              if (!e.isEvent)
                (
                  (e.task.id, e.date, e.start, e.end, e.isAllDay),
                  (e.isDone, e.isOverdue, e.isRecurring, e.isProjected),
                  (e.spanDay, e.spanDays),
                ),
          ];

      final plain = build(tasks, repeat: rule('daily'));
      final mixed = build(
        [
          event('long', dec(-1), endAt: dec(5), allDay: true),
          event('late', dec(4, 22), endAt: dec(5, 2), ruleId: 'rule'),
          ...tasks,
        ],
        repeat: rule('daily'),
        seriesCounts: {'rule': 1},
      );

      expect(placed(plain), hasLength(7));
      expect(placed(mixed), placed(plain));
    });
  });

  group('month labels', () {
    /// Each day's slots by task id, and its count of the rest.
    List<(String?, String?, int)> labels(List<Task> tasks) => [
          for (final cell in calendarWeekLabels(build(tasks), slots: 2))
            (cell.slots[0]?.task.id, cell.slots[1]?.task.id, cell.more),
        ];

    test('without long events, open tasks come before done ones', () {
      final cells = labels([
        task('done', status: 'done', dueAt: dec(1)),
        task('b', dueAt: dec(1, 9)),
        task('c', dueAt: dec(1, 10)),
        task('d', status: 'done', dueAt: dec(2)),
      ]);

      expect(cells[1], ('b', 'c', 1));
      expect(cells[2], ('d', null, 0));
      expect(cells[3], (null, null, 0));
    });

    test('a long event has the first slot of every day it covers', () {
      final cells = labels([
        event('trip', dec(2), endAt: dec(4), allDay: true),
        task('a', dueAt: dec(2)),
        event('lunch', dec(3, 13), endAt: dec(3, 14)),
        task('b', dueAt: dec(3)),
        task('c', dueAt: dec(5)),
      ]);

      expect(cells.sublist(2, 6), [
        ('trip', 'a', 0),
        ('trip', 'b', 1),
        ('trip', null, 0),
        ('c', null, 0),
      ]);
    });

    test('one from the week before, or into the next, covers its days', () {
      final cells = labels([
        event('before', dec(-2), endAt: dec(1), allDay: true),
        event('after', dec(6), endAt: dec(8), allDay: true),
      ]);

      expect(
        [for (final cell in cells) cell.$1],
        ['before', 'before', null, null, null, null, 'after'],
      );
    });

    test('each occurrence of a long repeating event has its days', () {
      final days = build(
        [event('e', dec(1), endAt: dec(2), allDay: true, ruleId: 'rule')],
        repeat: RecurrenceRule(
          id: 'rule',
          userId: 'user',
          frequency: 'daily',
          interval: 3,
          createdAt: dec(1),
        ),
      );
      final cells = calendarWeekLabels(days, slots: 2);

      expect(
        [for (final cell in cells) cell.slots[0]?.spanDay],
        [null, 1, 2, null, 1, 2, null],
      );
      expect(cells.every((cell) => cell.more == 0), isTrue);
    });

    test('a long event that meets another keeps one level', () {
      final cells = labels([
        event('first', dec(1), endAt: dec(2), allDay: true),
        event('second', dec(2), endAt: dec(4), allDay: true),
        event('third', dec(2), endAt: dec(3), allDay: true),
        task('a', dueAt: dec(3)),
      ]);

      expect(cells.sublist(1, 5), [
        ('first', null, 0),
        ('first', 'second', 1),
        ('a', 'second', 1),
        (null, 'second', 0),
      ]);
    });
  });

  group('ranges', () {
    test('a single day', () {
      final range = calendarDayRange(dec(1, 14, 30));

      expect(range, (first: dec(1), last: dec(1)));
      expect(build([], range: range), hasLength(1));
    });

    test('the week of Tue 1 Dec 2026 is 30 Nov to 6 Dec', () {
      final expected = (first: DateTime(2026, 11, 30), last: dec(6));

      expect(calendarWeekRange(dec(1)), expected);
      // Its Monday and its Sunday give the same week.
      expect(calendarWeekRange(dec(0)), expected);
      expect(calendarWeekRange(dec(6, 23, 59)), expected);
    });

    test('the December 2026 grid is Mon 30 Nov to Sun 3 Jan 2027', () {
      final range = calendarMonthRange(dec(15));

      expect(range.first, DateTime(2026, 11, 30));
      expect(range.last, DateTime(2027, 1, 3));
      expect(build([], range: range), hasLength(35));
    });

    test('a month that fills whole weeks has no other month\'s days', () {
      expect(
        calendarMonthRange(DateTime(2027, 2, 10)),
        (first: DateTime(2027, 2, 1), last: DateTime(2027, 2, 28)),
      );
    });
  });
}
