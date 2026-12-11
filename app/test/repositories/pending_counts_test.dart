import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/models/task_form_values.dart';
import 'package:taskara/repositories/category_repository.dart';
import 'package:taskara/repositories/recurrence_repository.dart';
import 'package:taskara/repositories/sync_repository.dart';
import 'package:taskara/repositories/task_repository.dart';

void main() {
  late AppDatabase db;
  late TaskRepository tasks;
  late CategoryRepository categories;
  late SyncRepository sync;

  /// Tag items queued by hand so far, to tell their ids apart.
  var tagItems = 0;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    tasks = TaskRepository(db);
    categories = CategoryRepository(db);
    sync = SyncRepository(db);
  });

  tearDown(() => db.close());

  Future<PendingCounts> counts(String userId) =>
      sync.watchPendingCountFor(userId).first;

  /// Marks every queued item of [entityType] as refused [times] times.
  Future<void> refuse(String entityType, {int times = 1}) =>
      (db.update(db.syncQueueTable)
            ..where((q) => q.entityType.equals(entityType)))
          .write(SyncQueueTableCompanion(attempts: Value(times)));

  /// Queues, for [userId], one change each to a repeating task, its rule, a
  /// category, a sub-task and a tag: five items.
  Future<void> queueFive(String userId) async {
    final task = await tasks.createTaskFromForm(
      userId: userId,
      values: TaskFormValues(
        title: 'Pack',
        date: DateTime.now().add(const Duration(days: 1)),
        repeat: const RecurrenceSettings(frequency: 'daily'),
      ),
    );
    await categories.createCategory(
        userId: userId, name: 'Home', colour: '#112233');
    await tasks.addSubtask(task.id, 'Passport');
    // The app queues no tag changes of its own; the count still reads them.
    final tag = await db.tagsDao.findOrCreateTag('trip', userId);
    await db.into(db.syncQueueTable).insert(SyncQueueTableCompanion(
          id: Value('tag-${++tagItems}'),
          entityType: const Value('tag'),
          entityId: Value(tag.id),
          operation: const Value('create'),
          payload: const Value('{}'),
          createdAt: const Value(1),
        ));
  }

  test('every kind of change is counted for its owner', () async {
    await queueFive('u');

    expect(await counts('u'), (waiting: 5, refused: 0));
  });

  test('another account\'s changes are not counted', () async {
    await queueFive('u');
    await queueFive('v');
    await queueFive('v');
    await categories.createCategory(
        userId: 'guest', name: 'Mine', colour: '#112233');

    expect((await sync.getPendingItems()), hasLength(16));
    expect(await counts('u'), (waiting: 5, refused: 0));
    expect((await counts('v')).waiting, 10);
    expect(await counts('nobody'), (waiting: 0, refused: 0));
  });

  test('refused changes are counted apart from waiting ones', () async {
    await queueFive('u');
    await queueFive('v');
    await refuse('task');
    await refuse('category', times: 5);

    expect(await counts('u'), (waiting: 3, refused: 2));
    expect(await counts('v'), (waiting: 3, refused: 2));
  });

  test('a delete of a deleted row still counts', () async {
    final task = await tasks.createTask(userId: 'u', title: 'Pack');
    await db.delete(db.syncQueueTable).go();

    await tasks.deleteTask(task.id);

    expect(await counts('u'), (waiting: 1, refused: 0));
  });

  test('an item whose row is gone is not counted, and is kept', () async {
    await db.into(db.syncQueueTable).insert(const SyncQueueTableCompanion(
          id: Value('orphan'),
          entityType: Value('task'),
          entityId: Value('no-such-task'),
          operation: Value('update'),
          payload: Value('{}'),
          createdAt: Value(1),
        ));

    expect(await counts('u'), (waiting: 0, refused: 0));
    expect(await sync.getPendingItems(), hasLength(1));
  });

  test('the counts follow the queue', () async {
    final seen = <PendingCounts>[];
    final watch = sync.watchPendingCountFor('u').listen(seen.add);
    addTearDown(watch.cancel);
    await pumpEventQueue();

    await tasks.createTask(userId: 'u', title: 'Pack');
    await pumpEventQueue();
    await refuse('task');
    await pumpEventQueue();

    expect(seen, [
      (waiting: 0, refused: 0),
      (waiting: 1, refused: 0),
      (waiting: 0, refused: 1),
    ]);
  });
}
