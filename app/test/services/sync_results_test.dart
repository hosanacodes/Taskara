import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/repositories/sync_repository.dart';
import 'package:taskara/repositories/task_repository.dart';
import 'package:taskara/services/sync_service.dart';

/// How one request is answered: a status code, or a failure with no reply.
typedef _Answer = Object;

class _Server implements HttpClientAdapter {
  _Answer pull = 200;
  _Answer push = 200;

  var pulls = 0;
  var pushes = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final isPull = options.path == '/sync/delta';
    isPull ? pulls++ : pushes++;
    final answer = isPull ? pull : push;
    if (answer is DioExceptionType) {
      throw DioException(requestOptions: options, type: answer);
    }
    final body = isPull
        ? {'server_time': DateTime.utc(2026).toIso8601String(), 'tasks': []}
        : {
            'results': [
              {'status': 'ok'},
            ],
          };
    return ResponseBody.fromString(jsonEncode(body), answer as int, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

const _noReply = [
  DioExceptionType.connectionError,
  DioExceptionType.connectionTimeout,
  DioExceptionType.sendTimeout,
  DioExceptionType.receiveTimeout,
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const check = MethodChannel('dev.fluttercommunity.plus/connectivity');

  late AppDatabase db;
  late SyncRepository sync;
  late SyncService service;
  late _Server server;
  late List<String> network;

  setUp(() async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    network = ['wifi'];
    messenger.setMockMethodCallHandler(check, (call) async => network);
    addTearDown(() => messenger.setMockMethodCallHandler(check, null));

    SharedPreferences.setMockInitialValues({'subtask_backfill_done_u': true});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    sync = SyncRepository(db);
    server = _Server();
    service = SyncService(
      dio: Dio(BaseOptions(baseUrl: 'http://server.test'))
        ..httpClientAdapter = server,
      syncRepository: sync,
      db: db,
      prefs: await SharedPreferences.getInstance(),
    );
    await TaskRepository(db).createTask(userId: 'u', title: 'Pack');
  });

  tearDown(() => db.close());

  /// The one change, still queued and not counted as refused.
  Future<void> expectStillWaiting() async {
    expect((await sync.getPendingItems()).single.attempts, 0);
  }

  test('a run with both replies is synced', () async {
    expect(await service.sync('u'), ServiceSyncResult.synced);
    expect(await sync.getPendingItems(), isEmpty);
  });

  test('no network when the run starts is offline, and sends nothing',
      () async {
    network = ['none'];

    expect(await service.sync('u'), ServiceSyncResult.offline);

    expect(server.pulls, 0);
    expect(server.pushes, 0);
    await expectStillWaiting();
  });

  group('the pull', () {
    for (final type in _noReply) {
      test('with no reply (${type.name}) is unreachable and ends the run',
          () async {
        server.pull = type;

        expect(await service.sync('u'), ServiceSyncResult.unreachable);

        expect(server.pushes, 0);
        await expectStillWaiting();
      });
    }

    for (final code in [500, 502, 503]) {
      test('answered $code is unreachable, and the push is still tried',
          () async {
        server.pull = code;

        expect(await service.sync('u'), ServiceSyncResult.unreachable);

        expect(server.pushes, 1);
      });
    }

    for (final code in [400, 403, 404, 422, 429]) {
      test('answered $code is an error', () async {
        server.pull = code;

        expect(await service.sync('u'), ServiceSyncResult.error);
      });
    }
  });

  group('the push', () {
    for (final type in _noReply) {
      test('with no reply (${type.name}) is unreachable', () async {
        server.push = type;

        expect(await service.sync('u'), ServiceSyncResult.unreachable);

        await expectStillWaiting();
      });
    }

    for (final code in [500, 503]) {
      test('answered $code is unreachable', () async {
        server.push = code;

        expect(await service.sync('u'), ServiceSyncResult.unreachable);

        await expectStillWaiting();
      });
    }

    for (final code in [400, 413, 422]) {
      test('answered $code is an error', () async {
        server.push = code;

        expect(await service.sync('u'), ServiceSyncResult.error);

        await expectStillWaiting();
      });
    }

    test('unreachable wins over a pull error', () async {
      server.pull = 400;
      server.push = 503;

      expect(await service.sync('u'), ServiceSyncResult.unreachable);
    });
  });
}
