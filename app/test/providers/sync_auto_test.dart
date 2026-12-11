import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/providers/auth_providers.dart';
import 'package:taskara/providers/sync_providers.dart';
import 'package:taskara/providers/task_providers.dart';
import 'package:taskara/repositories/sync_repository.dart';
import 'package:taskara/repositories/task_repository.dart';
import 'package:taskara/services/sync_service.dart';

/// The auth state a test starts with, moved on with [become].
class _Auth extends AuthNotifier {
  _Auth(this.first);

  final AuthState first;

  @override
  AuthState build() => first;

  void become(AuthState next) => state = next;
}

const _signedIn = AuthState(
  status: AuthStatus.authenticated,
  userId: 'user-1',
);

/// Counts the runs asked for and finishes each when the test says so.
class _FakeSyncService extends Fake implements SyncService {
  final runs = <Completer<ServiceSyncResult>>[];

  @override
  void Function()? onNetworkAvailable;

  @override
  String? Function()? currentUserId;

  Future<ServiceSyncResult> _start() {
    final run = Completer<ServiceSyncResult>();
    runs.add(run);
    return run.future;
  }

  @override
  Future<ServiceSyncResult> initialise(String userId) => _start();

  @override
  Future<ServiceSyncResult> sync(String userId) => _start();
}

