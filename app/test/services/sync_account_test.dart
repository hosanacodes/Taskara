import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/models/task_form_values.dart';
import 'package:taskara/providers/auth_providers.dart';
import 'package:taskara/providers/sync_providers.dart';
import 'package:taskara/repositories/recurrence_repository.dart';
import 'package:taskara/repositories/sync_repository.dart';
import 'package:taskara/repositories/task_repository.dart';
import 'package:taskara/services/api_client.dart';
import 'package:taskara/services/sync_service.dart';

String _iso(int ms) =>
    DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toIso8601String();

/// Answers pulls with [pull] and pushes with an "ok" for every change.
class _Server implements HttpClientAdapter {
  Future<Map<String, dynamic>> Function(RequestOptions options) pull =
      (options) async => {'server_time': _iso(9000), 'tasks': []};

  /// Runs before a push is answered.
  Future<void> Function() onPush = () async {};

  /// What each change of a push is answered with.
  Map<String, dynamic> result = {'status': 'ok'};

  final pulls = <RequestOptions>[];
  final pushes = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final Object reply;
    if (options.path == '/sync/delta') {
      pulls.add(options);
      reply = await pull(options);
    } else {
      pushes.add(options);
      final changes = (options.data as Map)['changes'] as List;
      await onPush();
      reply = {
        'results': [for (var i = 0; i < changes.length; i++) result],
      };
    }
    return ResponseBody.fromString(jsonEncode(reply), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

class _SignedIn extends AuthNotifier {
  @override
  AuthState build() => const AuthState(
        status: AuthStatus.authenticated,
        userId: 'user-1',
      );

  void become(AuthState next) => state = next;
}

/// Finishes each run when the test says so.
class _FakeSyncService extends Fake implements SyncService {
  final runs = <Completer<ServiceSyncResult>>[];

  @override
  Future<ServiceSyncResult> sync(String userId) {
    final run = Completer<ServiceSyncResult>();
    runs.add(run);
    return run.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const check = MethodChannel('dev.fluttercommunity.plus/connectivity');

  group('SyncService', () {
    late AppDatabase db;
    late TaskRepository tasks;
    late SyncRepository sync;
    late SyncService service;
    late SharedPreferences prefs;
    late _Server server;

    /// Who is signed in, as the service is told.
    late String signedIn;

    /// Runs while the service asks whether the phone is online.
    late void Function() whileChecking;

    setUp(() async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      whileChecking = () {};
      messenger.setMockMethodCallHandler(check, (call) async {
        whileChecking();
        return ['wifi'];
      });
      addTearDown(() => messenger.setMockMethodCallHandler(check, null));

      SharedPreferences.setMockInitialValues({'last_sync_timestamp_u': 4000});
      prefs = await SharedPreferences.getInstance();
      db = AppDatabase.forTesting(NativeDatabase.memory());
      tasks = TaskRepository(db);
      sync = SyncRepository(db);
      server = _Server();
      signedIn = 'u';
      service = SyncService(
        dio: Dio(BaseOptions(baseUrl: 'http://server.test'))
          ..httpClientAdapter = server,
        syncRepository: sync,
        db: db,
        prefs: prefs,
      )..currentUserId = () => signedIn;
    });

    tearDown(() => db.close());

    /// The queue as it stands: item id and attempts.
    Future<List<(String, int)>> queue() async => [
          for (final i in await sync.getPendingItems()) (i.id, i.attempts),
        ];

    /// A repeating task of 'u', a task with no owner and a guest's task: each
    /// is something a run would write.
    Future<void> seed() async {
      await tasks.createTaskFromForm(
        userId: 'u',
        values: TaskFormValues(
          title: 'Repeats',
          date: DateTime.now().add(const Duration(days: 1)),
          repeat: const RecurrenceSettings(frequency: 'daily'),
        ),
      );
      await tasks.createTask(userId: '', title: 'Unowned');
      await tasks.createTask(userId: 'guest', title: 'Guest');
    }

    Future<List<String>> owners() async => [
          for (final row in await db.select(db.tasksTable).get())
            '${row.title}:${row.userId}',
        ]..sort();

    test('a change of user before the pull stops the run unwritten', () async {
      await seed();
      final queued = await queue();
      final owned = await owners();
      whileChecking = () => signedIn = 'v';

      expect(await service.sync('u'), ServiceSyncResult.cancelled);

      expect(server.pulls, isEmpty);
      expect(server.pushes, isEmpty);
      expect(await owners(), owned);
      expect(await queue(), queued);
      expect(prefs.getInt('last_sync_timestamp_u'), 4000);
    });

    test('a change of user after the pull reply writes none of it', () async {
      await seed();
      final queued = await queue();
      server.pull = (_) async {
        signedIn = 'v';
        return {
          'server_time': _iso(9000),
          'recurrence_rules': [],
          'tasks': [
            {
              'id': 'from-server',
              'user_id': 'u',
              'title': 'From server',
              'created_at': _iso(1000),
              'updated_at': _iso(2000),
            },
          ],
          'categories': [
            {
              'id': 'category-from-server',
              'user_id': 'u',
              'name': 'Work',
              'colour': '#112233',
              'created_at': _iso(1000),
              'updated_at': _iso(2000),
            },
          ],
        };
      };

      expect(await service.sync('u'), ServiceSyncResult.cancelled);

      expect(await db.tasksDao.getTaskById('from-server'), isNull);
      expect(
        await db.categoriesDao
            .getCategoryByIdIncludingDeleted('category-from-server'),
        isNull,
      );
      expect(prefs.getInt('last_sync_timestamp_u'), 4000);
      // No missing rule queued, no guest data adopted, no sub-task backfill.
      expect(await queue(), queued);
      expect(await owners(), contains('Guest:guest'));
      expect(prefs.getBool('subtask_backfill_done_u'), isNull);
      expect(server.pushes, isEmpty);
    });

    test('a change of user before a push sends nothing', () async {
      await tasks.createTask(userId: 'u', title: 'Pack');
      final queued = await queue();
      signedIn = 'v';

      expect(await service.processQueue('u'), ServiceSyncResult.cancelled);

      expect(server.pushes, isEmpty);
      expect(await queue(), queued);
    });

    test('a change of user between batches leaves the next one queued',
        () async {
      for (var i = 0; i < 25; i++) {
        await tasks.createTask(userId: 'u', title: 'Task $i');
      }
      // The user is still there when the first reply is checked, and gone at
      // the check before the second batch.
      int? checksSinceReply;
      server.onPush = () async => checksSinceReply = 0;
      service.currentUserId = () {
        final checks = checksSinceReply;
        if (checks == null) return 'u';
        checksSinceReply = checks + 1;
        return checks == 0 ? 'u' : 'v';
      };

      expect(await service.processQueue('u'), ServiceSyncResult.cancelled);

      expect(server.pushes, hasLength(1));
      final left = await queue();
      expect(left, hasLength(5));
      expect(left.map((i) => i.$2), everyElement(0));
    });

    test('a change of user while a batch is out applies none of the reply',
        () async {
      await tasks.createTask(userId: 'u', title: 'Pack');
      final queued = await queue();
      server.result = {'status': 'error', 'error': 'no'};
      server.onPush = () async => signedIn = 'v';

      expect(await service.processQueue('u'), ServiceSyncResult.cancelled);

      expect(server.pushes, hasLength(1));
      expect(await queue(), queued);
    });

    test('a second call for the same user joins the run', () async {
      final first = service.sync('u');
      final second = service.sync('u');

      expect(await first, ServiceSyncResult.synced);
      expect(await second, ServiceSyncResult.synced);
      expect(server.pulls, hasLength(1));
    });

    test('a call for another user waits, then runs its own', () async {
      final reached = Completer<void>();
      final release = Completer<void>();
      server.pull = (_) async {
        if (!reached.isCompleted) {
          reached.complete();
          await release.future;
        }
        return {'server_time': _iso(9000), 'tasks': []};
      };

      final first = service.sync('u');
      await reached.future;
      signedIn = 'v';
      final second = service.sync('v');
      await pumpEventQueue();
      expect(server.pulls, hasLength(1), reason: 'the second run waits');

      release.complete();

      expect(await first, ServiceSyncResult.cancelled);
      expect(await second, ServiceSyncResult.synced);
      expect(
        [for (final r in server.pulls) r.extra[syncUserIdKey]],
        ['u', 'v'],
      );
    });
  });

  group('SyncNotifier', () {
    late _FakeSyncService service;
    late ProviderContainer container;

    setUp(() {
      service = _FakeSyncService();
      container = ProviderContainer(overrides: [
        authProvider.overrideWith(_SignedIn.new),
        syncServiceProvider.overrideWithValue(service),
      ]);
      addTearDown(container.dispose);
    });

    SyncNotifier notifier() => container.read(syncStatusProvider.notifier);
    SyncState state() => container.read(syncStatusProvider);
    void become(AuthState next) =>
        (container.read(authProvider.notifier) as _SignedIn).become(next);

    const other = AuthState(
      status: AuthStatus.authenticated,
      userId: 'user-2',
    );

    for (final result in [
      ServiceSyncResult.synced,
      ServiceSyncResult.error,
      ServiceSyncResult.unreachable,
    ]) {
      test('a ${result.name} result for a signed-out user is not applied',
          () async {
        final done = notifier().sync();
        become(const AuthState.unauthenticated());
        become(other);

        service.runs.single.complete(result);
        await done;

        expect(state().status, SyncStatus.idle);
        expect(state().lastSyncedAt, isNull);
        expect(state().errorMessage, isNull);
      });
    }

    test('a run that ends after its user left starts no follow-up', () async {
      final done = notifier().sync();
      await notifier().sync();
      become(other);

      service.runs.single.complete(ServiceSyncResult.synced);
      await done;
      await pumpEventQueue();

      expect(service.runs, hasLength(1));
      expect(state().lastSyncedAt, isNull);
    });

    test('a cancelled run records nothing and starts no follow-up', () async {
      final done = notifier().sync();
      await notifier().sync();

      service.runs.single.complete(ServiceSyncResult.cancelled);
      await done;
      await pumpEventQueue();

      expect(service.runs, hasLength(1));
      expect(state().lastSyncedAt, isNull);
      expect(state().errorMessage, isNull);
    });
  });
}
