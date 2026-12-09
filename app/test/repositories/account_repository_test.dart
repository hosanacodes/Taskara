import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/repositories/account_repository.dart';

/// The rows one owner has, by id, and the queue items that name them.
class _Seeded {
  _Seeded(this.userId);

  final String userId;
  final tasks = <String>{};
  final subtasks = <String>{};
  final rules = <String>{};
  final tags = <String>{};
  final categories = <String>{};
  final links = <String>{};

  /// Every id a queue item may name.
  Set<String> get entityIds =>
      {...tasks, ...subtasks, ...rules, ...tags, ...categories};
}

void main() {
  late AppDatabase db;
  late SharedPreferences prefs;
  late AccountRepository repo;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    SharedPreferences.setMockInitialValues({
      'last_sync_timestamp_user-1': 1000,
      'subtask_backfill_done_user-1': true,
      'last_sync_timestamp_user-2': 2000,
      'subtask_backfill_done_user-2': true,
      'theme_mode': 'dark',
    });
    prefs = await SharedPreferences.getInstance();
    repo = AccountRepository(db, prefs);
  });

  tearDown(() => db.close());

  int queueCount = 0;

  Future<void> queue(String entityType, String entityId, String operation) {
    return db.into(db.syncQueueTable).insert(SyncQueueTableCompanion.insert(
          id: 'q-${queueCount++}',
          entityType: entityType,
          entityId: entityId,
          operation: operation,
          payload: '{}',
          createdAt: queueCount,
        ));
  }

  /// Gives [userId] a category and a deleted one, a rule, a tag, a task that
  /// uses them all and a deleted task, a sub-task and a deleted one on each
  /// task, and a queue item for each of those rows, a task's with two.
  Future<_Seeded> seed(String userId) async {
    final s = _Seeded(userId);
    final key = userId;

    for (final (suffix, deleted) in [('', false), ('-deleted', true)]) {
      final id = 'cat-$key$suffix';
      await db.categoriesDao.insertCategory(CategoriesTableCompanion.insert(
        id: id,
        userId: userId,
        name: 'Category $id',
        colour: '#4F46E5',
        createdAt: 1,
        updatedAt: 1,
        deletedAt: Value(deleted ? 2 : null),
      ));
      s.categories.add(id);
      await queue('category', id, deleted ? 'delete' : 'create');
    }

    final rule = 'rule-$key';
    await db.recurrenceRulesDao.insertRule(RecurrenceRulesTableCompanion.insert(
      id: rule,
      userId: userId,
      frequency: 'daily',
      createdAt: 1,
    ));
    s.rules.add(rule);
    await queue('recurrence_rule', rule, 'create');

    final tag = 'tag-$key';
    await db.tagsDao.insertTag(
      TagsTableCompanion.insert(id: tag, userId: userId, name: 'tag $key'),
    );
    s.tags.add(tag);
    await queue('tag', tag, 'create');

    for (final (suffix, deleted) in [('', false), ('-deleted', true)]) {
      final id = 'task-$key$suffix';
      await db.tasksDao.insertTask(TasksTableCompanion.insert(
        id: id,
        userId: userId,
        title: 'Task $id',
        createdAt: 1,
        updatedAt: 1,
        categoryId: Value('cat-$key'),
        recurrenceId: Value(rule),
        deletedAt: Value(deleted ? 2 : null),
      ));
      s.tasks.add(id);
      await db.tasksDao.setTagsForTask(id, [tag]);
      s.links.add('$id:$tag');
      await queue('task', id, 'create');
      await queue('task', id, 'update');

      for (final subtask in ['$id/live', '$id/gone']) {
        await db.subtasksDao.insertSubtask(SubtasksTableCompanion.insert(
          id: subtask,
          taskId: id,
          title: subtask,
          createdAt: 1,
          updatedAt: 1,
          deletedAt: Value(subtask.endsWith('/gone') ? 2 : null),
        ));
        s.subtasks.add(subtask);
        await queue('subtask', subtask, 'create');
      }
    }
    return s;
  }

  Future<Set<String>> rowIds() async => {
        for (final r in await db.select(db.tasksTable).get()) r.id,
        for (final r in await db.select(db.subtasksTable).get()) r.id,
        for (final r in await db.select(db.recurrenceRulesTable).get()) r.id,
        for (final r in await db.select(db.tagsTable).get()) r.id,
        for (final r in await db.select(db.categoriesTable).get()) r.id,
      };

  Future<Set<String>> links() async => {
        for (final r in await db.select(db.taskTagsTable).get())
          '${r.taskId}:${r.tagId}',
      };

  Future<List<String>> queuedIds() async => [
        for (final r in await db.select(db.syncQueueTable).get()) r.entityId,
      ];

  /// Every row of every table, as text, so that two states can be compared.
  Future<Map<String, Set<String>>> dump() async => {
        'tasks': {for (final r in await db.select(db.tasksTable).get()) '$r'},
        'subtasks': {
          for (final r in await db.select(db.subtasksTable).get()) '$r',
        },
        'rules': {
          for (final r in await db.select(db.recurrenceRulesTable).get()) '$r',
        },
        'tags': {for (final r in await db.select(db.tagsTable).get()) '$r'},
        'categories': {
          for (final r in await db.select(db.categoriesTable).get()) '$r',
        },
        'links': {
          for (final r in await db.select(db.taskTagsTable).get()) '$r',
        },
        'queue': {
          for (final r in await db.select(db.syncQueueTable).get()) '$r',
        },
      };

  group('removeLocalAccountData', () {
    test('removes every row and queue item of the user and both preference keys',
        () async {
      final gone = await seed('user-1');
      await seed('user-2');
      await seed('guest');

      await repo.removeLocalAccountData('user-1');

      final left = await rowIds();
      expect(left.intersection(gone.entityIds), isEmpty);
      expect((await links()).intersection(gone.links), isEmpty);
      expect((await queuedIds()).toSet().intersection(gone.entityIds), isEmpty);
      expect(await db.tasksDao.getTasksOwnedBy('user-1'), isEmpty);
      expect(await db.categoriesDao.getCategoriesOwnedBy('user-1'), isEmpty);
      expect(await db.tagsDao.getTagsOwnedBy('user-1'), isEmpty);
      expect(await db.recurrenceRulesDao.getRulesOwnedBy('user-1'), isEmpty);

      expect(prefs.containsKey('last_sync_timestamp_user-1'), isFalse);
      expect(prefs.containsKey('subtask_backfill_done_user-1'), isFalse);
    });

    test('removes deleted rows too, and the sub-tasks of deleted tasks',
        () async {
      final gone = await seed('user-1');
      expect(gone.tasks, contains('task-user-1-deleted'));
      expect(gone.subtasks, contains('task-user-1-deleted/gone'));

      await repo.removeLocalAccountData('user-1');

      expect(await rowIds(), isEmpty);
      expect(await links(), isEmpty);
      expect(await queuedIds(), isEmpty);
    });

    test("leaves a guest's and a second user's rows, queue items and keys",
        () async {
      await seed('user-1');
      final second = await seed('user-2');
      final guest = await seed('guest');
      final before = await dump();

      await repo.removeLocalAccountData('user-1');

      // Exactly what the two others own is left: every row, every link, and
      // every queue item, the same as it was.
      expect(await rowIds(), {...second.entityIds, ...guest.entityIds});
      expect(await links(), {...second.links, ...guest.links});
      final queued = await queuedIds();
      expect(queued.toSet(), {...second.entityIds, ...guest.entityIds});
      // Twelve each: one for every row, and a second for each task.
      expect(queued.length, 24);

      final after = await dump();
      for (final table in after.keys) {
        expect(before[table]!.containsAll(after[table]!), isTrue, reason: table);
      }
      expect(after['tasks']!.length, 4);
      expect(after['subtasks']!.length, 8);

      expect(prefs.getInt('last_sync_timestamp_user-2'), 2000);
      expect(prefs.getBool('subtask_backfill_done_user-2'), isTrue);
      expect(prefs.getString('theme_mode'), 'dark');
    });

    test('a user with no rows changes nothing', () async {
      await seed('user-2');
      final before = await dump();

      await repo.removeLocalAccountData('user-1');

      expect(await dump(), before);
      expect(prefs.containsKey('last_sync_timestamp_user-1'), isFalse);
    });

    test('is one transaction: a failure part way removes nothing', () async {
      await seed('user-1');
      await seed('guest');
      // The last rows to go are the categories, so this fails after the rest
      // have been removed.
      await db.customStatement(
        'CREATE TRIGGER block_category_delete BEFORE DELETE ON categories '
        "BEGIN SELECT RAISE(ABORT, 'blocked'); END",
      );
      final before = await dump();

      await expectLater(
        repo.removeLocalAccountData('user-1'),
        throwsA(anything),
      );

      expect(await dump(), before);
      // The keys go last, so they are still there.
      expect(prefs.getInt('last_sync_timestamp_user-1'), 1000);
      expect(prefs.getBool('subtask_backfill_done_user-1'), isTrue);
    });

    test('refuses the guest and an empty id, and removes nothing', () async {
      await seed('guest');
      final before = await dump();

      expect(() => repo.removeLocalAccountData('guest'), throwsArgumentError);
      expect(() => repo.removeLocalAccountData(''), throwsArgumentError);
      await Future<void>.delayed(Duration.zero);

      expect(await dump(), before);
    });
  });
}
