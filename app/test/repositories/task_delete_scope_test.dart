import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/repositories/recurrence_repository.dart';
import 'package:taskara/repositories/task_repository.dart';

const weekly = RecurrenceSettings(frequency: 'weekly');

void main() {
  late AppDatabase db;
  late TaskRepository repo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = TaskRepository(db);
  });

  tearDown(() => db.close());

  /// Ten days from today at 10:30, so no occurrence has been missed.
  DateTime ahead() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day + 10, 10, 30);
  }

  DateTime daysAfter(DateTime date, int days) => DateTime(
      date.year, date.month, date.day + days, date.hour, date.minute);

  Future<Task> repeating({
    DateTime? dueAt,
    RecurrenceSettings repeat = weekly,
  }) {
    return repo.createTask(
      userId: 'u',
      title: 'Prepare client proposal',
      dueAt: dueAt ?? ahead(),
      repeat: repeat,
    );
  }

  /// The tasks of the series of [ruleId] that are not deleted.
  Future<List<TaskRow>> live(String ruleId) {
    return (db.select(db.tasksTable)
          ..where((t) => t.recurrenceId.equals(ruleId) & t.deletedAt.isNull()))
        .get();
  }

  Future<List<TaskRow>> open(String ruleId) async =>
      (await live(ruleId)).where((t) => t.status != 'done').toList();

  Future<List<TaskRow>> allTasks() => db.select(db.tasksTable).get();

  Future<bool> isDeleted(String id) async =>
      (await db.tasksDao.getTaskById(id))!.deletedAt != null;

  Future<List<SyncQueueRow>> queued(String entityId) {
    return (db.select(db.syncQueueTable)
          ..where((q) => q.entityId.equals(entityId)))
        .get();
  }

  test('a weekly task gives one new open task on the next date', () async {
    final due = ahead();
    final task = await repeating(dueAt: due);

    await repo.deleteTaskOnly(task.id);

    expect(await isDeleted(task.id), isTrue);
    final next = (await open(task.recurrenceId!)).single;
    expect(next.id, isNot(task.id));
    expect(next.status, 'pending');
    expect(next.title, task.title);
    expect(DateTime.fromMillisecondsSinceEpoch(next.dueAt!), daysAfter(due, 7));
    expect(next.isRecurring, isTrue);
    expect(next.recurrenceId, task.recurrenceId);
    expect(await allTasks(), hasLength(2));
  });

  test('missed occurrences are skipped', () async {
    final due = daysAfter(ahead(), -31); // three weeks ago, at 10:30
    final task = await repeating(dueAt: due);

    await repo.deleteTaskOnly(task.id);

    final next = (await open(task.recurrenceId!)).single;
    final nextDue = DateTime.fromMillisecondsSinceEpoch(next.dueAt!);
    expect(nextDue.isAfter(DateTime.now()), isTrue);
    expect(daysAfter(nextDue, -7).isAfter(DateTime.now()), isFalse);
    expect(nextDue.weekday, due.weekday);
  });

  test('sub-tasks are copied unticked, with tags and queue items', () async {
    final tag = await db.tagsDao.findOrCreateTag('client', 'u');
    final task = await repo.createTask(
      userId: 'u',
      title: 'Prepare client proposal',
      dueAt: ahead(),
      repeat: weekly,
      tagIds: [tag.id],
    );
    final step = (await repo.addSubtask(task.id, 'Draft the outline'))!;
    await repo.setSubtaskDone(step.id, true);

    await repo.deleteTaskOnly(task.id);

    final next = (await open(task.recurrenceId!)).single;
    final copied = (await db.subtasksDao.getSubtasksForTask(next.id)).single;
    expect(copied.title, 'Draft the outline');
    expect(copied.isDone, isFalse);
    final tags = await db.tasksDao.getTagsForTask(next.id);
    expect(tags.map((t) => t.tagId), [tag.id]);

    final deleted = (await queued(task.id))
        .where((q) => q.operation == 'delete')
        .single;
    expect(deleted.entityType, 'task');
    expect(jsonDecode(deleted.payload), {'id': task.id});
    final created = (await queued(next.id)).single;
    expect((created.entityType, created.operation), ('task', 'create'));
    final createdStep = (await queued(copied.id)).single;
    expect((createdStep.entityType, createdStep.operation),
        (subtaskEntity, 'create'));
  });

  test('a series at its end date creates nothing', () async {
    final due = ahead();
    final task = await repeating(
      dueAt: due,
      repeat: RecurrenceSettings(frequency: 'weekly', endDate: due),
    );

    await repo.deleteTaskOnly(task.id);

    expect(await isDeleted(task.id), isTrue);
    expect(await live(task.recurrenceId!), isEmpty);
    expect(await allTasks(), hasLength(1));
  });

  test('an end date that has passed creates nothing', () async {
    final task = await repeating(
      dueAt: daysAfter(ahead(), -31), // three weeks ago
      repeat: RecurrenceSettings(
        frequency: 'weekly',
        endDate: daysAfter(ahead(), -17), // one week ago
      ),
    );

    await repo.deleteTaskOnly(task.id);

    expect(await isDeleted(task.id), isTrue);
    expect(await live(task.recurrenceId!), isEmpty);
    expect(await allTasks(), hasLength(1));
  });

  test('a "1 time" series gets one replacement', () async {
    final due = ahead();
    final task = await repeating(
      dueAt: due,
      repeat: const RecurrenceSettings(frequency: 'weekly', maxCount: 1),
    );

    await repo.deleteTaskOnly(task.id);

    expect(await isDeleted(task.id), isTrue);
    final next = (await open(task.recurrenceId!)).single;
    expect(DateTime.fromMillisecondsSinceEpoch(next.dueAt!), daysAfter(due, 7));
    expect(await live(task.recurrenceId!), hasLength(1));
    expect(await allTasks(), hasLength(2));
  });

  test('a "3 times" series still ends with three tasks', () async {
    final task = await repeating(
      repeat: const RecurrenceSettings(frequency: 'weekly', maxCount: 3),
    );
    final ruleId = task.recurrenceId!;

    await repo.deleteTaskOnly(task.id);
    for (var i = 0; i < 3; i++) {
      await repo.updateStatus((await open(ruleId)).single.id, 'done');
    }

    expect(await open(ruleId), isEmpty);
    expect(await live(ruleId), hasLength(3));
    expect(await allTasks(), hasLength(4));
  });

  test('nothing is created when other tasks make up the number of times',
      () async {
    final task = await repeating(
      repeat: const RecurrenceSettings(frequency: 'weekly', maxCount: 1),
    );
    final done = await repo.createTask(
      userId: 'u',
      title: 'Prepare client proposal',
      dueAt: daysAfter(ahead(), -7),
      isRecurring: true,
      recurrenceId: task.recurrenceId,
    );
    await repo.updateStatus(done.id, 'done');

    await repo.deleteTaskOnly(task.id);

    expect((await live(task.recurrenceId!)).map((t) => t.id), [done.id]);
    expect(await allTasks(), hasLength(2));
  });

  test('a non-repeating task is simply deleted', () async {
    final task = await repo.createTask(
      userId: 'u',
      title: 'Call the bank',
      dueAt: ahead(),
    );

    await repo.deleteTaskOnly(task.id);

    expect(await isDeleted(task.id), isTrue);
    expect(await allTasks(), hasLength(1));
    expect((await queued(task.id)).map((q) => q.operation),
        containsAll(['create', 'delete']));
    expect(await db.select(db.syncQueueTable).get(), hasLength(2));
  });

  test('a stopped series is simply deleted', () async {
    final task = await repeating();
    await repo.updateTask(task, repeatOn: false);

    await repo.deleteTaskOnly(task.id);

    expect(await isDeleted(task.id), isTrue);
    expect(await allTasks(), hasLength(1));
  });

  test('a done task creates nothing', () async {
    final task = await repeating();
    await repo.updateStatus(task.id, 'done');
    final next = (await open(task.recurrenceId!)).single;
    await repo.deleteTask(next.id);

    await repo.deleteTaskOnly(task.id);

    expect(await live(task.recurrenceId!), isEmpty);
    expect(await allTasks(), hasLength(2));
  });

  test('none is created when another open task of the series exists',
      () async {
    final task = await repeating();
    final other = await repo.createTask(
      userId: 'u',
      title: 'Prepare client proposal',
      dueAt: daysAfter(ahead(), 7),
      isRecurring: true,
      recurrenceId: task.recurrenceId,
    );

    await repo.deleteTaskOnly(task.id);

    expect((await open(task.recurrenceId!)).map((t) => t.id), [other.id]);
    expect(await allTasks(), hasLength(2));
  });

  test('the existing delete still creates nothing', () async {
    final task = await repeating();

    await repo.deleteTask(task.id);

    expect(await isDeleted(task.id), isTrue);
    expect(await live(task.recurrenceId!), isEmpty);
    expect(await allTasks(), hasLength(1));
  });
}
