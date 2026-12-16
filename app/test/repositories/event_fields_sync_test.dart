import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/models/task_form_values.dart';
import 'package:taskara/repositories/sync_repository.dart';
import 'package:taskara/repositories/task_repository.dart';
import 'package:taskara/services/sync_service.dart';

/// Answers every request with [reply], as JSON.
class _FakeServer implements HttpClientAdapter {
  Map<String, dynamic> reply = const {};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode(reply),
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
  late SyncService service;
  late _FakeServer server;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = TaskRepository(db);
    server = _FakeServer();
    service = SyncService(
      dio: Dio(BaseOptions(baseUrl: 'http://server.test'))
        ..httpClientAdapter = server,
      syncRepository: SyncRepository(db),
      db: db,
      prefs: await SharedPreferences.getInstance(),
    );
  });

  tearDown(() => db.close());

  final due = DateTime(2027, 3, 5, 9);
  final end = DateTime(2027, 3, 5, 10, 30);

  String iso(DateTime time) => time.toUtc().toIso8601String();

  /// An event on the device, last changed long ago, with nothing queued.
  Future<void> insertEvent(String id) {
    return db.tasksDao.insertTask(TasksTableCompanion(
      id: Value(id),
      userId: const Value('u'),
      title: const Value('Book fair'),
      kind: const Value('event'),
      dueAt: Value(due.millisecondsSinceEpoch),
      endAt: Value(end.millisecondsSinceEpoch),
      isAllDay: const Value(true),
      location: const Value('Library'),
      createdAt: const Value(1000),
      updatedAt: const Value(1000),
    ));
  }

  /// Pulls one task as the server sends it, with [eventFields] added.
  Future<void> pull(
    String id, [
    Map<String, dynamic> eventFields = const {},
  ]) async {
    server.reply = {
      'server_time': iso(DateTime(2027, 3, 2)),
      'tasks': [
        {
          'id': id,
          'user_id': 'u',
          'title': 'Remote',
          'status': 'pending',
          'priority': 'medium',
          'due_at': iso(due),
          'is_recurring': false,
          'created_at': iso(DateTime(2027, 3, 1)),
          'updated_at': iso(DateTime(2027, 3, 1)),
          'deleted_at': null,
          ...eventFields,
        },
      ],
    };
    expect(await service.deltaSync('u'), ServiceSyncResult.synced);
  }

  Future<TaskRow> stored(String id) async =>
      (await db.tasksDao.getTaskById(id))!;

  void expectEventFields(TaskRow row) {
    expect(row.kind, 'event');
    expect(row.endAt, end.millisecondsSinceEpoch);
    expect(row.isAllDay, isTrue);
    expect(row.location, 'Library');
  }

  /// The one item queued for a row, decoded.
  Future<Map<String, dynamic>> queuedPayload(String entityId) async {
    final item = await (db.select(db.syncQueueTable)
          ..where((q) => q.entityId.equals(entityId)))
        .getSingle();
    return jsonDecode(item.payload) as Map<String, dynamic>;
  }

  test('a pulled event is stored with its four fields', () async {
    await pull('e', {
      'kind': 'event',
      'end_at': iso(end),
      'is_all_day': true,
      'location': 'Library',
    });

    expectEventFields(await stored('e'));
  });

  test('a pulled task without the four keys leaves a local event alone',
      () async {
    await insertEvent('e');

    await pull('e');

    final row = await stored('e');
    expect(row.title, 'Remote');
    expectEventFields(row);
  });

  test('a new pulled task without the four keys is a plain task', () async {
    await pull('t');

    final row = await stored('t');
    expect(row.kind, 'task');
    expect(row.endAt, isNull);
    expect(row.isAllDay, isFalse);
    expect(row.location, isNull);
  });

  test('a pulled null clears the end and the location', () async {
    await insertEvent('e');

    await pull('e', {'end_at': null, 'location': null});

    final row = await stored('e');
    expect(row.endAt, isNull);
    expect(row.location, isNull);
    expect(row.kind, 'event');
    expect(row.isAllDay, isTrue);
  });

  test('an edit from the form keeps the four fields and queues them',
      () async {
    await insertEvent('e');

    await repo.updateTaskFromForm(
      taskId: 'e',
      values: TaskFormValues(
        title: 'Renamed',
        date: DateTime(2027, 3, 5),
        startMinutes: 9 * 60,
      ),
    );

    final row = await stored('e');
    expect(row.title, 'Renamed');
    expectEventFields(row);
    final payload = await queuedPayload('e');
    expect(payload['kind'], 'event');
    expect(payload['end_at'], iso(end));
    expect(payload['is_all_day'], isTrue);
    expect(payload['location'], 'Library');
  });

  test('a task created from the form is queued as a task', () async {
    final task = await repo.createTaskFromForm(
      userId: 'u',
      values: const TaskFormValues(title: 'Pack'),
    );

    expect((await queuedPayload(task.id))['kind'], 'task');
  });
}
