import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/models/task_form_values.dart';
import 'package:taskara/repositories/sync_repository.dart';
import 'package:taskara/repositories/task_repository.dart';
import 'package:taskara/services/sync_service.dart';

/// Answers every request with what [reply] returns, as JSON, and keeps what it
/// was sent.
class _FakeServer implements HttpClientAdapter {
  Map<String, dynamic> Function() reply = () => const {};
  final List<Map<String, dynamic>> bodies = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final data = options.data;
    if (data is Map<String, dynamic>) bodies.add(data);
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
  TestWidgetsFlutterBinding.ensureInitialized();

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

  Future<Task> create({
    int? reminderMins,
    String userId = 'u',
    String title = 'Pack',
  }) {
    return repo.createTaskFromForm(
      userId: userId,
      values: TaskFormValues(
        title: title,
        date: DateTime.now().add(const Duration(days: 1)),
        reminderMins: reminderMins,
      ),
    );
  }

  /// The one item queued for a row, decoded.
  Future<Map<String, dynamic>> queuedPayload(String entityId) async {
    final item = await (db.select(db.syncQueueTable)
          ..where((q) => q.entityId.equals(entityId)))
        .getSingle();
    return jsonDecode(item.payload) as Map<String, dynamic>;
  }

  Future<int?> stored(String id) async =>
      (await db.tasksDao.getTaskById(id))!.reminderMins;

  String iso(int ms) =>
      DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toIso8601String();

  /// A time after anything written by the test so far.
  int later() => DateTime.now().millisecondsSinceEpoch + 60000;

  /// A task as the server sends it. [reminder] is left out of the copy when it
  /// is [_absent].
  Map<String, dynamic> remote(
    String id, {
    required int updatedAt,
    Object? reminder = _absent,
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
      if (!identical(reminder, _absent)) 'reminder_mins': reminder,
    };
  }

  Future<void> pull(List<Map<String, dynamic>> tasks) async {
    server.reply = () => {'server_time': iso(5000), 'tasks': tasks};
    expect(await service.deltaSync('u'), ServiceSyncResult.synced);
  }

  group('queued payload', () {
    test('a create carries reminder_mins', () async {
      final task = await create(reminderMins: 60);

      final payload = await queuedPayload(task.id);
      expect(payload['reminder_mins'], 60);
    });

    test('a task with none carries reminder_mins as a null', () async {
      final task = await create();

      final payload = await queuedPayload(task.id);
      expect(payload.containsKey('reminder_mins'), isTrue);
      expect(payload['reminder_mins'], isNull);
    });

    test('a task made the old way carries the key too', () async {
      final task = await repo.createTask(userId: 'u', title: 'Old way');

      final payload = await queuedPayload(task.id);
      expect(payload.containsKey('reminder_mins'), isTrue);
      expect(payload['reminder_mins'], isNull);
    });

    test('the push sends it to the server', () async {
      final task = await create(reminderMins: 1440);
      server.reply = () => {
            'results': [
              {'status': 'ok'},
            ],
          };

      expect(await service.processQueue('u'), ServiceSyncResult.synced);

      final change = (server.bodies.single['changes'] as List).single as Map;
      expect(change['entity_id'], task.id);
      expect((change['payload'] as Map)['reminder_mins'], 1440);
    });

    test('an adopted guest task carries it', () async {
      final task = await create(reminderMins: 30, userId: 'guest');

      await sync.adoptGuestData('u');

      final payload = await queuedPayload(task.id);
      expect(payload['reminder_mins'], 30);
      expect(await stored(task.id), 30);
    });
  });

