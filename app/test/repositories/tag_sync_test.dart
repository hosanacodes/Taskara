import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/models/task_form_values.dart';
import 'package:taskara/repositories/recurrence_repository.dart';
import 'package:taskara/repositories/sync_repository.dart';
import 'package:taskara/repositories/task_repository.dart';
import 'package:taskara/services/sync_service.dart';

const daily = RecurrenceSettings(frequency: 'daily');

/// Answers every request with what [reply] returns, as JSON.
class _FakeServer implements HttpClientAdapter {
  Map<String, dynamic> Function() reply = () => const {};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode(reply()),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late AppDatabase db;
  late TaskRepository repo;
  late SyncRepository sync;
  late SyncService service;
  late _FakeServer server;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = TaskRepository(db);
    sync = SyncRepository(db);
    server = _FakeServer();
    service = SyncService(
      dio: Dio(BaseOptions(baseUrl: 'http://server.test'))
        ..httpClientAdapter = server,
      syncRepository: sync,
      db: db,
      prefs: await SharedPreferences.getInstance(),
    );
  });

  tearDown(() => db.close());

  Future<Task> tagged(
    List<String> tagNames, {
    String userId = 'u',
    RecurrenceSettings? repeat,
  }) {
    return repo.createTaskFromForm(
      userId: userId,
      values: TaskFormValues(
        title: 'Pack',
        date: repeat == null
            ? null
            : DateTime.now().add(const Duration(days: 1)),
        tagNames: tagNames,
        repeat: repeat,
      ),
    );
  }

  /// The names of the tags linked to a task, sorted.
  Future<List<String>> linked(String taskId) async =>
      (await db.tagsDao.getTagsForTask(taskId)).map((t) => t.name).toList()
        ..sort();

  /// The names of a user's tag rows, sorted, repeats kept.
  Future<List<String>> tagRows(String userId) async =>
      (await db.tagsDao.getTagsOwnedBy(userId)).map((t) => t.name).toList()
        ..sort();

  /// The "tag_names" of the one item queued for a row.
  Future<Object?> sentTagNames(String entityId) async {
    final item = await (db.select(db.syncQueueTable)
          ..where((q) => q.entityId.equals(entityId)))
        .getSingle();
    return (jsonDecode(item.payload) as Map)['tag_names'];
  }

  Future<void> clearQueue() => db.delete(db.syncQueueTable).go();

  String iso(int ms) =>
      DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toIso8601String();

  /// A time after anything written by the test so far.
  int later() => DateTime.now().millisecondsSinceEpoch + 60000;

  /// A task as the server sends it. Null [tags] leaves the key out.
  Map<String, dynamic> remote(
    String id, {
    required int updatedAt,
    List<String>? tags,
    String title = 'Remote',
  }) {
    return {
      'id': id,
      'user_id': 'u',
      'title': title,
      'status': 'pending',
      'priority': 'medium',
      'is_recurring': false,
      'created_at': iso(1000),
      'updated_at': iso(updatedAt),
      'deleted_at': null,
      if (tags != null)
        'tags': [
          for (final name in tags) {'id': 'server-$name', 'name': name},
        ],
    };
  }

  /// Pulls [tasks] from the server, along with a top-level tag list that
  /// holds a tag no task has.
  Future<void> pull(List<Map<String, dynamic>> tasks) async {
    server.reply = () => {
          'server_time': iso(5000),
          'tasks': tasks,
          'tags': [
            {'id': 'server-unused', 'name': 'unused'},
          ],
        };
    expect(await service.deltaSync('u'), ServiceSyncResult.synced);
  }

  group('queued tag_names', () {
    test('a form create sends the cleaned names', () async {
      final task = await tagged(['#Urgent', ' q4 ', 'urgent']);

      expect(await sentTagNames(task.id), ['q4', 'urgent']);
    });

    test('a form update sends the new names', () async {
      final task = await tagged(['old', 'q4']);
      await clearQueue();

      await repo.updateTaskFromForm(
        taskId: task.id,
        values: const TaskFormValues(title: 'Pack', tagNames: ['#New', 'q4']),
      );

      expect(await sentTagNames(task.id), ['new', 'q4']);
    });

    test('a status change on a tagged task sends its names', () async {
      final task = await tagged(['q4']);
      await clearQueue();

      await repo.updateStatus(task.id, 'ongoing');

      expect(await sentTagNames(task.id), ['q4']);
    });

    test('the next task of a repeat sends the same names', () async {
      final first = await tagged(['urgent', 'q4'], repeat: daily);
      await clearQueue();

      await repo.updateStatus(first.id, 'done');

      final next = await (db.select(db.tasksTable)
            ..where((t) => t.id.isNotValue(first.id)))
          .getSingle();
      expect(await sentTagNames(next.id), ['q4', 'urgent']);
    });

    test('an adopted guest task sends its names', () async {
      final task = await tagged(['q4'], userId: 'guest');

      await sync.adoptGuestData('u');

      expect(await sentTagNames(task.id), ['q4']);
      final items = await db.select(db.syncQueueTable).get();
      expect(items.where((i) => i.entityType == 'tag'), isEmpty);
    });

    test('a task with no tags sends an empty list', () async {
      final task = await repo.createTask(userId: 'u', title: 'Bare');

      expect(await sentTagNames(task.id), isEmpty);
      expect(await sentTagNames(task.id), isNotNull);
    });
  });

  group('server tags', () {
    test('a newer server copy sets exactly its tags, creating each once',
        () async {
      final known = await tagged(['home', 'q4']);
      final other = await tagged([]);

      await pull([
        remote(known.id, updatedAt: later(), tags: ['q4', 'urgent']),
        remote(other.id, updatedAt: later(), tags: ['urgent']),
        remote('new-here', updatedAt: later(), tags: ['urgent']),
      ]);

      expect(await linked(known.id), ['q4', 'urgent']);
      expect(await linked(other.id), ['urgent']);
      expect(await linked('new-here'), ['urgent']);
      // 'home' stays as a row; the top-level list adds nothing.
      expect(await tagRows('u'), ['home', 'q4', 'urgent']);
    });

    test('a server copy without the tags key leaves the links alone', () async {
      final task = await tagged(['home']);

      await pull([remote(task.id, updatedAt: later())]);

      expect((await db.tasksDao.getTaskById(task.id))!.title, 'Remote');
      expect(await linked(task.id), ['home']);
    });

    test('a server copy older than the local one leaves the links alone',
        () async {
      final task = await tagged(['home']);

      await pull([
        remote(task.id, updatedAt: 1000, tags: ['q4']),
      ]);

      expect((await db.tasksDao.getTaskById(task.id))!.title, 'Pack');
      expect(await linked(task.id), ['home']);
      expect(await tagRows('u'), ['home']);
    });

    test('the newer copy a push returns sets its tags', () async {
      final task = await tagged(['home']);
      server.reply = () => {
            'results': [
              {
                'status': 'ok',
                'server_newer': true,
                'data': remote(task.id, updatedAt: later(), tags: ['q4']),
              },
            ],
          };

      expect(await service.processQueue('u'), ServiceSyncResult.synced);

      expect(await linked(task.id), ['q4']);
    });
  });

  test('adoption merges a guest tag into the account tag of the same name',
      () async {
    // Saved uncleaned, so only the cleaned names match.
    await db.tagsDao.insertTag(const TagsTableCompanion(
      id: Value('account-urgent'),
      userId: Value('u'),
      name: Value('#Urgent'),
    ));
    final one = await tagged(['urgent', 'home'], userId: 'guest');
    final both = await tagged(['urgent'], userId: 'guest');
    final guestUrgent = (await db.tagsDao.getTagsForTask(both.id)).single.id;
    // Already linked to the account's tag too: that link must not double.
    await db.tasksDao
        .setTagsForTask(both.id, [guestUrgent, 'account-urgent']);

    await sync.adoptGuestData('u');

    expect(await db.tagsDao.getTagById(guestUrgent), isNull);
    expect(await tagRows('guest'), isEmpty);
    expect(await tagRows('u'), ['#Urgent', 'home']);
    expect(await linked(one.id), ['#Urgent', 'home']);
    expect(await linked(both.id), ['#Urgent']);
    expect(await sentTagNames(one.id), ['home', 'urgent']);
    expect(await sentTagNames(both.id), ['urgent']);
  });
}
