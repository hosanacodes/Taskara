import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/repositories/recurrence_repository.dart';
import 'package:taskara/repositories/task_repository.dart';

const daily = RecurrenceSettings(frequency: 'daily');

void main() {
  late AppDatabase db;
  late TaskRepository repo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = TaskRepository(db);
  });

  tearDown(() => db.close());

  /// A daily repeating task, due tomorrow.
  Future<Task> repeating() {
    return repo.createTask(
      userId: 'u',
      title: 'Water the plants',
      dueAt: DateTime.now().add(const Duration(days: 1)),
      repeat: daily,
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

  /// Completes [task] and gives the task that this created.
  Future<TaskRow> completeAndGetNext(Task task) async {
    await repo.updateStatus(task.id, 'done');
    return (await open(task.recurrenceId!)).single;
  }

  /// So that a later write gets a later time than the one before it.
  Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 5));

  test('the next task is created with equal created and updated times',
      () async {
    final next = await completeAndGetNext(await repeating());
    expect(next.updatedAt, next.createdAt);
  });

  test('re-open removes the untouched next task', () async {
    final task = await repeating();
    final next = await completeAndGetNext(task);

    await repo.updateStatus(task.id, 'pending');

    final left = await open(task.recurrenceId!);
    expect(left.map((t) => t.id), [task.id]);
    expect(left.single.completedAt, isNull);
    final removed = await db.tasksDao.getTaskById(next.id);
    expect(removed?.deletedAt, isNotNull);
  });

  test('re-open to ongoing removes it too', () async {
    final task = await repeating();
    await completeAndGetNext(task);

    await repo.updateStatus(task.id, 'ongoing');

    final left = await open(task.recurrenceId!);
    expect(left.map((t) => t.id), [task.id]);
    expect(left.single.status, 'ongoing');
  });

  test('the removed task has a delete entry in the sync queue', () async {
    final task = await repeating();
    final next = await completeAndGetNext(task);

    await repo.updateStatus(task.id, 'pending');

    final entries = await (db.select(db.syncQueueTable)
          ..where((q) => q.entityId.equals(next.id)))
        .get();
    expect(entries.map((q) => q.operation), containsAll(['create', 'delete']));
    expect(entries.where((q) => q.operation == 'delete'), hasLength(1));
    expect(entries.every((q) => q.entityType == 'task'), isTrue);
  });

  test('re-open keeps a next task that was edited', () async {
    final task = await repeating();
    final next = await completeAndGetNext(task);
    await tick();
    final edited = (await repo.watchTaskById(next.id).first)!;
    await repo.updateTask(edited.copyWith(title: 'Water the garden'));

    await repo.updateStatus(task.id, 'pending');

    expect((await open(task.recurrenceId!)).map((t) => t.id).toSet(),
        {task.id, next.id});
  });

  test('re-open keeps a next task that was started', () async {
    final task = await repeating();
    final next = await completeAndGetNext(task);
    await repo.updateStatus(next.id, 'ongoing');

    await repo.updateStatus(task.id, 'pending');

    expect((await open(task.recurrenceId!)).map((t) => t.id).toSet(),
        {task.id, next.id});
  });

  test('re-open keeps a next task with a ticked sub-task', () async {
    final task = await repeating();
    await repo.addSubtask(task.id, 'Balcony');
    final next = await completeAndGetNext(task);
    final copied = await db.subtasksDao.getSubtasksForTask(next.id);
    await repo.setSubtaskDone(copied.single.id, true);

    await repo.updateStatus(task.id, 'pending');

    expect((await open(task.recurrenceId!)).map((t) => t.id).toSet(),
        {task.id, next.id});
  });

  test('re-open removes a next task whose sub-tasks are all unticked',
      () async {
    final task = await repeating();
    await repo.addSubtask(task.id, 'Balcony');
    await completeAndGetNext(task);

    await repo.updateStatus(task.id, 'pending');

    expect((await open(task.recurrenceId!)).map((t) => t.id), [task.id]);
  });

  test('does nothing when two other open tasks exist', () async {
    final task = await repeating();
    final next = await completeAndGetNext(task);
    final extra = await repo.createTask(
      userId: 'u',
      title: 'Water the plants',
      dueAt: DateTime.now().add(const Duration(days: 3)),
      isRecurring: true,
      recurrenceId: task.recurrenceId,
    );

    await repo.updateStatus(task.id, 'pending');

    expect((await open(task.recurrenceId!)).map((t) => t.id).toSet(),
        {task.id, next.id, extra.id});
  });

  test('keeps an open task that was created before the completion', () async {
    final task = await repeating();
    final older = await repo.createTask(
      userId: 'u',
      title: 'Water the plants',
      dueAt: DateTime.now().add(const Duration(days: 3)),
      isRecurring: true,
      recurrenceId: task.recurrenceId,
    );
    await tick();
    // An open task exists, so completing creates no next one.
    await repo.updateStatus(task.id, 'done');

    await repo.updateStatus(task.id, 'pending');

    expect((await open(task.recurrenceId!)).map((t) => t.id).toSet(),
        {task.id, older.id});
  });

  test('does nothing for a non-repeating task', () async {
    final task = await repo.createTask(userId: 'u', title: 'Call the bank');
    final other = await repo.createTask(userId: 'u', title: 'Pay rent');
    await repo.updateStatus(task.id, 'done');

    await repo.updateStatus(task.id, 'pending');

    final rows = await db.select(db.tasksTable).get();
    expect(rows.map((t) => t.id).toSet(), {task.id, other.id});
    expect(rows.every((t) => t.deletedAt == null), isTrue);
    expect(rows.every((t) => t.status == 'pending'), isTrue);
    final deletes = await (db.select(db.syncQueueTable)
          ..where((q) => q.operation.equals('delete')))
        .get();
    expect(deletes, isEmpty);
  });

  test('complete, re-open, complete again leaves one open task', () async {
    final task = await repeating();
    final first = await completeAndGetNext(task);
    await repo.updateStatus(task.id, 'pending');
    await repo.updateStatus(task.id, 'done');

    final left = await open(task.recurrenceId!);
    expect(left, hasLength(1));
    expect(left.single.id, isNot(first.id));
    expect(left.single.id, isNot(task.id));
    expect(left.single.status, 'pending');
    expect(await live(task.recurrenceId!), hasLength(2));
  });
}