  group('server copy', () {
    test('a newer copy writes it, on a task known here and a new one',
        () async {
      final known = await create(reminderMins: 15);

      await pull([
        remote(known.id, updatedAt: later(), reminder: 120),
        remote('new-here', updatedAt: later(), reminder: 1440),
      ]);

      expect(await stored(known.id), 120);
      expect(await stored('new-here'), 1440);
    });

    test('a newer copy with a null clears it', () async {
      final known = await create(reminderMins: 15);

      await pull([remote(known.id, updatedAt: later(), reminder: null)]);

      expect((await db.tasksDao.getTaskById(known.id))!.title, 'Remote');
      expect(await stored(known.id), isNull);
    });

    test('a copy older than the local one leaves it alone', () async {
      final known = await create(reminderMins: 15);

      await pull([remote(known.id, updatedAt: 1000, reminder: 120)]);

      expect(await stored(known.id), 15);
    });

    test('an invalid value writes null', () async {
      var n = 0;
      for (final bad in <Object?>[0, -15, 10081, 1.5, '60', true, 1e9]) {
        final known = await create(reminderMins: 15, title: 'Bad ${n++}');

        await pull([remote(known.id, updatedAt: later(), reminder: bad)]);
        expect(await stored(known.id), isNull, reason: '$bad');

        await pull([remote('fresh-$n', updatedAt: later(), reminder: bad)]);
        expect(await stored('fresh-$n'), isNull, reason: '$bad');
      }
    });

    test('the limits, 1 and 10080, are valid', () async {
      await pull([
        remote('low', updatedAt: later(), reminder: 1),
        remote('high', updatedAt: later(), reminder: 10080),
      ]);

      expect(await stored('low'), 1);
      expect(await stored('high'), 10080);
    });

    test('the newer copy a push returns writes it', () async {
      final task = await create(reminderMins: 15);
      server.reply = () => {
            'results': [
              {
                'status': 'ok',
                'server_newer': true,
                'data': remote(task.id, updatedAt: later(), reminder: 2880),
              },
            ],
          };

      expect(await service.processQueue('u'), ServiceSyncResult.synced);

      expect(await stored(task.id), 2880);
    });

    test('the newer copy a push returns, with a bad value, writes null',
        () async {
      final task = await create(reminderMins: 15);
      server.reply = () => {
            'results': [
              {
                'status': 'ok',
                'server_newer': true,
                'data': remote(task.id, updatedAt: later(), reminder: 99999),
              },
            ],
          };

      expect(await service.processQueue('u'), ServiceSyncResult.synced);

      expect(await stored(task.id), isNull);
    });
  });

  test('an upgrade from version 3 keeps tasks and adds the column', () async {
    final old = NativeDatabase.memory(setup: (raw) {
      raw.execute('PRAGMA user_version = 3');
      raw.execute('CREATE TABLE tasks (id TEXT NOT NULL PRIMARY KEY, '
          'user_id TEXT NOT NULL, title TEXT NOT NULL, description TEXT, '
          "status TEXT NOT NULL DEFAULT 'pending', "
          "priority TEXT NOT NULL DEFAULT 'medium', start_at INTEGER, "
          'due_at INTEGER, duration_mins INTEGER, category_id TEXT, '
          'recurrence_id TEXT, is_recurring INTEGER NOT NULL DEFAULT 0, '
          'completed_at INTEGER, created_at INTEGER NOT NULL, '
          'updated_at INTEGER NOT NULL, deleted_at INTEGER, synced_at INTEGER)');
      raw.execute("INSERT INTO tasks (id, user_id, title, description, "
          "status, priority, due_at, duration_mins, category_id, "
          "is_recurring, completed_at, created_at, updated_at, synced_at) "
          "VALUES ('t1', 'u', 'Pack', 'Two bags', 'ongoing', 'high', 5000, "
          "45, 'c', 1, 7000, 1, 2, 3)");
      raw.execute("INSERT INTO tasks (id, user_id, title, created_at, "
          "updated_at) VALUES ('t2', 'u', 'Bare', 1, 1)");
    });
    final upgraded = AppDatabase.forTesting(old);
    addTearDown(upgraded.close);

    final first = (await upgraded.tasksDao.getTaskById('t1'))!;
    final second = (await upgraded.tasksDao.getTaskById('t2'))!;

    expect(first.title, 'Pack');
    expect(first.description, 'Two bags');
    expect(first.status, 'ongoing');
    expect(first.priority, 'high');
    expect(first.dueAt, 5000);
    expect(first.durationMins, 45);
    expect(first.categoryId, 'c');
    expect(first.isRecurring, isTrue);
    expect(first.completedAt, 7000);
    expect(first.createdAt, 1);
    expect(first.updatedAt, 2);
    expect(first.syncedAt, 3);
    expect(first.reminderMins, isNull);
    expect(second.title, 'Bare');
    expect(second.reminderMins, isNull);

    // The new column takes a value.
    await (upgraded.update(upgraded.tasksTable)
          ..where((t) => t.id.equals('t1')))
        .write(const TasksTableCompanion(reminderMins: Value(60)));
    expect((await upgraded.tasksDao.getTaskById('t1'))!.reminderMins, 60);
  });

