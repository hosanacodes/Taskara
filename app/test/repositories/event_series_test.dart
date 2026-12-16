import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/models/recurrence_rule.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/repositories/task_repository.dart';
import 'package:taskara/services/recurrence_instance.dart';

void main() {
  late AppDatabase db;
  late TaskRepository repo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = TaskRepository(db);
  });

  tearDown(() => db.close());

  /// Wednesday 3 March 2027; day 0 is 28 February.
  DateTime mar(int day, [int hour = 0, int minute = 0]) =>
      DateTime(2027, 3, day, hour, minute);

  RecurrenceRule rule({
    String frequency = 'daily',
    DateTime? endDate,
    int? maxCount,
  }) =>
      RecurrenceRule(
        id: 'rule',
        userId: 'u',
        frequency: frequency,
        interval: 1,
        endDate: endDate,
        maxCount: maxCount,
        createdAt: mar(1),
      );

  Task event(DateTime start, DateTime end, {bool allDay = false}) => Task(
        id: 'first',
        userId: 'u',
        title: 'Stand-up',
        status: 'pending',
        priority: 'medium',
        kind: 'event',
        dueAt: start,
        endAt: end,
        eventAllDay: allDay,
        location: 'Room 2',
        reminderMins: 10,
        recurrenceId: 'rule',
        isRecurring: true,
        createdAt: mar(1),
        updatedAt: mar(1),
      );

  Task? next(Task latest, DateTime now, {RecurrenceRule? by, int count = 1}) =>
      nextRecurringEvent(
        latest: latest,
        rule: by ?? rule(),
        existingCount: count,
        now: now,
      );

  Future<void> insertRule({DateTime? endDate, int? maxCount}) =>
      db.recurrenceRulesDao.insertRule(RecurrenceRulesTableCompanion(
        id: const Value('rule'),
        userId: const Value('u'),
        frequency: const Value('daily'),
        interval: const Value(1),
        endDate: Value(endDate?.millisecondsSinceEpoch),
        maxCount: Value(maxCount),
        createdAt: const Value(1000),
      ));

  Future<void> insert(
    String id,
    DateTime start,
    DateTime end, {
    bool repeats = true,
    String userId = 'u',
    String kind = 'event',
  }) =>
      db.tasksDao.insertTask(TasksTableCompanion(
        id: Value(id),
        userId: Value(userId),
        title: Value(id),
        kind: Value(kind),
        dueAt: Value(start.millisecondsSinceEpoch),
        endAt: Value(end.millisecondsSinceEpoch),
        isRecurring: Value(repeats),
        recurrenceId: const Value('rule'),
        createdAt: const Value(1000),
        updatedAt: const Value(1000),
      ));

  Future<List<TaskRow>> rows() => (db.select(db.tasksTable)
        ..orderBy([(t) => OrderingTerm.asc(t.dueAt)]))
      .get();

  Future<List<TaskRow>> live() async =>
      [for (final row in await rows()) if (row.deletedAt == null) row];

  DateTime at(int? ms) => DateTime.fromMillisecondsSinceEpoch(ms!);

  Future<List<SyncQueueRow>> queue() => db.select(db.syncQueueTable).get();

  group('the next event', () {
    test('of a daily one is today\'s while today\'s has not ended', () {
      final latest = event(mar(2, 9), mar(2, 9, 15));

      expect(next(latest, mar(3, 8))!.dueAt, mar(3, 9));
      expect(next(latest, mar(3, 9, 15))!.dueAt, mar(4, 9));
      expect(next(latest, mar(3, 20))!.dueAt, mar(4, 9));
    });

    test('is the one under way, not the one after it', () {
      final found = next(event(mar(2, 9), mar(2, 11)), mar(3, 10))!;

      expect(found.dueAt, mar(3, 9));
      expect(found.endAt, mar(3, 11));
    });

    test('skips the missed ones', () {
      final latest = event(mar(2, 9), mar(2, 10));

      expect(next(latest, mar(20, 12))!.dueAt, mar(21, 9));
    });

    test('of a daily all-day one loses no day', () {
      var latest = event(mar(2), mar(2), allDay: true);
      for (var day = 3; day <= 6; day++) {
        // The first minute of the day after it.
        latest = next(latest, mar(day))!;
        expect((latest.dueAt, latest.endAt), (mar(day), mar(day)));
        expect(latest.isAllDay, isTrue);
      }
      // Opened late in the day, it is still that day's.
      expect(next(latest, mar(9, 22))!.dueAt, mar(9));
    });

    test('of an all-day one over days keeps its days', () {
      final found = next(
        event(mar(1), mar(3), allDay: true),
        mar(4),
        by: rule(frequency: 'weekly'),
      )!;

      expect((found.dueAt, found.endAt), (mar(8), mar(10)));
    });

    test('copies the fields and starts as new', () {
      final found = next(event(mar(2, 9), mar(2, 9, 15)), mar(2, 12))!;

      expect(found.title, 'Stand-up');
      expect(found.kind, 'event');
      expect(found.location, 'Room 2');
      expect(found.reminderMins, 10);
      expect((found.status, found.isRecurring), ('pending', true));
      expect(found.recurrenceId, 'rule');
      expect(found.updatedAt, mar(2, 9, 15));
    });

    test('has the same id for the same rule and start', () {
      final early = next(event(mar(2, 9), mar(2, 9, 15)), mar(2, 12))!;
      final late = next(event(mar(1, 9), mar(1, 9, 15)), mar(2, 18))!;

      expect(early.dueAt, late.dueAt);
      expect(early.id, late.id);
      expect(early.id, eventOccurrenceId('rule', mar(3, 9).toUtc()));
      expect(early.id[14], '5');
      expect(eventOccurrenceId('rule', mar(4, 9)), isNot(early.id));
      expect(eventOccurrenceId('other', mar(3, 9)), isNot(early.id));
    });

    test('is none past the end date or the number of times', () {
      final latest = event(mar(2, 9), mar(2, 10));

      expect(next(latest, mar(2, 12), by: rule(endDate: mar(3))), isNotNull);
      expect(next(latest, mar(3, 12), by: rule(endDate: mar(3))), isNull);
      expect(next(latest, mar(2, 12), by: rule(maxCount: 2)), isNotNull);
      expect(
        next(latest, mar(2, 12), by: rule(maxCount: 2), count: 2),
        isNull,
      );
    });
  });

  group('createNextEvents', () {
    test('keeps the event that is over and adds the next, once', () async {
      await insertRule();
      await insert('first', mar(2, 9), mar(2, 9, 15));

      expect(await repo.createNextEvents('u', now: mar(2, 10)), isTrue);
      expect(await repo.createNextEvents('u', now: mar(2, 10)), isFalse);

      final all = await rows();
      expect(all.map((r) => at(r.dueAt)), [mar(2, 9), mar(3, 9)]);
      expect(all.first.id, 'first');
      expect(all.first.deletedAt, isNull);
      final queued = (await queue()).single;
      expect(
        (queued.entityType, queued.operation, queued.entityId),
        ('task', 'create', all.last.id),
      );
      expect((jsonDecode(queued.payload) as Map)['kind'], 'event');
    });

    test('goes on from the one it made, one at a time', () async {
      await insertRule();
      await insert('first', mar(2, 9), mar(2, 9, 15));

      await repo.createNextEvents('u', now: mar(2, 10));
      await repo.createNextEvents('u', now: mar(3, 10));
      await repo.createNextEvents('u', now: mar(9, 10));

      expect(
        (await rows()).map((r) => at(r.dueAt)),
        [mar(2, 9), mar(3, 9), mar(4, 9), mar(10, 9)],
      );
    });

    test('creates nothing while the latest is not over', () async {
      await insertRule();
      await insert('old', mar(1, 9), mar(1, 10));
      await insert('latest', mar(2, 9), mar(2, 10));

      expect(await repo.createNextEvents('u', now: mar(2, 9, 30)), isFalse);
      expect(await rows(), hasLength(2));
    });

    test('creates nothing when the latest no longer repeats', () async {
      await insertRule();
      await insert('old', mar(1, 9), mar(1, 10));
      await insert('latest', mar(2, 9), mar(2, 10), repeats: false);

      expect(await repo.createNextEvents('u', now: mar(2, 12)), isFalse);
      expect(await rows(), hasLength(2));
    });

    test('creates nothing over a deleted one with that id', () async {
      await insertRule();
      await insert('first', mar(2, 9), mar(2, 10));
      final id = eventOccurrenceId('rule', mar(3, 9));
      await insert(id, mar(3, 9), mar(3, 10));
      await db.tasksDao.softDeleteTask(id, 2000);

      expect(await repo.createNextEvents('u', now: mar(2, 12)), isFalse);
      expect(await rows(), hasLength(2));
    });

    test('leaves tasks and other users\' events alone', () async {
      await insertRule();
      await insert('task', mar(2, 9), mar(2, 10), kind: 'task');
      await insert('theirs', mar(2, 9), mar(2, 10), userId: 'v');

      expect(await repo.createNextEvents('u', now: mar(2, 12)), isFalse);
      expect(await rows(), hasLength(2));
    });

    test('stops at the end date', () async {
      await insertRule(endDate: mar(3));
      await insert('first', mar(2, 9), mar(2, 10));

      expect(await repo.createNextEvents('u', now: mar(2, 12)), isTrue);
      expect(await repo.createNextEvents('u', now: mar(3, 12)), isFalse);
      expect(await repo.createNextEvents('u', now: mar(9, 12)), isFalse);
      expect(await rows(), hasLength(2));
    });

    test('stops after the number of times', () async {
      await insertRule(maxCount: 3);
      await insert('first', mar(2, 9), mar(2, 10));

      for (var day = 2; day < 9; day++) {
        await repo.createNextEvents('u', now: mar(day, 12));
      }
      expect(await rows(), hasLength(3));
    });
  });

  // These deletes read the device's clock, so the events are placed by it.
  group('deleting', () {
    final today = DateTime.now();
    DateTime day(int offset, [int hour = 9, int minute = 0]) => DateTime(
        today.year, today.month, today.day + offset, hour, minute);

    /// Two events that are over and the coming one.
    Future<void> series({bool repeats = true}) async {
      await insertRule();
      await insert('a', day(-3), day(-3, 10));
      await insert('b', day(-2), day(-2, 10));
      await insert('coming', day(2), day(2, 10), repeats: repeats);
    }

    test('this and all future ends the series and keeps the past', () async {
      await series();

      await repo.deleteEventAndFuture('coming');

      final left = await live();
      expect(left.map((r) => r.id), ['a', 'b']);
      expect(left.every((r) => !r.isRecurring), isTrue);
      final updates = [
        for (final item in await queue())
          if (item.operation == 'update')
            (item.entityId, (jsonDecode(item.payload) as Map)['is_recurring']),
      ];
      expect(updates, unorderedEquals([('a', false), ('b', false)]));

      for (final when in [day(0), day(2, 12), day(30)]) {
        expect(await repo.createNextEvents('u', now: when), isFalse);
      }
      expect(await live(), hasLength(2));
    });

    test('a coming one whose repeat was turned off ends it too', () async {
      await series(repeats: false);

      await repo.deleteTask('coming');

      expect((await live()).every((r) => !r.isRecurring), isTrue);
      expect(await repo.createNextEvents('u', now: day(30)), isFalse);
    });

    test('one that is over changes nothing else', () async {
      await series();
      final before = {for (final r in await rows()) r.id: r};

      await repo.deleteTask('b');

      for (final row in await rows()) {
        if (row.id != 'b') expect(row, before[row.id]);
      }
      expect((await live()).map((r) => r.id), ['a', 'coming']);
      expect((await queue()).map((q) => (q.entityId, q.operation)),
          [('b', 'delete')]);

      await repo.deleteTaskOnly('a');
      expect((await live()).map((r) => r.id), ['coming']);
    });

    test('this event only goes on with the one after it', () async {
      await series();

      await repo.deleteTaskOnly('coming');

      final made = (await live()).last;
      expect(at(made.dueAt), day(3));
      expect(made.id, eventOccurrenceId('rule', day(3)));
      expect(made.isRecurring, isTrue);
      expect(await live(), hasLength(3));
      expect(await repo.createNextEvents('u', now: day(0)), isFalse);
    });

    test('this event only makes none while another is open', () async {
      await series();
      await insert('other', day(5), day(5, 10));

      await repo.deleteTaskOnly('coming');

      expect((await live()).map((r) => r.id), ['a', 'b', 'other']);
    });
  });

  group('watchCalendarTasks', () {
    Future<CalendarTasks> read(int first, int last) =>
        repo.watchCalendarTasks('u', mar(first), mar(last)).first;

    test('brings the latest of a series from before the days', () async {
      await insertRule();
      await insert('a', mar(1, 9), mar(1, 10));
      await insert('b', mar(2, 9), mar(2, 10));

      final data = await read(8, 14);
      expect(data.tasks.map((t) => t.id), ['b']);
      expect(data.rules.keys, ['rule']);
    });

    test('gives no rule when the latest is after the days', () async {
      await insertRule();
      await insert('a', mar(9, 9), mar(9, 10));
      await insert('b', mar(20, 9), mar(20, 10));

      final data = await read(8, 14);
      expect(data.tasks.map((t) => t.id), ['a']);
      expect(data.rules, isEmpty);
    });

    test('goes by the latest that is not deleted', () async {
      await insertRule();
      await insert('a', mar(1, 9), mar(1, 10));
      await insert('b', mar(2, 9), mar(2, 10));
      await db.tasksDao.softDeleteTask('b', 2000);

      expect((await read(8, 14)).tasks.map((t) => t.id), ['a']);
    });
  });
}
