import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/models/sync_queue_item.dart';
import 'package:taskara/repositories/sync_repository.dart';
import 'package:taskara/repositories/task_repository.dart';
import 'package:taskara/services/sync_service.dart';

/// An empty pull, and for each pushed change what [answer] says.
class _Server implements HttpClientAdapter {
  Map<String, dynamic> Function(Map<String, dynamic> change) answer =
      (change) => {'status': 'ok'};

  /// Every change pushed so far.
  final sent = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final Object reply;
    if (options.path == '/sync/delta') {
      reply = {
        'server_time': DateTime.utc(2026).toIso8601String(),
        'tasks': [],
      };
    } else {
      final changes = [
        for (final c in (options.data as Map)['changes'] as List)
          c as Map<String, dynamic>,
      ];
      sent.addAll(changes);
      reply = {
        'results': [for (final c in changes) answer(c)],
      };
    }
    return ResponseBody.fromString(jsonEncode(reply), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

const _refuse = {'status': 'error', 'error': 'Unknown category'};

Future<void> _tick() => Future<void>.delayed(const Duration(milliseconds: 2));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const check = MethodChannel('dev.fluttercommunity.plus/connectivity');
  const reports =
      EventChannel('dev.fluttercommunity.plus/connectivity_status');

  late AppDatabase db;
  late TaskRepository tasks;
  late SyncRepository sync;
  late SyncService service;
  late _Server server;

  setUp(() async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(check, (call) async => ['wifi']);
    messenger.setMockStreamHandler(
      reports,
      MockStreamHandler.inline(onListen: (_, __) {}),
    );
    addTearDown(() {
      messenger.setMockMethodCallHandler(check, null);
      messenger.setMockStreamHandler(reports, null);
    });

    SharedPreferences.setMockInitialValues({'subtask_backfill_done_u': true});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    tasks = TaskRepository(db);
    sync = SyncRepository(db);
    server = _Server();
    service = SyncService(
      dio: Dio(BaseOptions(baseUrl: 'http://server.test'))
        ..httpClientAdapter = server,
      syncRepository: sync,
      db: db,
      prefs: await SharedPreferences.getInstance(),
    );
  });

  tearDown(() async {
    service.dispose();
    await db.close();
  });

  Future<List<SyncQueueRow>> queue() => (db.select(db.syncQueueTable)
        ..orderBy([(q) => OrderingTerm.asc(q.createdAt)]))
      .get();

  /// Marks the queued item [id] as refused [times] times.
  Future<void> refused(String id, int times) =>
      (db.update(db.syncQueueTable)..where((q) => q.id.equals(id)))
          .write(SyncQueueTableCompanion(attempts: Value(times)));

  /// Queues an item by hand, for the cases the app's own writes cannot make.
  Future<void> queueItem(
    String id, {
    required String entityId,
    required int createdAt,
    String entityType = 'task',
    String operation = 'update',
    int attempts = 0,
  }) =>
      db.into(db.syncQueueTable).insert(SyncQueueTableCompanion(
            id: Value(id),
            entityType: Value(entityType),
            entityId: Value(entityId),
            operation: Value(operation),
            payload: const Value('{}'),
            createdAt: Value(createdAt),
            attempts: Value(attempts),
          ));

  Future<SyncQueueItem> item(String id) async =>
      (await sync.getPendingItems()).singleWhere((i) => i.id == id);

  group('a refused change', () {
    setUp(() => server.answer = (_) => _refuse);

    test('does not fail the run, and counts one attempt', () async {
      await tasks.createTask(userId: 'u', title: 'Pack');

      expect(await service.sync('u'), ServiceSyncResult.synced);

      var left = (await queue()).single;
      expect(left.attempts, 1);
      expect(left.lastError, 'Unknown category');

      expect(await service.sync('u'), ServiceSyncResult.synced);

      left = (await queue()).single;
      expect(left.attempts, 2);
    });

    test('is sent while it has been refused fewer than five times', () async {
      await tasks.createTask(userId: 'u', title: 'Pack');
      await refused((await queue()).single.id, 4);

      await service.sync('u');

      expect(server.sent, hasLength(1));
      expect((await queue()).single.attempts, 5);
    });

    for (final times in [5, 9]) {
      test('refused $times times is left out of a normal run', () async {
        await tasks.createTask(userId: 'u', title: 'Pack');
        await refused((await queue()).single.id, times);

        expect(await service.sync('u'), ServiceSyncResult.synced);

        expect(server.sent, isEmpty);
        expect((await queue()).single.attempts, times);
      });
    }

    test('refused five times is sent by the run initialise() starts',
        () async {
      await tasks.createTask(userId: 'u', title: 'Pack');
      await refused((await queue()).single.id, 5);

      expect(await service.initialise('u'), ServiceSyncResult.synced);

      expect(server.sent, hasLength(1));
      expect((await queue()).single.attempts, 6);

      // The runs after that one leave it out again.
      await service.sync('u');
      expect(server.sent, hasLength(1));
    });
  });

