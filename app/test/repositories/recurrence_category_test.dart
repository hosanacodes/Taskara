import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/models/task_form_values.dart';
import 'package:taskara/repositories/category_repository.dart';
import 'package:taskara/repositories/recurrence_repository.dart';
import 'package:taskara/repositories/task_repository.dart';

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

  Future<String> category() async => (await categories.createCategory(
        userId: 'u',
        name: 'Home',
        colour: '#112233',
      ))
          .id;

  Future<Task> repeating(String categoryId) => tasks.createTaskFromForm(
        userId: 'u',
        values: TaskFormValues(
          title: 'Water the plants',
          date: DateTime.now().add(const Duration(days: 1)),
          categoryId: categoryId,
          repeat: const RecurrenceSettings(frequency: 'daily'),
        ),
      );

  /// The task made after [first] in its series.
  Future<TaskRow> next(Task first) => (db.select(db.tasksTable)
        ..where((t) =>
            t.recurrenceId.equals(first.recurrenceId!) &
            t.id.isNotValue(first.id)))
      .getSingle();

  /// The category the queued create of [taskId] sends.
  Future<Object?> sentCategory(String taskId) async {
    final item = await (db.select(db.syncQueueTable)
          ..where((q) =>
              q.entityId.equals(taskId) & q.operation.equals('create')))
        .getSingle();
    final payload = jsonDecode(item.payload) as Map<String, dynamic>;
    expect(payload, contains('category_id'));
    return payload['category_id'];
  }

  Future<void> expectNextCategory(Task first, String? expected) async {
    final made = await next(first);
    expect(made.categoryId, expected);
    expect(await sentCategory(made.id), expected);
  }

  test('the next task keeps a category that is still there', () async {
    final id = await category();
    final first = await repeating(id);

    await tasks.updateStatus(first.id, 'done');

    await expectNextCategory(first, id);
  });

  test('the next task drops a category deleted on this phone', () async {
    final id = await category();
    final first = await repeating(id);
    await categories.deleteCategory(id);

    await tasks.updateStatus(first.id, 'done');

    await expectNextCategory(first, null);
    // The task copied from is not changed.
    expect((await db.tasksDao.getTaskById(first.id))!.categoryId, id);
  });

  test('the next task drops a category this phone does not have', () async {
    final first = await repeating('never-pulled');

    await tasks.updateStatus(first.id, 'done');

    await expectNextCategory(first, null);
  });

  test('deleting one occurrence follows the same rule', () async {
    final id = await category();
    final first = await repeating(id);
    await categories.deleteCategory(id);

    await tasks.deleteTaskOnly(first.id);

    await expectNextCategory(first, null);
  });
}
