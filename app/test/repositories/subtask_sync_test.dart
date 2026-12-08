import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/repositories/recurrence_repository.dart';
import 'package:taskara/repositories/sync_repository.dart';
import 'package:taskara/repositories/task_repository.dart';

const daily = RecurrenceSettings(frequency: 'daily');

void main() {
  late AppDatabase db;
  late TaskRepository repo;
  late SyncRepository sync;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = TaskRepository(db);
    sync = SyncRepository(db);
  });

  tearDown(() => db.close());

  Future<Task> task({String userId = 'u', String title = 'Pack'}) =>
      repo.createTask(userId: userId, title: title);

  /// The queue items for one row, oldest first.
  Future<List<SyncQueueRow>> queued(String entityId) {
    return (db.select(db.syncQueueTable)
          ..where((q) => q.entityId.equals(entityId))
          ..orderBy([(q) => OrderingTerm.asc(q.createdAt)]))
        .get();
  }

  Future<void> clearQueue() => db.delete(db.syncQueueTable).go();

  /// So that a later write gets a later time than the one before it.
  Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 5));

  /// A sub-task row written without the repository, so nothing is queued.
  Future<void> insertRow(
    String id,
    String taskId, {
    String title = 'Row',
    int updatedAt = 1000,
    int? deletedAt,
  }) {
    return db.subtasksDao.insertSubtask(SubtasksTableCompanion(
      id: Value(id),
      taskId: Value(taskId),
      title: Value(title),
      isDone: const Value(false),
      position: const Value(0),
      createdAt: const Value(1000),
      updatedAt: Value(updatedAt),
      deletedAt: Value(deletedAt),
    ));
  }

  /// A sub-task as the server sends it.
  Map<String, dynamic> remote(
    String id,
    String taskId, {
    String title = 'Remote',
    bool isDone = false,
    int position = 0,
    int updatedAt = 2000,
    int? deletedAt,
  }) {
    String iso(int ms) =>
        DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toIso8601String();
    return {
      'id': id,
      'task_id': taskId,
      'title': title,
      'is_done': isDone,
      'position': position,
      'created_at': iso(1000),
      'updated_at': iso(updatedAt),
      'deleted_at': deletedAt == null ? null : iso(deletedAt),
    };
  }

  group('queue rows', () {
    test('add queues a create with the row as the contract has it', () async {
      final parent = await task();
      final added = (await repo.addSubtask(parent.id, '  Passport '))!;

      final items = await queued(added.id);
      expect(items, hasLength(1));
      expect(items.single.entityType, 'subtask');
      expect(items.single.operation, 'create');

      final payload = jsonDecode(items.single.payload) as Map<String, dynamic>;
      expect(payload.keys.toSet(), {
        'id',
        'task_id',
        'title',
        'is_done',
        'position',
        'created_at',
        'updated_at',
      });
      expect(payload['id'], added.id);
      expect(payload['task_id'], parent.id);
      expect(payload['title'], 'Passport');
      expect(payload['is_done'], false);
      expect(payload['position'], 0);
      expect(payload['created_at'], endsWith('Z'));
      expect(payload['updated_at'], endsWith('Z'));
      expect(
        DateTime.parse(payload['updated_at'] as String).millisecondsSinceEpoch,
        added.updatedAt.millisecondsSinceEpoch,
      );
    });

    test('set queues an update, moves the sub-task time, not the task time',
        () async {
      final parent = await task();
      final added = (await repo.addSubtask(parent.id, 'Passport'))!;
      await tick();

      await repo.setSubtaskDone(added.id, true);

      final row = (await db.subtasksDao.getSubtaskById(added.id))!;
      expect(row.isDone, isTrue);
      expect(row.updatedAt, greaterThan(added.updatedAt.millisecondsSinceEpoch));

      final items = await queued(added.id);
      expect(items.map((q) => q.operation), ['create', 'update']);
      final payload = jsonDecode(items.last.payload) as Map<String, dynamic>;
      expect(payload['is_done'], true);
      expect(
        DateTime.parse(payload['updated_at'] as String).millisecondsSinceEpoch,
        row.updatedAt,
      );

      final parentRow = (await db.tasksDao.getTaskById(parent.id))!;
      expect(parentRow.updatedAt, parent.updatedAt.millisecondsSinceEpoch);
      expect(await queued(parent.id), hasLength(1));
    });

    test('delete keeps the row, marks it and queues a delete', () async {
      final parent = await task();
      final added = (await repo.addSubtask(parent.id, 'Passport'))!;
      await tick();

      await repo.deleteSubtask(added.id);

      final row = (await db.subtasksDao.getSubtaskById(added.id))!;
      expect(row.deletedAt, isNotNull);
      expect(row.updatedAt, row.deletedAt);

      final items = await queued(added.id);
      expect(items.map((q) => q.operation), ['create', 'delete']);
      expect(items.every((q) => q.entityType == 'subtask'), isTrue);
      expect((jsonDecode(items.last.payload) as Map)['id'], added.id);

      final parentRow = (await db.tasksDao.getTaskById(parent.id))!;
      expect(parentRow.updatedAt, parent.updatedAt.millisecondsSinceEpoch);
    });

    test('rename trims the title, moves its time and queues an update',
        () async {
      final parent = await task();
      final added = (await repo.addSubtask(parent.id, 'Passport'))!;
      await tick();

      await repo.renameSubtask(added.id, '  Visa  ');

      final row = (await db.subtasksDao.getSubtaskById(added.id))!;
      expect(row.title, 'Visa');
      expect(row.updatedAt, greaterThan(added.updatedAt.millisecondsSinceEpoch));

      final items = await queued(added.id);
      expect(items.map((q) => q.operation), ['create', 'update']);
      expect(items.last.entityType, 'subtask');
      final payload = jsonDecode(items.last.payload) as Map<String, dynamic>;
      expect(payload['title'], 'Visa');
      expect(
        DateTime.parse(payload['updated_at'] as String).millisecondsSinceEpoch,
        row.updatedAt,
      );

      final parentRow = (await db.tasksDao.getTaskById(parent.id))!;
      expect(parentRow.updatedAt, parent.updatedAt.millisecondsSinceEpoch);
      expect(await queued(parent.id), hasLength(1));
    });

    test('rename ignores an empty title and a sub-task that is gone',
        () async {
      final parent = await task();
      final added = (await repo.addSubtask(parent.id, 'Passport'))!;
      final gone = (await repo.addSubtask(parent.id, 'Charger'))!;
      await repo.deleteSubtask(gone.id);
      await clearQueue();
      await tick();

      await repo.renameSubtask(added.id, '   ');
      await repo.renameSubtask(gone.id, 'Visa');
      await repo.renameSubtask('no-such-id', 'Visa');

      final row = (await db.subtasksDao.getSubtaskById(added.id))!;
      expect(row.title, 'Passport');
      expect(row.updatedAt, added.updatedAt.millisecondsSinceEpoch);
      expect((await db.subtasksDao.getSubtaskById(gone.id))!.title, 'Charger');
      expect(await db.select(db.syncQueueTable).get(), isEmpty);
    });

    test('set and delete do nothing for a sub-task that is gone', () async {
      final parent = await task();
      final added = (await repo.addSubtask(parent.id, 'Passport'))!;
      await repo.deleteSubtask(added.id);
      await clearQueue();

      await repo.setSubtaskDone(added.id, true);
      await repo.deleteSubtask(added.id);
      await repo.setSubtaskDone('no-such-id', true);

      expect(await db.select(db.syncQueueTable).get(), isEmpty);
      expect((await db.subtasksDao.getSubtaskById(added.id))!.isDone, isFalse);
    });
  });

  test('a deleted sub-task leaves the hydrated task', () async {
    final parent = await task();
    final keep = (await repo.addSubtask(parent.id, 'Passport'))!;
    final drop = (await repo.addSubtask(parent.id, 'Charger'))!;

    await repo.deleteSubtask(drop.id);

    final hydrated = (await repo.watchTaskById(parent.id).first)!;
    expect(hydrated.subtasks.map((s) => s.id), [keep.id]);
    expect(await db.subtasksDao.getSubtasksForTask(parent.id), hasLength(1));
    // A new one goes after the live ones.
    final next = (await repo.addSubtask(parent.id, 'Tickets'))!;
    expect(next.position, keep.position + 1);
  });

  group('completion copy', () {
    Future<Task> repeating() {
      return repo.createTask(
        userId: 'u',
        title: 'Water the plants',
        dueAt: DateTime.now().add(const Duration(days: 1)),
        repeat: daily,
      );
    }

    test('queues the task before its sub-tasks, deleted ones left out',
        () async {
      final first = await repeating();
      await repo.addSubtask(first.id, 'Balcony');
      await repo.addSubtask(first.id, 'Kitchen');
      final gone = (await repo.addSubtask(first.id, 'Garden'))!;
      await repo.deleteSubtask(gone.id);
      await clearQueue();

      await repo.updateStatus(first.id, 'done');

      final next = (await (db.select(db.tasksTable)
                ..where((t) =>
                    t.recurrenceId.equals(first.recurrenceId!) &
                    t.id.isNotValue(first.id)))
              .get())
          .single;
      final copies = await db.subtasksDao.getSubtasksForTask(next.id);
      expect(copies.map((s) => s.title), ['Balcony', 'Kitchen']);
      expect(copies.every((s) => !s.isDone), isTrue);

      final taskItem = (await queued(next.id)).single;
      expect(taskItem.operation, 'create');
      for (final copy in copies) {
        final item = (await queued(copy.id)).single;
        expect(item.entityType, 'subtask');
        expect(item.operation, 'create');
        expect(item.createdAt, greaterThan(taskItem.createdAt));
        expect((jsonDecode(item.payload) as Map)['task_id'], next.id);
      }

      final order = (await sync.getPendingItemsFor('u'))
          .map((i) => i.entityId)
          .toList();
      for (final copy in copies) {
        expect(order.indexOf(next.id), lessThan(order.indexOf(copy.id)));
      }
    });
  });

  test('push order: rules, then the rest by queue time, then sub-tasks',
      () async {
    final first = await task(title: 'First');
    final sub = (await repo.addSubtask(first.id, 'Passport'))!;
    await tick();
    final second = await repo.createTask(
      userId: 'u',
      title: 'Second',
      dueAt: DateTime.now().add(const Duration(days: 1)),
      repeat: daily,
    );
    await tick();
    final later = (await repo.addSubtask(second.id, 'Later'))!;

    final items = await sync.getPendingItemsFor('u');

    expect(items.map((i) => i.entityType),
        ['recurrence_rule', 'task', 'task', 'subtask', 'subtask']);
    expect(items.map((i) => i.entityId),
        [second.recurrenceId, first.id, second.id, sub.id, later.id]);
  });

  test('a sub-task item belongs to the owner of its task', () async {
    final mine = await task(userId: 'u');
    final theirs = await task(userId: 'guest');
    final a = (await repo.addSubtask(mine.id, 'Mine'))!;
    final b = (await repo.addSubtask(theirs.id, 'Theirs'))!;

    final forU = await sync.getPendingItemsFor('u');
    final forGuest = await sync.getPendingItemsFor('guest');

    expect(forU.map((i) => i.entityId), containsAll([mine.id, a.id]));
    expect(forU.map((i) => i.entityId), isNot(contains(b.id)));
    expect(forGuest.map((i) => i.entityId), containsAll([theirs.id, b.id]));
    // Nothing was dropped: the other user's items wait for them.
    expect(await queued(b.id), hasLength(1));
  });

  group('mergeRemoteSubtasks', () {
    test('skips a row whose task is not on the device', () async {
      await sync.mergeRemoteSubtasks([remote('s1', 'no-such-task')]);

      expect(await db.subtasksDao.getSubtaskById('s1'), isNull);
    });

    test('skips a row with a queued local change', () async {
      final parent = await task();
      final local = (await repo.addSubtask(parent.id, 'Local'))!;

      await sync.mergeRemoteSubtasks([
        remote(local.id, parent.id,
            title: 'Remote',
            updatedAt: DateTime.now().millisecondsSinceEpoch + 60000),
      ]);

      expect((await db.subtasksDao.getSubtaskById(local.id))!.title, 'Local');
    });

    test('skips an unknown row that arrives deleted', () async {
      final parent = await task();

      await sync.mergeRemoteSubtasks(
          [remote('s1', parent.id, deletedAt: 2000)]);

      expect(await db.subtasksDao.getSubtaskById('s1'), isNull);
    });

    test('inserts an unknown row', () async {
      final parent = await task();

      await sync.mergeRemoteSubtasks([
        remote('s1', parent.id,
            title: 'Tickets', isDone: true, position: 3, updatedAt: 2500),
      ]);

      final row = (await db.subtasksDao.getSubtaskById('s1'))!;
      expect(row.taskId, parent.id);
      expect(row.title, 'Tickets');
      expect(row.isDone, isTrue);
      expect(row.position, 3);
      expect(row.createdAt, 1000);
      expect(row.updatedAt, 2500);
      expect(row.deletedAt, isNull);
      // Nothing is queued by a merge.
      expect(await queued('s1'), isEmpty);
    });

    test('overwrites a known row when the remote is later', () async {
      final parent = await task();
      await insertRow('s1', parent.id, title: 'Old', updatedAt: 1000);

      await sync.mergeRemoteSubtasks([
        remote('s1', parent.id, title: 'New', isDone: true, updatedAt: 2000),
      ]);

      final row = (await db.subtasksDao.getSubtaskById('s1'))!;
      expect(row.title, 'New');
      expect(row.isDone, isTrue);
      expect(row.updatedAt, 2000);
    });

    test('a later remote delete marks the row and hides it', () async {
      final parent = await task();
      await insertRow('s1', parent.id, updatedAt: 1000);

      await sync.mergeRemoteSubtasks(
          [remote('s1', parent.id, updatedAt: 2000, deletedAt: 2000)]);

      expect((await db.subtasksDao.getSubtaskById('s1'))!.deletedAt, 2000);
      final hydrated = (await repo.watchTaskById(parent.id).first)!;
      expect(hydrated.subtasks, isEmpty);
    });

    test('keeps a known row when the remote is not later', () async {
      final parent = await task();
      await insertRow('s1', parent.id, title: 'Mine', updatedAt: 2000);

      await sync.mergeRemoteSubtasks([
        remote('s1', parent.id, title: 'Same time', updatedAt: 2000),
        remote('s1', parent.id,
            title: 'Older', updatedAt: 1500, deletedAt: 1500),
      ]);

      final row = (await db.subtasksDao.getSubtaskById('s1'))!;
      expect(row.title, 'Mine');
      expect(row.deletedAt, isNull);
    });

    test('never moves a known row to another task', () async {
      final parent = await task();
      final other = await task(title: 'Other');
      await insertRow('s1', parent.id, title: 'Mine', updatedAt: 1000);

      await sync.mergeRemoteSubtasks(
          [remote('s1', other.id, title: 'Moved', updatedAt: 2000)]);

      final row = (await db.subtasksDao.getSubtaskById('s1'))!;
      expect(row.taskId, parent.id);
      expect(row.title, 'Mine');
    });

    test('skips a malformed row and goes on', () async {
      final parent = await task();

      await sync.mergeRemoteSubtasks([
        {'id': 's0', 'task_id': parent.id},
        remote('s1', parent.id),
      ]);

      expect(await db.subtasksDao.getSubtaskById('s0'), isNull);
      expect(await db.subtasksDao.getSubtaskById('s1'), isNotNull);
    });
  });

  test('the server copy is written over a row with a queued change', () async {
    final parent = await task();
    final local = (await repo.addSubtask(parent.id, 'Local'))!;

    await sync.writeRemoteSubtask(remote(local.id, parent.id,
        title: 'Server', updatedAt: 1));

    expect((await db.subtasksDao.getSubtaskById(local.id))!.title, 'Server');
  });

  group('guest adoption', () {
    test('queues one create per live sub-task, after its task', () async {
      final guestTask = await task(userId: 'guest');
      final keep = (await repo.addSubtask(guestTask.id, 'Keep'))!;
      await repo.setSubtaskDone(keep.id, true);
      final drop = (await repo.addSubtask(guestTask.id, 'Drop'))!;
      await repo.deleteSubtask(drop.id);
      // Four guest items for the two sub-tasks, plus the task's create.
      expect(await queued(keep.id), hasLength(2));
      expect(await queued(drop.id), hasLength(2));

      await sync.adoptGuestData('u1');

      final keepItems = await queued(keep.id);
      expect(keepItems, hasLength(1));
      expect(keepItems.single.operation, 'create');
      expect(keepItems.single.entityType, 'subtask');
      final payload =
          jsonDecode(keepItems.single.payload) as Map<String, dynamic>;
      expect(payload['is_done'], true);
      expect(payload['task_id'], guestTask.id);
      expect(await queued(drop.id), isEmpty);

      final taskItem = (await queued(guestTask.id)).single;
      expect(keepItems.single.createdAt, greaterThan(taskItem.createdAt));

      final order = (await sync.getPendingItemsFor('u1'))
          .map((i) => i.entityId)
          .toList();
      expect(order, [guestTask.id, keep.id]);
    });

    test('drops queued sub-task items of a deleted guest task', () async {
      final guestTask = await task(userId: 'guest');
      final sub = (await repo.addSubtask(guestTask.id, 'Sub'))!;
      await repo.deleteTask(guestTask.id);

      await sync.adoptGuestData('u1');

      expect(await queued(sub.id), isEmpty);
      expect(await queued(guestTask.id), isEmpty);
    });
  });

  group('backfill', () {
    test('queues live sub-tasks that have nothing queued, once', () async {
      final parent = await task();
      final viaRepo = (await repo.addSubtask(parent.id, 'Queued'))!;
      await insertRow('old-1', parent.id, title: 'Old one');
      await insertRow('old-2', parent.id, title: 'Old two');
      await insertRow('old-gone', parent.id, deletedAt: 1500);
      final others = await task(userId: 'someone-else');
      await insertRow('not-mine', others.id);
      final deletedTask = await task(title: 'Deleted');
      await insertRow('under-deleted', deletedTask.id);
      await repo.deleteTask(deletedTask.id);

      final count = await sync.queueSubtasksNeverQueued('u');

      expect(count, 2);
      for (final id in ['old-1', 'old-2']) {
        final item = (await queued(id)).single;
        expect(item.entityType, 'subtask');
        expect(item.operation, 'create');
        final payload = jsonDecode(item.payload) as Map<String, dynamic>;
        expect(payload['id'], id);
        expect(payload['task_id'], parent.id);
      }
      // The one that already had an item still has exactly that one.
      expect(await queued(viaRepo.id), hasLength(1));
      expect(await queued('old-gone'), isEmpty);
      expect(await queued('not-mine'), isEmpty);
      expect(await queued('under-deleted'), isEmpty);

      expect(await sync.queueSubtasksNeverQueued('u'), 0);
    });
  });

  test('an upgrade from version 2 keeps sub-tasks and adds the column',
      () async {
    final old = NativeDatabase.memory(setup: (raw) {
      raw.execute('PRAGMA user_version = 2');
      raw.execute('CREATE TABLE tasks (id TEXT NOT NULL PRIMARY KEY, '
          'user_id TEXT NOT NULL, title TEXT NOT NULL, description TEXT, '
          "status TEXT NOT NULL DEFAULT 'pending', "
          "priority TEXT NOT NULL DEFAULT 'medium', start_at INTEGER, "
          'due_at INTEGER, duration_mins INTEGER, category_id TEXT, '
          'recurrence_id TEXT, is_recurring INTEGER NOT NULL DEFAULT 0, '
          'completed_at INTEGER, created_at INTEGER NOT NULL, '
          'updated_at INTEGER NOT NULL, deleted_at INTEGER, synced_at INTEGER)');
      raw.execute('CREATE TABLE subtasks (id TEXT NOT NULL PRIMARY KEY, '
          'task_id TEXT NOT NULL REFERENCES tasks (id), title TEXT NOT NULL, '
          'is_done INTEGER NOT NULL DEFAULT 0, '
          'position INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL, '
          'updated_at INTEGER NOT NULL)');
      raw.execute("INSERT INTO tasks (id, user_id, title, created_at, "
          "updated_at) VALUES ('t1', 'u', 'Pack', 1, 1)");
      raw.execute("INSERT INTO subtasks (id, task_id, title, is_done, "
          "position, created_at, updated_at) "
          "VALUES ('s1', 't1', 'Passport', 1, 0, 1, 1)");
    });
    final upgraded = AppDatabase.forTesting(old);
    addTearDown(upgraded.close);

    final rows = await upgraded.subtasksDao.getSubtasksForTask('t1');

    expect(rows.single.title, 'Passport');
    expect(rows.single.isDone, isTrue);
    expect(rows.single.deletedAt, isNull);
  });
}