  group('an accepted delete', () {
    test('removes what was queued before it for the record', () async {
      final task = await tasks.createTask(userId: 'u', title: 'Pack');
      final create = (await queue()).single.id;
      await refused(create, 5);
      await queueItem('refused-update',
          entityId: task.id, createdAt: 1, attempts: 1);
      await _tick();
      await tasks.deleteTask(task.id);
      server.answer = (c) => c['operation'] == 'delete' ? {'status': 'ok'} : _refuse;

      await service.sync('u');

      expect(await queue(), isEmpty);
    });

    test('of a task removes what was queued for its sub-tasks', () async {
      final task = await tasks.createTask(userId: 'u', title: 'Pack');
      final other = await tasks.createTask(userId: 'u', title: 'Other');
      await tasks.addSubtask(task.id, 'Passport');
      await tasks.addSubtask(other.id, 'Tickets');
      // Parked, so that only the delete can take them out.
      for (final row in await queue()) {
        if (row.entityType == 'subtask') await refused(row.id, 5);
      }
      await _tick();
      await tasks.deleteTask(task.id);
      server.answer = (c) => c['entity_id'] == task.id ? {'status': 'ok'} : _refuse;

      await service.sync('u');

      // What is left belongs to the other task: its create and its sub-task.
      final left = await queue();
      expect(left.map((r) => r.entityType), ['task', 'subtask']);
      expect(left.first.entityId, other.id);
      final subtask =
          await db.subtasksDao.getSubtaskById(left.last.entityId);
      expect(subtask!.taskId, other.id);
    });

    test('keeps what was queued after it', () async {
      await queueItem('delete',
          entityId: 't', createdAt: 100, operation: 'delete');
      await queueItem('later', entityId: 't', createdAt: 101, attempts: 5);

      await sync.removeAcceptedDelete(await item('delete'));

      expect((await queue()).map((r) => r.id), ['later']);
    });
  });

  group('an accepted create or update', () {
    for (final operation in ['create', 'update']) {
      test('$operation removes the older refused changes of the record',
          () async {
        final task = await tasks.createTask(userId: 'u', title: 'Pack');
        await db.delete(db.syncQueueTable).go();
        await queueItem('parked', entityId: task.id, createdAt: 1, attempts: 5);
        await queueItem('once', entityId: task.id, createdAt: 2, attempts: 1);
        await queueItem('new',
            entityId: task.id, createdAt: 3, operation: operation);
        // 'parked' is not sent; 'once' is refused again; 'new' is accepted.
        var answered = 0;
        server.answer = (_) => ++answered == 1 ? _refuse : {'status': 'ok'};

        await service.sync('u');

        expect(server.sent, hasLength(2));
        expect(await queue(), isEmpty);
      });
    }

    test('keeps the rest of the queue', () async {
      await queueItem('never-refused', entityId: 't', createdAt: 1);
      await queueItem('refused', entityId: 't', createdAt: 2, attempts: 1);
      await queueItem('accepted', entityId: 't', createdAt: 3);
      await queueItem('refused-later',
          entityId: 't', createdAt: 4, attempts: 1);
      await queueItem('other-record',
          entityId: 'x', createdAt: 1, attempts: 1);
      await queueItem('other-type',
          entityId: 't', entityType: 'category', createdAt: 1, attempts: 1);

      await sync.removeAcceptedChange(await item('accepted'));

      expect(
        (await queue()).map((r) => r.id),
        unorderedEquals(
            ['never-refused', 'refused-later', 'other-record', 'other-type']),
      );
    });
  });
}