  group('onTasksChanged', () {
    late int changed;
    late SyncService hooked;

    setUp(() async {
      // A full run asks the platform whether the device is online.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity'),
        (call) async => ['wifi'],
      );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
          const MethodChannel('dev.fluttercommunity.plus/connectivity'),
          null,
        );
      });

      changed = 0;
      hooked = SyncService(
        dio: Dio(BaseOptions(baseUrl: 'http://server.test'))
          ..httpClientAdapter = server,
        syncRepository: sync,
        db: db,
        prefs: await SharedPreferences.getInstance(),
        onTasksChanged: () async => changed++,
      );
    });

    test('is called once when the pull writes a task', () async {
      server.reply = () => {
            'server_time': iso(5000),
            'tasks': [
              remote('r1', updatedAt: 4000),
              remote('r2', updatedAt: 4000),
            ],
          };

      expect(await hooked.sync('u'), ServiceSyncResult.synced);

      expect(changed, 1);
    });

    test('is not called when nothing changed a task', () async {
      server.reply = () => {'server_time': iso(5000), 'tasks': []};

      expect(await hooked.sync('u'), ServiceSyncResult.synced);

      expect(changed, 0);
    });

    test('is not called for a copy older than the one on the device',
        () async {
      final local = await create(reminderMins: 15);
      final row = (await db.tasksDao.getTaskById(local.id))!;
      server.reply = () => {
            'server_time': iso(5000),
            'tasks': [remote(local.id, updatedAt: row.updatedAt - 1000)],
            'results': [
              for (var i = 0; i < 5; i++) {'status': 'ok'},
            ],
          };

      expect(await hooked.sync('u'), ServiceSyncResult.synced);

      expect(changed, 0);
    });

    test('is called when the pull deletes a task', () async {
      final local = await create(reminderMins: 15);
      final deleted = remote(local.id, updatedAt: later())
        ..['deleted_at'] = iso(later());
      server.reply = () => {
            'server_time': iso(5000),
            'tasks': [deleted],
            'results': [
              for (var i = 0; i < 5; i++) {'status': 'ok'},
            ],
          };

      expect(await hooked.sync('u'), ServiceSyncResult.synced);

      expect(changed, 1);
      expect((await db.tasksDao.getTaskById(local.id))!.deletedAt, isNotNull);
    });

    test('is called when a push answer overwrites a local task', () async {
      final local = await create(reminderMins: 15);
      server.reply = () => {
            'server_time': iso(5000),
            'tasks': [],
            'results': [
              {
                'status': 'ok',
                'server_newer': true,
                'data': remote(local.id,
                    updatedAt: later(), reminder: 120, title: 'Server'),
              },
            ],
          };

      expect(await hooked.sync('u'), ServiceSyncResult.synced);

      expect(changed, 1);
      expect(await stored(local.id), 120);
    });

    test('is called when guest tasks are adopted', () async {
      await create(reminderMins: 15, userId: 'guest');
      server.reply = () => {
            'server_time': iso(5000),
            'tasks': [],
            'results': [
              for (var i = 0; i < 5; i++) {'status': 'ok'},
            ],
          };

      expect(await hooked.sync('u'), ServiceSyncResult.synced);

      expect(changed, 1);
    });

    test('an error from it does not change the result of the run', () async {
      final failing = SyncService(
        dio: Dio(BaseOptions(baseUrl: 'http://server.test'))
          ..httpClientAdapter = server,
        syncRepository: sync,
        db: db,
        prefs: await SharedPreferences.getInstance(),
        onTasksChanged: () async => throw StateError('no alarm'),
      );
      server.reply = () => {
            'server_time': iso(5000),
            'tasks': [remote('r1', updatedAt: 4000)],
          };

      expect(await failing.sync('u'), ServiceSyncResult.synced);
    });
  });
}

/// Marks a server copy that has no reminder_mins key at all.
const Object _absent = Object();
