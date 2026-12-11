import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/repositories/category_repository.dart';
import 'package:taskara/repositories/sync_repository.dart';
import 'package:taskara/repositories/task_repository.dart';
import 'package:taskara/services/sync_service.dart';

/// Answers each push with what [onPush] returns, and keeps the changes sent.
class _Server implements HttpClientAdapter {
  Future<List<Map<String, dynamic>>> Function() onPush = () async => [];

  /// The server gets the push and the reply never arrives.
  bool loseReply = false;

  final pushes = <List<dynamic>>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    pushes.add((options.data as Map)['changes'] as List);
    if (loseReply) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'reply lost',
      );
    }
    return ResponseBody.fromString(
      jsonEncode({'results': await onPush()}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

typedef _Row = ({String title, int updatedAt, int? deletedAt});

/// One kind of record a push can get a server copy of.
class _Kind {
  const _Kind(
    this.name, {
    required this.create,
    required this.edit,
    required this.read,
    required this.copy,
  });

  final String name;

  /// Makes a record named [title], queued as one change; returns its id.
  final Future<String> Function(String title) create;

  /// Renames it, which queues another change.
  final Future<void> Function(String id, String title) edit;

  final Future<_Row> Function(String id) read;

  /// The record as the server sends it.
  final Map<String, dynamic> Function(
    String id, {
    required String title,
    required int updatedAt,
    int? deletedAt,
  }) copy;
}

String _iso(int ms) =>
    DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toIso8601String();

Map<String, dynamic> _serverNewer(Map<String, dynamic> copy) =>
    {'status': 'ok', 'server_newer': true, 'data': copy};

Future<void> _tick() => Future<void>.delayed(const Duration(milliseconds: 2));

void main() {
  late AppDatabase db;
  late TaskRepository tasks;
  late CategoryRepository categories;
  late SyncService service;
  late _Server server;

  /// The task each sub-task made by the test belongs to.
  final parentOf = <String, String>{};

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    parentOf.clear();
    db = AppDatabase.forTesting(NativeDatabase.memory());
    tasks = TaskRepository(db);
    categories = CategoryRepository(db);
    server = _Server();
    service = SyncService(
      dio: Dio(BaseOptions(baseUrl: 'http://server.test'))
        ..httpClientAdapter = server,
      syncRepository: SyncRepository(db),
      db: db,
      prefs: await SharedPreferences.getInstance(),
    );
  });

  tearDown(() => db.close());

  Future<List<SyncQueueRow>> queue() => db.select(db.syncQueueTable).get();

  final kinds = [
    _Kind(
      'task',
      create: (title) async =>
          (await tasks.createTask(userId: 'u', title: title)).id,
      edit: (id, title) async {
        final task = (await tasks.findTask(id))!;
        await tasks.updateTask(task.copyWith(title: title));
      },
      read: (id) async {
        final row = (await db.tasksDao.getTaskById(id))!;
        return (
          title: row.title,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
        );
      },
      copy: (id, {required title, required updatedAt, deletedAt}) => {
        'id': id,
        'user_id': 'u',
        'title': title,
        'status': 'pending',
        'priority': 'medium',
        'is_recurring': false,
        'created_at': _iso(1000),
        'updated_at': _iso(updatedAt),
        'deleted_at': deletedAt == null ? null : _iso(deletedAt),
      },
    ),
    _Kind(
      'category',
      create: (title) async => (await categories.createCategory(
        userId: 'u',
        name: title,
        colour: '#112233',
      ))
          .id,
      edit: (id, title) async {
        final category = (await categories.getCategoryById(id))!;
        await categories.updateCategory(category.copyWith(name: title));
      },
      read: (id) async {
        final row =
            (await db.categoriesDao.getCategoryByIdIncludingDeleted(id))!;
        return (
          title: row.name,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
        );
      },
      copy: (id, {required title, required updatedAt, deletedAt}) => {
        'id': id,
        'user_id': 'u',
        'name': title,
        'colour': '#112233',
        'created_at': _iso(1000),
        'updated_at': _iso(updatedAt),
        'deleted_at': deletedAt == null ? null : _iso(deletedAt),
      },
    ),
    _Kind(
      'sub-task',
      create: (title) async {
        final parent = await tasks.createTask(userId: 'u', title: 'Parent');
        // Only the sub-task is to be waiting.
        await db.delete(db.syncQueueTable).go();
        final subtask = (await tasks.addSubtask(parent.id, title))!;
        parentOf[subtask.id] = parent.id;
        return subtask.id;
      },
      edit: (id, title) => tasks.renameSubtask(id, title),
      read: (id) async {
        final row = (await db.subtasksDao.getSubtaskById(id))!;
        return (
          title: row.title,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
        );
      },
      copy: (id, {required title, required updatedAt, deletedAt}) => {
        'id': id,
        'task_id': parentOf[id],
        'title': title,
        'is_done': false,
        'position': 0,
        'created_at': _iso(1000),
        'updated_at': _iso(updatedAt),
        'deleted_at': deletedAt == null ? null : _iso(deletedAt),
      },
    ),
  ];

  for (final kind in kinds) {
    group('a server_newer copy of a ${kind.name}', () {
      /// Pushes the one queued change and gets back the server's copy, updated
      /// [after] milliseconds later than the local row.
      Future<_Row> pushAndGet({required int after, bool deleted = false}) async {
        final id = await kind.create('Mine');
        final updatedAt = (await kind.read(id)).updatedAt + after;
        server.onPush = () async => [
              _serverNewer(kind.copy(
                id,
                title: 'Server',
                updatedAt: updatedAt,
                deletedAt: deleted ? updatedAt : null,
              )),
            ];

        expect(await service.processQueue('u'), ServiceSyncResult.synced);

        expect(await queue(), isEmpty, reason: 'the change is done with');
        return kind.read(id);
      }

      test('as old as the local row is ignored', () async {
        expect((await pushAndGet(after: 0)).title, 'Mine');
      });

      test('older than the local row is ignored', () async {
        expect((await pushAndGet(after: -1000)).title, 'Mine');
      });

      test('strictly newer replaces it', () async {
        expect((await pushAndGet(after: 1)).title, 'Server');
      });

      test('that is deleted applies, however old', () async {
        final row = await pushAndGet(after: -1000, deleted: true);

        expect(row.deletedAt, isNotNull);
      });

      test('after a lost reply keeps the newer change made since', () async {
        final id = await kind.create('A');
        final a = await kind.read(id);

        // The server stores A, but the reply never arrives.
        server.loseReply = true;
        expect(await service.processQueue('u'), ServiceSyncResult.unreachable);
        expect((await queue()).single.attempts, 0);

        await _tick();
        await kind.edit(id, 'B');
        server.loseReply = false;
        server.onPush = () async => [
              _serverNewer(kind.copy(id, title: 'A', updatedAt: a.updatedAt)),
              {'status': 'ok'},
            ];

        expect(await service.processQueue('u'), ServiceSyncResult.synced);

        expect(server.pushes.last, hasLength(2));
        expect((await kind.read(id)).title, 'B');
        expect(await queue(), isEmpty);
      });

      test('keeps a change saved while the resend was on its way', () async {
        final id = await kind.create('A');
        final a = await kind.read(id);
        server.loseReply = true;
        await service.processQueue('u');
        server.loseReply = false;
        server.onPush = () async {
          await _tick();
          await kind.edit(id, 'B');
          return [
            _serverNewer(kind.copy(id, title: 'A', updatedAt: a.updatedAt)),
          ];
        };

        expect(await service.processQueue('u'), ServiceSyncResult.synced);

        expect((await kind.read(id)).title, 'B');
        // B is still to be sent.
        final left = (await queue()).single;
        expect(left.operation, 'update');
        expect(left.entityId, id);
      });
    });
  }
}
