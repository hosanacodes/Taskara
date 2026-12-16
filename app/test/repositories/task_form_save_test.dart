import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/models/recurrence_rule.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/models/task_form_values.dart';
import 'package:taskara/repositories/recurrence_repository.dart';
import 'package:taskara/repositories/task_repository.dart';
import 'package:taskara/services/recurrence_service.dart';

void main() {
  late AppDatabase db;
  late TaskRepository repo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = TaskRepository(db);
  });

  tearDown(() => db.close());

  /// The sync queue's items of [entityType], oldest first.
  Future<List<SyncQueueRow>> queued(String entityType) async {
    final items = await db.select(db.syncQueueTable).get();
    return items.where((i) => i.entityType == entityType).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  Future<List<String>> tagNamesOf(String taskId) async =>
      (await db.tagsDao.getTagsForTask(taskId)).map((t) => t.name).toList()
        ..sort();

  /// So that a later write gets a later time than the one before it.
  Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 5));

  group('createTaskFromForm', () {
    test('saves the task pending, with no start', () async {
      final task = await repo.createTaskFromForm(
        userId: 'u',
        values: TaskFormValues(
          title: 'Pack for the trip',
          description: 'Two bags',
          priority: 'high',
          date: DateTime(2027, 3, 5),
          startMinutes: 9 * 60 + 30,
          durationMins: 45,
          categoryId: 'c',
        ),
      );

      final row = (await db.tasksDao.getTaskById(task.id))!;
      expect(row.userId, 'u');
      expect(row.title, 'Pack for the trip');
      expect(row.description, 'Two bags');
      expect(row.status, 'pending');
      expect(row.priority, 'high');
      expect(row.startAt, isNull);
      expect(row.dueAt, DateTime(2027, 3, 5, 9, 30).millisecondsSinceEpoch);
      expect(row.durationMins, 45);
      expect(row.categoryId, 'c');
      expect(row.isRecurring, isFalse);
      expect(row.recurrenceId, isNull);
      expect(row.completedAt, isNull);

      final items = await queued('task');
      expect(items.single.entityId, task.id);
      expect(items.single.operation, 'create');
    });

    test('saves the sub-tasks and tags, and queues the sub-tasks', () async {
      final task = await repo.createTaskFromForm(
        userId: 'u',
        values: const TaskFormValues(
          title: 'Pack for the trip',
          tagNames: ['#Travel', ' home '],
          subtaskTitles: [' Passport ', '   ', 'Charger'],
        ),
      );

      final subtasks = await db.subtasksDao.getSubtasksForTask(task.id);
      expect(subtasks.map((s) => s.title), ['Passport', 'Charger']);
      expect(subtasks.map((s) => s.position), [0, 1]);
      expect(subtasks.every((s) => !s.isDone), isTrue);

      expect(await tagNamesOf(task.id), ['home', 'travel']);
      expect(task.tags.map((t) => t.name), ['home', 'travel']);
      expect(task.subtasks.map((s) => s.title), ['Passport', 'Charger']);

      final subtaskItems = await queued(subtaskEntity);
      expect(subtaskItems.map((i) => i.entityId), subtasks.map((s) => s.id));
      expect(subtaskItems.every((i) => i.operation == 'create'), isTrue);

      // The task goes up before its sub-tasks, and nothing goes up for tags.
      final taskItem = (await queued('task')).single;
      expect(
        subtaskItems.every((i) => i.createdAt > taskItem.createdAt),
        isTrue,
      );
      expect(await queued('tag'), isEmpty);
    });

    test('saves an event with its end and place, and no sub-tasks', () async {
      final task = await repo.createTaskFromForm(
        userId: 'u',
        values: TaskFormValues(
          title: 'Lunch with Maya',
          description: 'Bring the plans',
          priority: 'urgent',
          durationMins: 45,
          reminderMins: 15,
          categoryId: 'c',
          tagNames: const ['family'],
          subtaskTitles: const ['Book a table'],
          repeat: const RecurrenceSettings(
            frequency: 'weekly',
            daysOfWeek: ['fri'],
          ),
          event: EventTimes(
            startDay: DateTime(2027, 3, 5),
            startMinutes: 13 * 60,
            endDay: DateTime(2027, 3, 5),
            endMinutes: 14 * 60,
          ),
          location: '  Java House ',
        ),
      );

      final row = (await db.tasksDao.getTaskById(task.id))!;
      final start = DateTime(2027, 3, 5, 13);
      final end = DateTime(2027, 3, 5, 14);
      expect(row.kind, 'event');
      expect(row.status, 'pending');
      expect(row.priority, 'medium');
      expect(row.durationMins, isNull);
      expect(row.dueAt, start.millisecondsSinceEpoch);
      expect(row.endAt, end.millisecondsSinceEpoch);
      expect(row.isAllDay, isFalse);
      expect(row.location, 'Java House');
      expect(row.description, 'Bring the plans');
      expect(row.reminderMins, 15);
      expect(row.categoryId, 'c');
      expect(row.isRecurring, isTrue);
      expect(await tagNamesOf(task.id), ['family']);

      final rule = (await db.recurrenceRulesDao.getRuleById(row.recurrenceId!))!;
      expect(RecurrenceRule.fromRow(rule).daysOfWeek, ['fri']);

      expect(await db.subtasksDao.getSubtasksForTask(task.id), isEmpty);
      expect(await queued(subtaskEntity), isEmpty);

      final item = (await queued('task')).single;
      expect(item.operation, 'create');
      final payload = jsonDecode(item.payload) as Map<String, dynamic>;
      expect(payload['kind'], 'event');
      expect(DateTime.parse(payload['due_at'] as String).toLocal(), start);
      expect(DateTime.parse(payload['end_at'] as String).toLocal(), end);
      expect(payload['is_all_day'], isFalse);
      expect(payload['location'], 'Java House');
    });

    test('saves an all-day event, with a blank place as none', () async {
      final task = await repo.createTaskFromForm(
        userId: 'u',
        values: TaskFormValues(
          title: 'Design conference',
          event: EventTimes(
            startDay: DateTime(2027, 3, 5),
            endDay: DateTime(2027, 3, 7),
            allDay: true,
          ),
          location: '  ',
        ),
      );

      final row = (await db.tasksDao.getTaskById(task.id))!;
      expect(row.dueAt, DateTime(2027, 3, 5).millisecondsSinceEpoch);
      expect(row.endAt, DateTime(2027, 3, 7).millisecondsSinceEpoch);
      expect(row.isAllDay, isTrue);
      expect(row.location, isNull);

      final item = (await queued('task')).single;
      final payload = jsonDecode(item.payload) as Map<String, dynamic>;
      expect(payload['is_all_day'], isTrue);
    });

    test('a task has none of what an event has', () async {
      final task = await repo.createTaskFromForm(
        userId: 'u',
        values: TaskFormValues(
          title: 'A',
          date: DateTime(2027, 3, 5),
          location: 'Java House',
        ),
      );

      final row = (await db.tasksDao.getTaskById(task.id))!;
      expect(row.kind, 'task');
      expect(row.endAt, isNull);
      expect(row.isAllDay, isFalse);
      expect(row.location, isNull);
    });

    test('the same tag name used twice reuses one tag row', () async {
      final first = await repo.createTaskFromForm(
        userId: 'u',
        values: const TaskFormValues(title: 'A', tagNames: ['Work', '#work']),
      );
      final second = await repo.createTaskFromForm(
        userId: 'u',
        values: const TaskFormValues(title: 'B', tagNames: ['work']),
      );

      final tags = await db.tagsDao.getAllTags();
      expect(tags.map((t) => t.name), ['work']);
      expect(tags.single.userId, 'u');
      // A UUID, as a task's id is.
      expect(tags.single.id.length, first.id.length);
      expect((await db.tasksDao.getTagsForTask(first.id)).single.tagId,
          tags.single.id);
      expect((await db.tasksDao.getTagsForTask(second.id)).single.tagId,
          tags.single.id);
    });

    test('a tag of another user is not reused', () async {
      await repo.createTaskFromForm(
        userId: 'u',
        values: const TaskFormValues(title: 'A', tagNames: ['work']),
      );
      final other = await repo.createTaskFromForm(
        userId: 'v',
        values: const TaskFormValues(title: 'B', tagNames: ['work']),
      );

      final tags = await db.tagsDao.getAllTags();
      expect(tags.map((t) => t.userId).toSet(), {'u', 'v'});
      expect(other.tags.single.userId, 'v');
    });

    test('a repeating task needs a date', () async {
      expect(
        () => repo.createTaskFromForm(
          userId: 'u',
          values: const TaskFormValues(
            title: 'A',
            repeat: RecurrenceSettings(frequency: 'daily'),
          ),
        ),
        throwsArgumentError,
      );
      expect(await db.select(db.tasksTable).get(), isEmpty);
    });

    test('monthly with a week of the month saves a relative-day rule',
        () async {
      // The last Friday of January 2027.
      final date = DateTime(2027, 1, 29);
      final task = await repo.createTaskFromForm(
        userId: 'u',
        values: TaskFormValues(
          title: 'Team lunch',
          date: date,
          startMinutes: 13 * 60,
          repeat: RecurrenceSettings(
            frequency: 'monthly',
            weekOfMonth: monthlyWeekOf(date),
          ),
        ),
      );

      expect(task.isRecurring, isTrue);
      final row = (await db.recurrenceRulesDao.getRuleById(task.recurrenceId!))!;
      expect(row.weekOfMonth, -1);
      expect(row.dayOfMonth, isNull);
      final rule = RecurrenceRule.fromRow(row);
      expect(rule.daysOfWeek, ['fri']);

      const engine = RecurrenceService();
      final next = engine.nextOccurrence(rule, after: task.dueAt!)!;
      expect(next, DateTime(2027, 2, 26, 13));
      expect(next.weekday, DateTime.friday);
      final after = engine.nextOccurrence(rule, after: next)!;
      expect(after, DateTime(2027, 3, 26, 13));

      // The rule goes up too.
      expect((await queued(recurrenceRuleEntity)).single.entityId, rule.id);
    });

    test('monthly with no week of the month repeats on the day as before',
        () async {
      final task = await repo.createTaskFromForm(
        userId: 'u',
        values: TaskFormValues(
          title: 'Pay rent',
          date: DateTime(2027, 1, 29),
          repeat: const RecurrenceSettings(frequency: 'monthly'),
        ),
      );

      final row = (await db.recurrenceRulesDao.getRuleById(task.recurrenceId!))!;
      expect(row.dayOfMonth, 29);
      expect(row.weekOfMonth, isNull);
      expect(row.daysOfWeek, isNull);
    });
  });

  group('updateTaskFromForm', () {
    test('clears description, due date, duration and category given null',
        () async {
      final task = await repo.createTaskFromForm(
        userId: 'u',
        values: TaskFormValues(
          title: 'Pack for the trip',
          description: 'Two bags',
          priority: 'high',
          date: DateTime(2027, 3, 5),
          startMinutes: 9 * 60,
          durationMins: 45,
          categoryId: 'c',
        ),
      );
      await tick();

      final updated = await repo.updateTaskFromForm(
        taskId: task.id,
        values: const TaskFormValues(title: 'Pack', priority: 'low'),
      );

      final row = (await db.tasksDao.getTaskById(task.id))!;
      expect(row.title, 'Pack');
      expect(row.priority, 'low');
      expect(row.description, isNull);
      expect(row.dueAt, isNull);
      expect(row.durationMins, isNull);
      expect(row.categoryId, isNull);
      expect(row.updatedAt, greaterThan(row.createdAt));
      expect(updated.description, isNull);
      expect(updated.dueAt, isNull);

      final items = await queued('task');
      expect(items.map((i) => i.operation), ['create', 'update']);
    });

    test('replaces the tag links', () async {
      final task = await repo.createTaskFromForm(
        userId: 'u',
        values: const TaskFormValues(title: 'A', tagNames: ['work', 'urgent']),
      );

      final updated = await repo.updateTaskFromForm(
        taskId: task.id,
        values: const TaskFormValues(title: 'A', tagNames: ['urgent', '#Home']),
      );

      expect(await tagNamesOf(task.id), ['home', 'urgent']);
      expect(updated.tags.map((t) => t.name), ['urgent', 'home']);
      // The tag no task uses any more stays a row.
      expect((await db.tagsDao.getAllTags()).map((t) => t.name),
          ['home', 'urgent', 'work']);

      await repo.updateTaskFromForm(
        taskId: task.id,
        values: const TaskFormValues(title: 'A'),
      );
      expect(await tagNamesOf(task.id), isEmpty);
    });

    test('leaves status and sub-tasks alone', () async {
      final task = await repo.createTaskFromForm(
        userId: 'u',
        values: const TaskFormValues(
          title: 'Pack for the trip',
          subtaskTitles: ['Passport', 'Charger'],
        ),
      );
      final first = (await db.subtasksDao.getSubtasksForTask(task.id)).first;
      await repo.setSubtaskDone(first.id, true);
      await repo.updateStatus(task.id, 'done');
      final before = (await db.tasksDao.getTaskById(task.id))!;
      final subtasksBefore = await db.subtasksDao.getSubtasksForTask(task.id);
      await tick();

      await repo.updateTaskFromForm(
        taskId: task.id,
        values: const TaskFormValues(
          title: 'Pack',
          subtaskTitles: ['Ignored on update'],
        ),
      );

      final row = (await db.tasksDao.getTaskById(task.id))!;
      expect(row.title, 'Pack');
      expect(row.status, 'done');
      expect(row.completedAt, before.completedAt);
      expect(await db.subtasksDao.getSubtasksForTask(task.id), subtasksBefore);
      expect((await queued(subtaskEntity)).length, 3);
    });

    test('clears the start only when the due date changed', () async {
      final due = DateTime(2027, 3, 5, 9);
      final task = await repo.createTask(
        userId: 'u',
        title: 'Old form task',
        startAt: DateTime(2027, 3, 4, 8),
        dueAt: due,
      );

      await repo.updateTaskFromForm(
        taskId: task.id,
        values: TaskFormValues(
          title: 'Renamed',
          date: DateTime(2027, 3, 5),
          startMinutes: 9 * 60,
        ),
      );
      expect((await db.tasksDao.getTaskById(task.id))!.startAt,
          DateTime(2027, 3, 4, 8).millisecondsSinceEpoch);

      await repo.updateTaskFromForm(
        taskId: task.id,
        values: TaskFormValues(
          title: 'Renamed',
          date: DateTime(2027, 3, 6),
          startMinutes: 9 * 60,
        ),
      );
      final row = (await db.tasksDao.getTaskById(task.id))!;
      expect(row.startAt, isNull);
      expect(row.dueAt, DateTime(2027, 3, 6, 9).millisecondsSinceEpoch);
    });

    test('a null repeat stops the series and keeps the rule row', () async {
      final values = TaskFormValues(
        title: 'Water the plants',
        date: DateTime(2027, 3, 5),
        repeat: const RecurrenceSettings(frequency: 'daily'),
      );
      final task = await repo.createTaskFromForm(userId: 'u', values: values);

      final updated = await repo.updateTaskFromForm(
        taskId: task.id,
        values: TaskFormValues(title: values.title, date: values.date),
      );

      expect(updated.isRecurring, isFalse);
      expect(updated.recurrenceId, task.recurrenceId);
      expect(await db.recurrenceRulesDao.getRuleById(task.recurrenceId!),
          isNotNull);
    });

    test('a changed repeat is saved to the same rule', () async {
      final date = DateTime(2027, 1, 29);
      final task = await repo.createTaskFromForm(
        userId: 'u',
        values: TaskFormValues(
          title: 'Team lunch',
          date: date,
          repeat: const RecurrenceSettings(frequency: 'monthly'),
        ),
      );
      await tick();

      final updated = await repo.updateTaskFromForm(
        taskId: task.id,
        values: TaskFormValues(
          title: 'Team lunch',
          date: date,
          repeat: const RecurrenceSettings(frequency: 'monthly', weekOfMonth: -1),
        ),
      );

      expect(updated.recurrenceId, task.recurrenceId);
      final row = (await db.recurrenceRulesDao.getRuleById(task.recurrenceId!))!;
      expect(row.weekOfMonth, -1);
      expect(row.dayOfMonth, isNull);
      expect(RecurrenceRule.fromRow(row).daysOfWeek, ['fri']);
      expect((await queued(recurrenceRuleEntity)).map((i) => i.operation),
          ['create', 'update']);
    });

    test('a task that does not exist is an error', () async {
      expect(
        () => repo.updateTaskFromForm(
          taskId: 'missing',
          values: const TaskFormValues(title: 'A'),
        ),
        throwsStateError,
      );
    });
  });

  group('updateTaskFromForm on an event', () {
    late Task saved;

    EventTimes until(int hour, int minute) => EventTimes(
          startDay: DateTime(2027, 3, 5),
          startMinutes: 13 * 60,
          endDay: DateTime(2027, 3, 5),
          endMinutes: hour * 60 + minute,
        );

    setUp(() async {
      saved = await repo.createTaskFromForm(
        userId: 'u',
        values: TaskFormValues(
          title: 'Lunch with Maya',
          description: 'Bring the album',
          event: until(14, 0),
          location: 'Java House',
          reminderMins: 15,
          tagNames: const ['family'],
          repeat: const RecurrenceSettings(
            frequency: 'weekly',
            daysOfWeek: ['fri'],
          ),
        ),
      );
      await db.delete(db.syncQueueTable).go();
      await tick();
    });

    test('keeps it an event, and stores and queues its end and place',
        () async {
      await repo.updateTaskFromForm(
        taskId: saved.id,
        values: TaskFormValues(
          title: 'Lunch with Maya',
          description: 'Bring the album',
          event: until(15, 30),
          location: ' Artcaffe ',
          reminderMins: 15,
          tagNames: const ['family'],
          repeat: const RecurrenceSettings(
            frequency: 'weekly',
            daysOfWeek: ['fri'],
          ),
        ),
      );

      final row = (await db.tasksDao.getTaskById(saved.id))!;
      expect(row.kind, 'event');
      expect(row.dueAt, DateTime(2027, 3, 5, 13).millisecondsSinceEpoch);
      expect(row.endAt, DateTime(2027, 3, 5, 15, 30).millisecondsSinceEpoch);
      expect(row.isAllDay, isFalse);
      expect(row.location, 'Artcaffe');
      expect(row.durationMins, isNull);
      expect(row.recurrenceId, saved.recurrenceId);

      final item = (await db.select(db.syncQueueTable).get()).single;
      expect((item.entityType, item.operation), ('task', 'update'));
      final payload = jsonDecode(item.payload) as Map<String, dynamic>;
      expect(payload['kind'], 'event');
      expect(payload['location'], 'Artcaffe');
      expect(
        DateTime.parse(payload['end_at'] as String).toLocal(),
        DateTime(2027, 3, 5, 15, 30),
      );
    });

    test('turned into an all-day one, it ends at the midnight of its last day',
        () async {
      await repo.updateTaskFromForm(
        taskId: saved.id,
        values: TaskFormValues(
          title: 'Lunch with Maya',
          event: until(14, 0)
              .withAllDay(true)
              .endingAt(day: DateTime(2027, 3, 6)),
          location: '  ',
        ),
      );

      final row = (await db.tasksDao.getTaskById(saved.id))!;
      expect(row.isAllDay, isTrue);
      expect(row.dueAt, DateTime(2027, 3, 5).millisecondsSinceEpoch);
      expect(row.endAt, DateTime(2027, 3, 6).millisecondsSinceEpoch);
      expect(row.location, isNull);
    });

    test('saved as it is, it writes and queues nothing', () async {
      final before = (await db.tasksDao.getTaskById(saved.id))!;

      await repo.updateTaskFromForm(
        taskId: saved.id,
        values: TaskFormValues.fromTask(saved, saved.recurrence),
      );

      expect(await db.tasksDao.getTaskById(saved.id), before);
      expect(await db.select(db.syncQueueTable).get(), isEmpty);
      expect(await tagNamesOf(saved.id), ['family']);
    });

    test('a task does not turn into one', () async {
      final task = await repo.createTaskFromForm(
        userId: 'u',
        values: const TaskFormValues(title: 'Pack'),
      );

      await expectLater(
        repo.updateTaskFromForm(
          taskId: task.id,
          values: TaskFormValues(title: 'Pack', event: until(14, 0)),
        ),
        throwsArgumentError,
      );
      expect((await db.tasksDao.getTaskById(task.id))!.kind, 'task');
    });
  });

  group('updateTaskFromForm on a monthly day 31 series', () {
    late String taskId;
    late String ruleId;

    // The series' task for February 2027, which falls on the 28th.
    setUp(() async {
      final task = await repo.createTaskFromForm(
        userId: 'u',
        values: TaskFormValues(
          title: 'Pay rent',
          date: DateTime(2027, 1, 31),
          startMinutes: 9 * 60,
          repeat: const RecurrenceSettings(frequency: 'monthly'),
        ),
      );
      taskId = task.id;
      ruleId = task.recurrenceId!;
      await (db.update(db.tasksTable)..where((t) => t.id.equals(taskId))).write(
        TasksTableCompanion(
          dueAt: Value(DateTime(2027, 2, 28, 9).millisecondsSinceEpoch),
        ),
      );
      await db.delete(db.syncQueueTable).go();
    });

    Future<RecurrenceRuleRow> rule() async =>
        (await db.recurrenceRulesDao.getRuleById(ruleId))!;

    /// Saves the task as the edit form does, which sends the repeat back with
    /// the rule's day until the user changes it.
    Future<void> save({
      String title = 'Pay rent',
      DateTime? date,
      int startMinutes = 9 * 60,
      int interval = 1,
      int? dayOfMonth = 31,
    }) =>
        repo.updateTaskFromForm(
          taskId: taskId,
          values: TaskFormValues(
            title: title,
            date: date ?? DateTime(2027, 2, 28),
            startMinutes: startMinutes,
            repeat: RecurrenceSettings(
              frequency: 'monthly',
              interval: interval,
              dayOfMonth: dayOfMonth,
            ),
          ),
        );

    test('a title change leaves the rule as it was', () async {
      final before = await rule();
      expect(before.dayOfMonth, 31);

      await save(title: 'Pay the rent');
      // The same, with a repeat that names no day.
      await save(title: 'Rent', dayOfMonth: null);

      expect(await rule(), before);
      expect(await queued(recurrenceRuleEntity), isEmpty);
      final row = (await db.tasksDao.getTaskById(taskId))!;
      expect(row.title, 'Rent');
      expect(row.isRecurring, isTrue);
      expect(row.recurrenceId, ruleId);
    });

    test('a change of the time of day keeps the day 31', () async {
      final before = await rule();

      await save(startMinutes: 14 * 60 + 30);

      expect(await rule(), before);
      expect(await queued(recurrenceRuleEntity), isEmpty);
      expect((await db.tasksDao.getTaskById(taskId))!.dueAt,
          DateTime(2027, 2, 28, 14, 30).millisecondsSinceEpoch);
    });

    test('a moved date gives the rule the new day', () async {
      await save(date: DateTime(2027, 3, 15));

      expect((await rule()).dayOfMonth, 15);
      expect((await queued(recurrenceRuleEntity)).single.operation, 'update');
    });

    test('a changed interval rewrites the rule with the due day', () async {
      await save(interval: 2);

      final after = await rule();
      expect(after.interval, 2);
      expect(after.dayOfMonth, 28);
      expect((await queued(recurrenceRuleEntity)).single.operation, 'update');
    });
  });

  group('reminder', () {
    /// A day ahead, so that no occurrence of a repeat has been missed.
    DateTime tomorrow() {
      final now = DateTime.now();
      return DateTime(now.year, now.month, now.day + 1);
    }

    Future<Task> create({int? reminderMins = 60, RecurrenceSettings? repeat}) {
      return repo.createTaskFromForm(
        userId: 'u',
        values: TaskFormValues(
          title: 'Prepare client proposal',
          date: tomorrow(),
          startMinutes: 10 * 60 + 30,
          reminderMins: reminderMins,
          tagNames: const ['client'],
          repeat: repeat,
        ),
      );
    }

    Future<int?> stored(String id) async =>
        (await db.tasksDao.getTaskById(id))!.reminderMins;

    /// The task as the form opens it: with its tags.
    Future<Task> readTask(String id) async =>
        (await repo.watchTaskById(id).first)!;

    /// What was queued as [operation] for task [id].
    Future<Map<String, dynamic>> sent(String id, String operation) async {
      final item = (await queued('task'))
          .singleWhere((i) => i.entityId == id && i.operation == operation);
      return jsonDecode(item.payload) as Map<String, dynamic>;
    }

    /// The open task of the series that is not [first].
    Future<TaskRow> nextOf(Task first) {
      return (db.select(db.tasksTable)
            ..where((t) => t.id.isNotValue(first.id) & t.deletedAt.isNull()))
          .getSingle();
    }

    test('create saves it', () async {
      final task = await create(reminderMins: 120);

      expect(await stored(task.id), 120);
      expect(task.reminderMins, 120);
    });

    test('create with none saves none', () async {
      final task = await create(reminderMins: null);

      expect(await stored(task.id), isNull);
      expect(task.reminderMins, isNull);
    });

    test('update saves a changed one, as given', () async {
      final task = await create(reminderMins: 60);

      final updated = await repo.updateTaskFromForm(
        taskId: task.id,
        values: TaskFormValues(
          title: 'Prepare client proposal',
          date: tomorrow(),
          startMinutes: 10 * 60 + 30,
          reminderMins: 15,
        ),
      );

      expect(await stored(task.id), 15);
      expect(updated.reminderMins, 15);
    });

    test('update with null clears it', () async {
      final task = await create(reminderMins: 60);

      final updated = await repo.updateTaskFromForm(
        taskId: task.id,
        values: TaskFormValues(title: 'Prepare client proposal', date: tomorrow()),
      );

      expect(await stored(task.id), isNull);
      expect(updated.reminderMins, isNull);
    });

    test('update puts it on the queued task', () async {
      final task = await create(reminderMins: 60);

      await repo.updateTaskFromForm(
        taskId: task.id,
        values: TaskFormValues(
          title: 'Prepare client proposal',
          date: tomorrow(),
          reminderMins: 1440,
        ),
      );

      expect((await sent(task.id, 'create'))['reminder_mins'], 60);
      expect((await sent(task.id, 'update'))['reminder_mins'], 1440);
    });

    test('a status change keeps it', () async {
      final task = await create(reminderMins: 30);

      await repo.updateStatus(task.id, 'ongoing');
      expect(await stored(task.id), 30);

      await repo.updateStatus(task.id, 'done');
      expect(await stored(task.id), 30);
    });

    test('a tag-only edit keeps it', () async {
      final task = await create(reminderMins: 30);
      final opened = TaskFormValues.fromTask(
        (await readTask(task.id)),
        null,
      );

      await repo.updateTaskFromForm(
        taskId: task.id,
        values: TaskFormValues(
          title: opened.title,
          date: opened.date,
          startMinutes: opened.startMinutes,
          reminderMins: opened.reminderMins,
          tagNames: const ['client', 'q4'],
        ),
      );

      expect(await stored(task.id), 30);
      expect(await tagNamesOf(task.id), ['client', 'q4']);
    });

    test('the old updateTask keeps it', () async {
      final task = await create(reminderMins: 120);

      await repo.updateTask((await readTask(task.id)).copyWith(priority: 'high'));

      final row = (await db.tasksDao.getTaskById(task.id))!;
      expect(row.priority, 'high');
      expect(row.reminderMins, 120);
      expect((await sent(task.id, 'update'))['reminder_mins'], 120);
    });

    test('the next task of a repeat copies it', () async {
      final first = await create(
        reminderMins: 45,
        repeat: const RecurrenceSettings(frequency: 'daily'),
      );

      await repo.updateStatus(first.id, 'done');

      final next = await nextOf(first);
      expect(next.reminderMins, 45);
      expect(next.status, 'pending');
      expect((await sent(next.id, 'create'))['reminder_mins'], 45);
    });

    test('the next task of a repeat with none has none', () async {
      final first = await create(
        reminderMins: null,
        repeat: const RecurrenceSettings(frequency: 'daily'),
      );

      await repo.updateStatus(first.id, 'done');

      expect((await nextOf(first)).reminderMins, isNull);
    });

    test("delete-only's replacement copies it", () async {
      final first = await create(
        reminderMins: 1440,
        repeat: const RecurrenceSettings(frequency: 'daily'),
      );

      await repo.deleteTaskOnly(first.id);

      expect((await db.tasksDao.getTaskById(first.id))!.deletedAt, isNotNull);
      expect((await nextOf(first)).reminderMins, 1440);
    });
  });
}
