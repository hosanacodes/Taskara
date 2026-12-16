import 'package:flutter_test/flutter_test.dart';

import 'package:taskara/models/recurrence_rule.dart';
import 'package:taskara/models/subtask.dart';
import 'package:taskara/models/tag.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/services/recurrence_instance.dart';

RecurrenceRule rule(
  String frequency, {
  int interval = 1,
  List<String>? days,
  DateTime? endDate,
  int? maxCount,
}) {
  return RecurrenceRule(
    id: 'rule-1',
    userId: 'u',
    frequency: frequency,
    interval: interval,
    daysOfWeek: days,
    endDate: endDate,
    maxCount: maxCount,
    createdAt: DateTime(2026),
  );
}

Task done({
  required DateTime dueAt,
  DateTime? startAt,
  List<Subtask> subtasks = const [],
}) {
  return Task(
    id: 'task-1',
    userId: 'u',
    title: 'Water the plants',
    description: 'Balcony first',
    status: 'done',
    priority: 'high',
    startAt: startAt,
    dueAt: dueAt,
    durationMins: 15,
    reminderMins: 45,
    categoryId: 'home',
    recurrenceId: 'rule-1',
    isRecurring: true,
    completedAt: DateTime(2026, 1, 5, 10),
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 5, 10),
    tags: const [Tag(id: 'tag-1', userId: 'u', name: 'garden')],
    subtasks: subtasks,
  );
}

/// Ids n1, n2, ... in order of request.
String Function() ids() {
  var n = 0;
  return () => 'n${++n}';
}

