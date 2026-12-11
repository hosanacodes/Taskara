import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/repositories/category_repository.dart';
import 'package:taskara/repositories/task_repository.dart';

/// A change and its sync queue item are saved together, or not at all.
void main() {
  late AppDatabase db;
  late TaskRepository tasks;
  late CategoryRepository categories;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    tasks = TaskRepository(db);
    categories = CategoryRepository(db);
  });

  tearDown(() => db.close());

  /// From here on nothing can be added to the sync queue.
  Future<void> breakTheQueue() => db.customStatement(
        'CREATE TRIGGER no_queue BEFORE INSERT ON sync_queue '
        "BEGIN SELECT RAISE(ABORT, 'queue closed'); END",
      );

  final refused = throwsA(predicate((e) => '$e'.contains('queue closed')));

  Future<CategoryRow?> row(String id) =>
      db.categoriesDao.getCategoryByIdIncludingDeleted(id);

  test('a category is not created without its queue item', () async {
    await breakTheQueue();

    await expectLater(
      categories.createCategory(userId: 'u', name: 'Home', colour: '#112233'),
      refused,
    );

    expect(await db.select(db.categoriesTable).get(), isEmpty);
  });

  test('a category is not changed without its queue item', () async {
    final category = await categories.createCategory(
        userId: 'u', name: 'Home', colour: '#112233');
    await breakTheQueue();

    await expectLater(
      categories.updateCategory(category.copyWith(name: 'Work')),
      refused,
    );

    expect((await row(category.id))!.name, 'Home');
  });

  test('a category is not deleted without its queue item', () async {
    final category = await categories.createCategory(
        userId: 'u', name: 'Home', colour: '#112233');
    await breakTheQueue();

    await expectLater(categories.deleteCategory(category.id), refused);

    expect((await row(category.id))!.deletedAt, isNull);
  });

  test('a task is not deleted without its queue item', () async {
    final task = await tasks.createTask(userId: 'u', title: 'Pack');
    await breakTheQueue();

    await expectLater(tasks.deleteTask(task.id), refused);

    expect((await db.tasksDao.getTaskById(task.id))!.deletedAt, isNull);
  });
}