void main() {
  late AppDatabase db;
  late TaskRepository tasks;
  late _FakeSyncService service;
  late ProviderContainer container;

  SyncNotifier notifier() => container.read(syncStatusProvider.notifier);
  SyncState state() => container.read(syncStatusProvider);
  int runs() => service.runs.length;

  /// A test of the notifier on a fake clock, which `tester.pump` moves.
  void autoTest(
    String name,
    Future<void> Function(WidgetTester tester) body, {
    AuthState auth = _signedIn,
  }) {
    testWidgets(name, (tester) async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      tasks = TaskRepository(db);
      service = _FakeSyncService();
      container = ProviderContainer(overrides: [
        authProvider.overrideWith(() => _Auth(auth)),
        appDatabaseProvider.overrideWithValue(db),
        syncServiceProvider.overrideWithValue(service),
      ]);
      // Kept alive for the whole test, as the app's screens keep it.
      container.listen(syncStatusProvider, (_, __) {});

      await body(tester);

      container.dispose();
      await tester.pump(const Duration(milliseconds: 1));
      await db.close();
    });
  }

  /// Lets what is due now happen, the database's updates included, without
  /// moving the fake clock on.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump(Duration.zero);
    await tester.pump(Duration.zero);
  }

  /// Ends the run that is going with [result] and lets what follows happen.
  Future<void> end(WidgetTester tester, ServiceSyncResult result) async {
    service.runs.last.complete(result);
    await settle(tester);
  }

  /// Starts what the app starts at sign-in, and ends its first run.
  Future<void> start(
    WidgetTester tester, [
    ServiceSyncResult first = ServiceSyncResult.synced,
  ]) async {
    unawaited(notifier().initialise());
    await settle(tester);
    await end(tester, first);
  }

  /// A save in the app: a task and its queued change.
  Future<void> save(WidgetTester tester) async {
    // The queue tells saves apart by the real clock, which pump leaves alone.
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 3)));
    await tasks.createTask(userId: 'user-1', title: 'Pack');
    await settle(tester);
  }

  void become(AuthState next) =>
      (container.read(authProvider.notifier) as _Auth).become(next);

  Future<void> returnToForeground(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
  }

  const aSecond = Duration(seconds: 1);
  const anHour = Duration(hours: 1);

  group('asked for during a run', () {
    autoTest('exactly one more run follows, however often', (tester) async {
      unawaited(notifier().initialise());
      await tester.pump();

      await notifier().sync();
      await notifier().sync();
      await notifier().requestAutoSync();
      expect(runs(), 1);

      await end(tester, ServiceSyncResult.synced);
      expect(runs(), 2);

      await end(tester, ServiceSyncResult.synced);
      await tester.pump(anHour);
      expect(runs(), 2);
    });
  });

  group('after a save', () {
    autoTest('a run starts 3 seconds later', (tester) async {
      await start(tester);

      await save(tester);
      await tester.pump(const Duration(milliseconds: 2999));
      expect(runs(), 1);

      await tester.pump(const Duration(milliseconds: 1));
      expect(runs(), 2);
      await end(tester, ServiceSyncResult.synced);
    });

    autoTest('the wait starts again with each save', (tester) async {
      await start(tester);

      await save(tester);
      await tester.pump(const Duration(seconds: 2));
      await save(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(runs(), 1);

      await tester.pump(aSecond);
      expect(runs(), 2);
      await end(tester, ServiceSyncResult.synced);
    });

    autoTest('what was queued before sign-in is not a save', (tester) async {
      await save(tester);
      await start(tester);

      await tester.pump(anHour);

      expect(runs(), 1);
    });
  });

  group('retries', () {
    const waits = [
      Duration(seconds: 30),
      Duration(minutes: 1),
      Duration(minutes: 2),
      Duration(minutes: 5),
      Duration(minutes: 15),
      Duration(minutes: 15),
      Duration(minutes: 15),
    ];

    /// Checks the next run starts after exactly [wait].
    Future<void> expectRunAfter(WidgetTester tester, Duration wait) async {
      final before = runs();
      await tester.pump(wait - aSecond);
      expect(runs(), before, reason: 'not before $wait');
      await tester.pump(aSecond);
      expect(runs(), before + 1, reason: 'after $wait');
    }

    autoTest('wait 30 s, 1, 2, 5, then every 15 minutes', (tester) async {
      await start(tester, ServiceSyncResult.unreachable);

      for (final wait in waits) {
        await expectRunAfter(tester, wait);
        await end(tester, ServiceSyncResult.unreachable);
      }
    });

    autoTest('start again from 30 s after a run that works', (tester) async {
      await start(tester, ServiceSyncResult.unreachable);
      for (final wait in waits.take(3)) {
        await expectRunAfter(tester, wait);
        await end(tester, ServiceSyncResult.unreachable);
      }

      unawaited(notifier().sync());
      await end(tester, ServiceSyncResult.synced);
      final worked = runs();
      await tester.pump(anHour);
      expect(runs(), worked, reason: 'the retry waiting was dropped');

      unawaited(notifier().sync());
      await end(tester, ServiceSyncResult.unreachable);
      await expectRunAfter(tester, waits.first);
      await end(tester, ServiceSyncResult.synced);
    });

    autoTest('follow an unreachable run with nothing queued', (tester) async {
      await start(tester, ServiceSyncResult.unreachable);
      expect(await SyncRepository(db).getPendingCount(), 0);

      await expectRunAfter(tester, waits.first);
      await end(tester, ServiceSyncResult.synced);
    });

    autoTest('do not follow a cancelled run, whatever is waiting',
        (tester) async {
      await save(tester);
      await start(tester, ServiceSyncResult.cancelled);

      await tester.pump(anHour);

      expect(runs(), 1);
    });

    for (final result in [ServiceSyncResult.offline, ServiceSyncResult.error]) {
      autoTest('do not follow an ${result.name} run with nothing queued',
          (tester) async {
        await start(tester, result);

        await tester.pump(anHour);

        expect(runs(), 1);
      });

      autoTest('follow an ${result.name} run with a change waiting',
          (tester) async {
        await save(tester);
        await start(tester, result);

        await expectRunAfter(tester, waits.first);
        await end(tester, ServiceSyncResult.synced);
      });

      autoTest('do not follow an ${result.name} run with only a refused change',
          (tester) async {
        await save(tester);
        await db
            .update(db.syncQueueTable)
            .write(const SyncQueueTableCompanion(attempts: Value(1)));
        await start(tester, result);

        await tester.pump(anHour);

        expect(runs(), 1);
      });
    }
  });

  group('on return to the foreground', () {
    autoTest('a run is asked for when none has ended', (tester) async {
      unawaited(notifier().initialise());
      await tester.pump();

      await returnToForeground(tester);
      await end(tester, ServiceSyncResult.synced);

      expect(runs(), 2);
      await end(tester, ServiceSyncResult.synced);
    });

    autoTest('nothing runs when one has just ended', (tester) async {
      await start(tester);

      await returnToForeground(tester);

      expect(runs(), 1);
    });
  });

  group('the network', () {
    autoTest('a report of a connection starts a run', (tester) async {
      await start(tester);

      service.onNetworkAvailable!();
      await tester.pump();

      expect(runs(), 2);
      await end(tester, ServiceSyncResult.synced);
    });

    testWidgets('is reported 2 seconds after the last connection report',
        (tester) async {
      const check = MethodChannel('dev.fluttercommunity.plus/connectivity');
      const reports =
          EventChannel('dev.fluttercommunity.plus/connectivity_status');
      final messenger = tester.binding.defaultBinaryMessenger;
      late MockStreamHandlerEventSink network;
      // The run initialise() starts finds no network, and so does nothing.
      messenger.setMockMethodCallHandler(check, (call) async => ['none']);
      messenger.setMockStreamHandler(
        reports,
        MockStreamHandler.inline(onListen: (_, events) {
          network = events;
        }),
      );
      addTearDown(() {
        messenger.setMockMethodCallHandler(check, null);
        messenger.setMockStreamHandler(reports, null);
      });
      SharedPreferences.setMockInitialValues({});
      final memory = AppDatabase.forTesting(NativeDatabase.memory());
      final real = SyncService(
        dio: Dio(),
        syncRepository: SyncRepository(memory),
        db: memory,
        prefs: await SharedPreferences.getInstance(),
      );
      var told = 0;
      real.onNetworkAvailable = () => told++;
      expect(await real.initialise('user-1'), ServiceSyncResult.offline);
      await tester.pump();

      network.success(['none']);
      await tester.pump(anHour);
      expect(told, 0);

      network.success(['wifi']);
      await tester.pump(const Duration(milliseconds: 1500));
      network.success(['mobile']);
      await tester.pump(const Duration(milliseconds: 1999));
      expect(told, 0);
      await tester.pump(const Duration(milliseconds: 1));
      expect(told, 1);

      real.dispose();
      await memory.close();
    });
  });

  group('the counts of queued changes', () {
    autoTest('are the signed-in user\'s, waiting and refused apart',
        (tester) async {
      await save(tester);
      await db
          .update(db.syncQueueTable)
          .write(const SyncQueueTableCompanion(attempts: Value(1)));
      await save(tester);
      await save(tester);
      await tasks.createTask(userId: 'someone-else', title: 'Theirs');

      await start(tester);

      expect(state().pendingCount, 2);
      expect(state().refusedCount, 1);
    });
  });

  group('for a guest', () {
    autoTest(
      'nothing syncs by itself',
      auth: const AuthState(status: AuthStatus.guest, userId: 'guest'),
      (tester) async {
        await notifier().requestAutoSync();
        await save(tester);
        await returnToForeground(tester);
        await tester.pump(anHour);

        expect(runs(), 0);
        expect(state().status, SyncStatus.idle);
      },
    );

    autoTest(
      'no trigger is started',
      auth: const AuthState(status: AuthStatus.guest, userId: 'guest'),
      (tester) async {
        await notifier().initialise();
        await save(tester);
        await returnToForeground(tester);
        await tester.pump(anHour);

        expect(runs(), 0);
        expect(service.onNetworkAvailable, isNull);
      },
    );
  });

  group('at sign-out', () {
    autoTest('the waits, the triggers and the counts all stop',
        (tester) async {
      await start(tester, ServiceSyncResult.unreachable);
      await save(tester);
      expect(state().pendingCount, 1);
      expect(service.onNetworkAvailable, isNotNull);

      become(const AuthState.unauthenticated());
      await tester.pump();

      expect(service.onNetworkAvailable, isNull);
      await save(tester);
      await returnToForeground(tester);
      await tester.pump(anHour);
      expect(runs(), 1, reason: 'no save wait, retry or resume run');
      expect(state().status, SyncStatus.idle);
      expect(state().pendingCount, 0);
      expect(state().refusedCount, 0);
      // A run still going can see that its account has left.
      expect(service.currentUserId!(), isNull);
    });
  });
}