// 2026-01-05 is a Monday.
void main() {
  test('daily: the next task is due the next day at the same time', () {
    final next = nextRecurringTask(
      completed: done(dueAt: DateTime(2026, 1, 5, 9)),
      rule: rule('daily'),
      existingCount: 1,
      now: DateTime(2026, 1, 5, 10),
      newId: ids(),
    );
    expect(next!.dueAt, DateTime(2026, 1, 6, 9));
  });

  test('completed early: counts on from the due date, not from now', () {
    final next = nextRecurringTask(
      completed: done(dueAt: DateTime(2026, 1, 7, 9)),
      rule: rule('daily'),
      existingCount: 1,
      now: DateTime(2026, 1, 5, 10),
      newId: ids(),
    );
    expect(next!.dueAt, DateTime(2026, 1, 8, 9));
  });

  group('missed occurrences are skipped', () {
    test('three missed days, today still ahead', () {
      final next = nextRecurringTask(
        completed: done(dueAt: DateTime(2026, 1, 1, 9)),
        rule: rule('daily'),
        existingCount: 1,
        now: DateTime(2026, 1, 5, 8),
        newId: ids(),
      );
      expect(next!.dueAt, DateTime(2026, 1, 5, 9));
    });

    test("today's time already passed: tomorrow", () {
      final next = nextRecurringTask(
        completed: done(dueAt: DateTime(2026, 1, 1, 9)),
        rule: rule('daily'),
        existingCount: 1,
        now: DateTime(2026, 1, 5, 10),
        newId: ids(),
      );
      expect(next!.dueAt, DateTime(2026, 1, 6, 9));
    });
  });

  test('all-day stays all-day, on a day after today', () {
    final next = nextRecurringTask(
      completed: done(dueAt: DateTime(2026, 1, 1)),
      rule: rule('daily'),
      existingCount: 1,
      now: DateTime(2026, 1, 5, 15),
      newId: ids(),
    );
    expect(next!.dueAt, DateTime(2026, 1, 6));
  });

  test('weekly on two weekdays: Monday then Wednesday', () {
    final next = nextRecurringTask(
      completed: done(dueAt: DateTime(2026, 1, 5, 18)),
      rule: rule('weekly', days: ['mon', 'wed']),
      existingCount: 1,
      now: DateTime(2026, 1, 5, 19),
      newId: ids(),
    );
    expect(next!.dueAt, DateTime(2026, 1, 7, 18));
  });

  group('number of times', () {
    test('one left: created', () {
      expect(
        nextRecurringTask(
          completed: done(dueAt: DateTime(2026, 1, 5, 9)),
          rule: rule('daily', maxCount: 2),
          existingCount: 1,
          now: DateTime(2026, 1, 5, 10),
          newId: ids(),
        ),
        isNotNull,
      );
    });

    test('reached: nothing', () {
      expect(
        nextRecurringTask(
          completed: done(dueAt: DateTime(2026, 1, 6, 9)),
          rule: rule('daily', maxCount: 2),
          existingCount: 2,
          now: DateTime(2026, 1, 6, 10),
          newId: ids(),
        ),
        isNull,
      );
    });
  });

  test('end date passed: nothing', () {
    expect(
      nextRecurringTask(
        completed: done(dueAt: DateTime(2026, 1, 1, 9)),
        rule: rule('daily', endDate: DateTime(2026, 1, 3)),
        existingCount: 1,
        now: DateTime(2026, 1, 5, 10),
        newId: ids(),
      ),
      isNull,
    );
  });

  test('no due date: nothing', () {
    final completed = done(dueAt: DateTime(2026, 1, 5, 9));
    expect(
      nextRecurringTask(
        completed: Task(
          id: completed.id,
          userId: completed.userId,
          title: completed.title,
          status: 'done',
          priority: completed.priority,
          recurrenceId: 'rule-1',
          isRecurring: true,
          createdAt: completed.createdAt,
          updatedAt: completed.updatedAt,
        ),
        rule: rule('daily'),
        existingCount: 1,
        now: DateTime(2026, 1, 5, 10),
        newId: ids(),
      ),
      isNull,
    );
  });

  test('start_at moves by the same amount as due_at', () {
    final next = nextRecurringTask(
      completed: done(
        startAt: DateTime(2026, 1, 5, 8),
        dueAt: DateTime(2026, 1, 5, 9),
      ),
      rule: rule('daily', interval: 2),
      existingCount: 1,
      now: DateTime(2026, 1, 5, 10),
      newId: ids(),
    );
    expect(next!.dueAt, DateTime(2026, 1, 7, 9));
    expect(next.startAt, DateTime(2026, 1, 7, 8));
  });

  test('an event keeps its kind and location, and end_at its gap', () {
    final next = nextRecurringTask(
      completed: done(dueAt: DateTime(2026, 1, 5, 9)).copyWith(
        kind: 'event',
        endAt: DateTime(2026, 1, 5, 10, 30),
        eventAllDay: true,
        location: 'Library',
      ),
      rule: rule('daily', interval: 2),
      existingCount: 1,
      now: DateTime(2026, 1, 5, 11),
      newId: ids(),
    );
    expect(next!.kind, 'event');
    expect(next.location, 'Library');
    expect(next.eventAllDay, isTrue);
    expect(next.dueAt, DateTime(2026, 1, 7, 9));
    expect(next.endAt, DateTime(2026, 1, 7, 10, 30));
  });

  test('a new pending task with the same details, subtasks unchecked', () {
    final now = DateTime(2026, 1, 5, 10);
    final next = nextRecurringTask(
      completed: done(
        dueAt: DateTime(2026, 1, 5, 9),
        subtasks: [
          Subtask(
            id: 's1',
            taskId: 'task-1',
            title: 'Balcony',
            isDone: true,
            position: 0,
            createdAt: DateTime(2026, 1, 1),
            updatedAt: DateTime(2026, 1, 5),
          ),
          Subtask(
            id: 's2',
            taskId: 'task-1',
            title: 'Kitchen',
            isDone: false,
            position: 1,
            createdAt: DateTime(2026, 1, 1),
            updatedAt: DateTime(2026, 1, 1),
          ),
        ],
      ),
      rule: rule('daily'),
      existingCount: 1,
      now: now,
      newId: ids(),
    )!;

    expect(next.id, 'n1');
    expect(next.status, 'pending');
    expect(next.completedAt, isNull);
    expect(next.startAt, isNull);
    expect(next.endAt, isNull);
    expect(next.isRecurring, isTrue);
    expect(next.recurrenceId, 'rule-1');
    expect(
      [next.title, next.description, next.priority, next.categoryId,
          next.durationMins, next.reminderMins, next.userId],
      ['Water the plants', 'Balcony first', 'high', 'home', 15, 45, 'u'],
    );
    expect(next.tags.map((t) => t.id), ['tag-1']);
    expect([next.createdAt, next.updatedAt], [now, now]);

    expect(next.subtasks.map((s) => s.id), ['n2', 'n3']);
    expect(next.subtasks.map((s) => s.taskId), ['n1', 'n1']);
    expect(next.subtasks.map((s) => s.title), ['Balcony', 'Kitchen']);
    expect(next.subtasks.map((s) => s.isDone), [false, false]);
    expect(next.subtasks.map((s) => s.position), [0, 1]);
  });
}
