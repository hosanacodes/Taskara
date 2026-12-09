import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/models/task_form_values.dart';
import 'package:taskara/repositories/category_repository.dart';
import 'package:taskara/repositories/recurrence_repository.dart';
import 'package:taskara/repositories/task_repository.dart';
import 'package:taskara/services/export_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late TaskRepository tasks;
  late CategoryRepository categories;
  late Directory folder;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    tasks = TaskRepository(db);
    categories = CategoryRepository(db);
    folder = Directory.systemTemp.createTempSync('taskara_export_test_');
  });

  tearDown(() async {
    await db.close();
    if (folder.existsSync()) folder.deleteSync(recursive: true);
  });

  Future<Map<String, dynamic>> export(String userId, {DateTime? now}) {
    return buildTasksExport(
      userId: userId,
      tasks: tasks,
      categories: categories,
      now: now,
    );
  }

  List<Map<String, dynamic>> entries(Map<String, dynamic> export) =>
      (export['tasks'] as List).cast<Map<String, dynamic>>();

  List<String> titles(Map<String, dynamic> export) =>
      [for (final e in entries(export)) e['title'] as String];

  Future<Task> add(String userId, TaskFormValues values) =>
      tasks.createTaskFromForm(userId: userId, values: values);

  /// So that a later write gets a later time than the one before it.
  Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 5));

  group('the map for a user', () {
    test("holds that user's tasks and categories only", () async {
      await add('u1', const TaskFormValues(title: 'Mine'));
      await add('u2', const TaskFormValues(title: 'Theirs'));
      await add('guest', const TaskFormValues(title: "Guest's"));
      await categories.createCategory(
          userId: 'u1', name: 'Work', colour: '#4F52E8');
      await categories.createCategory(
          userId: 'u2', name: 'Play', colour: '#34C27A');

      final mine = await export('u1');
      expect(titles(mine), ['Mine']);
      expect([for (final c in mine['categories'] as List) c['name']], ['Work']);

      expect(titles(await export('u2')), ['Theirs']);
      expect(titles(await export('guest')), ["Guest's"]);
      expect(titles(await export('nobody')), isEmpty);
    });

    test('leaves out deleted tasks, categories and sub-tasks', () async {
      final kept = await add(
        'u',
        const TaskFormValues(title: 'Kept', subtaskTitles: ['stays', 'goes']),
      );
      final gone = await add('u', const TaskFormValues(title: 'Gone'));
      await tasks.deleteTask(gone.id);

      final subtasks = await db.subtasksDao.getSubtasksForTask(kept.id);
      await tasks
          .deleteSubtask(subtasks.firstWhere((s) => s.title == 'goes').id);

      final work = await categories.createCategory(
          userId: 'u', name: 'Work', colour: '#4F52E8');
      final old = await categories.createCategory(
          userId: 'u', name: 'Old', colour: '#F59E0B');
      await categories.deleteCategory(old.id);
      await add(
        'u',
        TaskFormValues(title: 'In deleted', categoryId: old.id),
      );
      await add('u', TaskFormValues(title: 'In kept', categoryId: work.id));

      final result = await export('u');

      expect(
          titles(result), unorderedEquals(['Kept', 'In deleted', 'In kept']));
      expect(
          [for (final c in result['categories'] as List) c['name']], ['Work']);
      final byTitle = {for (final e in entries(result)) e['title']: e};
      expect([for (final s in byTitle['Kept']!['subtasks']) s['title']],
          ['stays']);
      // A task whose category was deleted reads as having none.
      expect(byTitle['In deleted']!['category'], isNull);
      expect(byTitle['In kept']!['category'], 'Work');
    });

    test('lists the tasks oldest first, whatever was changed last', () async {
      await add('u', const TaskFormValues(title: 'first'));
      await tick();
      final second = await add('u', const TaskFormValues(title: 'second'));
      await tick();
      await add('u', const TaskFormValues(title: 'third'));
      await tick();
      // Changing the second makes it the most recently updated.
      await tasks.updateStatus(second.id, 'done');

      expect(titles(await export('u')), ['first', 'second', 'third']);
    });

    test('names the app, the format and the export time in UTC', () async {
      final now = DateTime(2026, 12, 9, 8, 30, 15);

      final result = await export('u', now: now);

      expect(result['app'], 'Taskara');
      expect(result['format'], 1);
      expect(result['exported_at'], now.toUtc().toIso8601String());
      expect(result['exported_at'] as String, endsWith('Z'));
      expect(result.keys.toSet(),
          {'app', 'format', 'exported_at', 'categories', 'tasks'});
    });

    test('gives each category its name, colour and icon', () async {
      await categories.createCategory(
          userId: 'u', name: 'Work', colour: '#4F52E8', icon: 'checklist');
      await categories.createCategory(
          userId: 'u', name: 'Plain', colour: '#14B8A6');

      final list = (await export('u'))['categories'] as List;

      expect(list, [
        {'name': 'Plain', 'colour': '#14B8A6', 'icon': null},
        {'name': 'Work', 'colour': '#4F52E8', 'icon': 'checklist'},
      ]);
    });
  });

  group('a task', () {
    test('carries its category name, tags, sub-tasks and repeat', () async {
      final work = await categories.createCategory(
          userId: 'u', name: 'Work', colour: '#4F52E8');
      final due = DateTime(2026, 12, 14, 9, 30);
      final task = await add(
        'u',
        TaskFormValues(
          title: 'Weekly review',
          description: 'Go through the board',
          priority: 'high',
          date: due,
          startMinutes: 9 * 60 + 30,
          durationMins: 45,
          reminderMins: 15,
          categoryId: work.id,
          tagNames: const ['Home', '#errands'],
          subtaskTitles: const ['Prepare', 'Present'],
          repeat: const RecurrenceSettings(
            frequency: 'weekly',
            interval: 2,
            daysOfWeek: ['mon', 'wed'],
            maxCount: 5,
          ),
        ),
      );
      final first = (await db.subtasksDao.getSubtasksForTask(task.id)).first;
      await tasks.setSubtaskDone(first.id, true);

      final entry = entries(await export('u')).single;

      expect(entry['title'], 'Weekly review');
      expect(entry['description'], 'Go through the board');
      expect(entry['status'], 'pending');
      expect(entry['priority'], 'high');
      expect(entry['due'], due.toUtc().toIso8601String());
      expect(entry['all_day'], isFalse);
      expect(entry['duration_mins'], 45);
      expect(entry['reminder_mins'], 15);
      expect(entry['category'], 'Work');
      expect(entry['tags'], ['errands', 'home']);
      expect(entry['subtasks'], [
        {'title': 'Prepare', 'done': true},
        {'title': 'Present', 'done': false},
      ]);
      expect(entry['repeat'], {
        'frequency': 'weekly',
        'interval': 2,
        'days_of_week': ['mon', 'wed'],
        'day_of_month': null,
        'week_of_month': null,
        'end_date': null,
        'end_count': 5,
      });
      expect(entry['completed_at'], isNull);
      expect(entry['created_at'], isA<String>());
    });

    test('carries a monthly repeat with its day and end date', () async {
      final due = DateTime(2026, 12, 15, 0, 0);
      final end = DateTime(2027, 6, 30);
      await add(
        'u',
        TaskFormValues(
          title: 'Rent',
          date: due,
          repeat: RecurrenceSettings(frequency: 'monthly', endDate: end),
        ),
      );
      await add(
        'u',
        TaskFormValues(
          title: 'Last Tuesday',
          date: DateTime(2026, 12, 29),
          repeat: const RecurrenceSettings(
            frequency: 'monthly',
            weekOfMonth: -1,
          ),
        ),
      );

      final byTitle = {
        for (final e in entries(await export('u'))) e['title']: e['repeat'],
      };

      expect(byTitle['Rent'], {
        'frequency': 'monthly',
        'interval': 1,
        'days_of_week': null,
        'day_of_month': 15,
        'week_of_month': null,
        'end_date': end.toUtc().toIso8601String(),
        'end_count': null,
      });
      final relative = byTitle['Last Tuesday'] as Map<String, dynamic>;
      expect(relative['week_of_month'], -1);
      expect(relative['day_of_month'], isNull);
      expect(relative['days_of_week'], ['tue']);
    });

    test('with none of those has null or empty values', () async {
      await add('u', const TaskFormValues(title: 'Plain'));

      final entry = entries(await export('u')).single;

      expect(entry, {
        'title': 'Plain',
        'description': null,
        'status': 'pending',
        'priority': 'medium',
        'due': null,
        'all_day': false,
        'duration_mins': null,
        'reminder_mins': null,
        'category': null,
        'tags': <String>[],
        'subtasks': <Object?>[],
        'repeat': null,
        'created_at': entry['created_at'],
        'completed_at': null,
      });
      expect(DateTime.parse(entry['created_at'] as String).isUtc, isTrue);
    });

    test('is all day when due at local midnight, otherwise not', () async {
      await add(
          'u', TaskFormValues(title: 'Day', date: DateTime(2026, 12, 20)));
      await add(
        'u',
        TaskFormValues(
          title: 'Timed',
          date: DateTime(2026, 12, 20),
          startMinutes: 14 * 60,
        ),
      );

      final byTitle = {
        for (final e in entries(await export('u'))) e['title']: e,
      };

      expect(byTitle['Day']!['all_day'], isTrue);
      expect(byTitle['Timed']!['all_day'], isFalse);
      expect(byTitle['Day']!['due'], isA<String>());
    });

    test('carries its completion time once done', () async {
      final task = await add('u', const TaskFormValues(title: 'Finish me'));
      await tasks.updateStatus(task.id, 'done');
      final stored = await db.tasksDao.getTaskById(task.id);

      final entry = entries(await export('u')).single;

      expect(entry['status'], 'done');
      expect(
        entry['completed_at'],
        DateTime.fromMillisecondsSinceEpoch(stored!.completedAt!)
            .toUtc()
            .toIso8601String(),
      );
    });

    test('no longer repeats once its series was stopped', () async {
      final task = await add(
        'u',
        TaskFormValues(
          title: 'Was daily',
          date: DateTime(2026, 12, 20),
          repeat: const RecurrenceSettings(frequency: 'daily'),
        ),
      );
      await tasks.updateTaskFromForm(
        taskId: task.id,
        values:
            TaskFormValues(title: 'Was daily', date: DateTime(2026, 12, 20)),
      );

      expect(entries(await export('u')).single['repeat'], isNull);
    });

    test('is written with no id, user id or sync field', () async {
      final work = await categories.createCategory(
          userId: 'user-id-7', name: 'Work', colour: '#4F52E8');
      final task = await add(
        'user-id-7',
        TaskFormValues(
          title: 'Everything',
          date: DateTime(2026, 12, 14),
          categoryId: work.id,
          tagNames: const ['x'],
          subtaskTitles: const ['one'],
          repeat: const RecurrenceSettings(frequency: 'daily'),
        ),
      );

      final result = await export('user-id-7');
      final entry = entries(result).single;

      expect(entry.keys.toSet(), {
        'title',
        'description',
        'status',
        'priority',
        'due',
        'all_day',
        'duration_mins',
        'reminder_mins',
        'category',
        'tags',
        'subtasks',
        'repeat',
        'created_at',
        'completed_at',
      });
      expect(
          (entry['subtasks'] as List).single.keys.toSet(), {'title', 'done'});
      expect((entry['repeat'] as Map).keys.toSet(), {
        'frequency',
        'interval',
        'days_of_week',
        'day_of_month',
        'week_of_month',
        'end_date',
        'end_count',
      });
      expect((result['categories'] as List).single.keys.toSet(),
          {'name', 'colour', 'icon'});

      // Nowhere in the text: not the user, the task, its rule or its category.
      final text = jsonEncode(result);
      expect(text, isNot(contains('user-id-7')));
      expect(text, isNot(contains(task.id)));
      expect(text, isNot(contains(task.recurrenceId!)));
      expect(text, isNot(contains(work.id)));
    });
  });

  group('the file', () {
    test('is indented JSON that reads back as the map', () async {
      await add('u', const TaskFormValues(title: 'Café ☕'));
      final map = await export('u', now: DateTime(2026, 12, 9, 12));

      final file = await writeTasksExport(
        map,
        now: DateTime(2026, 12, 9, 12),
        directory: folder,
      );

      final text = file.readAsStringSync();
      expect(jsonDecode(text), jsonDecode(jsonEncode(map)));
      expect(text, contains('\n  "app": "Taskara"'));
      expect(text, contains('Café ☕'));
      expect(file.parent.path, folder.path);
    });

    test('is named for the local date, with the month and day in two digits',
        () async {
      final map = await export('u');

      final december = await writeTasksExport(map,
          now: DateTime(2026, 12, 9, 23, 59), directory: folder);
      final january = await writeTasksExport(map,
          now: DateTime(2027, 1, 5, 0, 1), directory: folder);

      expect(december.uri.pathSegments.last, 'taskara-tasks-2026-12-09.json');
      expect(january.uri.pathSegments.last, 'taskara-tasks-2027-01-05.json');
      expect(tasksExportFileName(DateTime(2026, 3, 1)),
          'taskara-tasks-2026-03-01.json');
      expect(tasksExportFileName(),
          matches(RegExp(r'^taskara-tasks-\d{4}-\d{2}-\d{2}\.json$')));
    });

    test('replaces an older file of the same name', () async {
      final day = DateTime(2026, 12, 9, 9);
      await writeTasksExport({'old': 'x' * 500}, now: day, directory: folder);

      final file =
          await writeTasksExport({'new': 1}, now: day, directory: folder);

      expect(folder.listSync().length, 1);
      expect(jsonDecode(file.readAsStringSync()), {'new': 1});
    });
  });

  group('the service', () {
    late ExportService service;
    var owner = 'u';

    setUp(() {
      owner = 'u';
      service = ExportService(
        tasks: tasks,
        categories: categories,
        ownerId: () => owner,
      );
      // path_provider's temporary directory, answered with the test folder.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async =>
            call.method == 'getTemporaryDirectory' ? folder.path : null,
      );
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        null,
      );
    });

    test('gives null and writes nothing when the owner has no task', () async {
      await add('someone-else', const TaskFormValues(title: 'Not yours'));

      expect(await service.exportTasks(), isNull);
      expect(folder.listSync(), isEmpty);
    });

    test("writes the owner's tasks to the temporary directory", () async {
      await add('u', const TaskFormValues(title: 'Mine'));
      await add('someone-else', const TaskFormValues(title: 'Not yours'));

      final file = await service.exportTasks();

      expect(file, isNotNull);
      expect(file!.parent.path, folder.path);
      expect(file.uri.pathSegments.last, tasksExportFileName());
      final written = jsonDecode(file.readAsStringSync()) as Map;
      expect([for (final t in written['tasks'] as List) t['title']], ['Mine']);
    });

    test('exports whoever owns the phone when it is asked', () async {
      await add('u', const TaskFormValues(title: 'Account task'));
      await add('guest', const TaskFormValues(title: 'Guest task'));
      owner = 'guest';

      final file = await service.exportTasks();

      final written = jsonDecode(file!.readAsStringSync()) as Map;
      expect([for (final t in written['tasks'] as List) t['title']],
          ['Guest task']);
    });
  });
}
