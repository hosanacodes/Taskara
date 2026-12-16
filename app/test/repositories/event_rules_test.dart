import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/repositories/task_repository.dart';

void main() {
  late AppDatabase db;
  late TaskRepository repo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = TaskRepository(db);
  });

  tearDown(() => db.close());

  final due = DateTime(2027, 3, 5, 9);

  /// A repeating row with a reminder, so that only its kind keeps it out.
  Future<void> insert(String id, String kind, {DateTime? dueAt, DateTime? endAt}) {
    return db.tasksDao.insertTask(TasksTableCompanion(
      id: Value(id),
      userId: const Value('u'),
      title: Value(id),
      kind: Value(kind),
      dueAt: Value((dueAt ?? due).millisecondsSinceEpoch),
      endAt: Value(endAt?.millisecondsSinceEpoch),
      reminderMins: const Value(15),
      isRecurring: const Value(true),
      recurrenceId: const Value('r'),
      createdAt: const Value(1000),
      updatedAt: const Value(1000),
    ));
  }

  List<String> ids(List<TaskRow> rows) => [for (final row in rows) row.id];

  test('updateStatus leaves an event alone and queues nothing', () async {
    await insert('event', 'event');
    final before = await db.tasksDao.getTaskById('event');

    await repo.updateStatus('event', 'done');
    await repo.updateStatus('event', 'ongoing');

    final after = (await db.tasksDao.getTaskById('event'))!;
    expect(after.status, 'pending');
    expect(after, before);
    expect(await db.select(db.syncQueueTable).get(), isEmpty);
  });

  test('the task-only queries return no events', () async {
    await insert('event', 'event');
    await insert('task', 'task');

    expect(
        ids(await db.tasksDao.watchDashboardTasks('u', 0).first), ['task']);
    expect(ids(await db.tasksDao.getOverdueAlertTasks('u')), ['task']);
    expect(
      ids(await db.tasksDao
          .watchRecurringTasksDueBetween(
            'u',
            DateTime(2027, 3, 1).millisecondsSinceEpoch,
            DateTime(2027, 3, 8).millisecondsSinceEpoch,
          )
          .first),
      ['task'],
    );
  });

  test('watchCalendarTasks returns the events that overlap the range', () async {
    final from = DateTime(2027, 3, 8);
    final to = DateTime(2027, 3, 15);
    await insert('reaches in', 'event', endAt: DateTime(2027, 3, 9, 10));
    await insert('last day is the first', 'event', endAt: from);
    await insert('inside', 'event', dueAt: DateTime(2027, 3, 10, 9));
    await insert('covers it', 'event', endAt: DateTime(2027, 3, 20));
    await insert('ended before', 'event', endAt: DateTime(2027, 3, 7, 10));
    await insert('before, no end', 'event');
    await insert('after', 'event', dueAt: to, endAt: DateTime(2027, 3, 16));
    // A task's end plays no part; this one is open and repeats.
    await insert('task', 'task');

    final rows = await db.tasksDao
        .watchCalendarTasks(
          'u',
          from.millisecondsSinceEpoch,
          to.millisecondsSinceEpoch,
        )
        .first;

    expect(
      ids([for (final row in rows) row.task]),
      unorderedEquals([
        'reaches in',
        'last day is the first',
        'inside',
        'covers it',
        'task',
      ]),
    );
  });

  test('getReminderTasks still returns an event with a reminder', () async {
    await insert('event', 'event');
    await insert('task', 'task');

    expect(ids(await db.tasksDao.getReminderTasks('u')),
        unorderedEquals(['event', 'task']));
  });
}
