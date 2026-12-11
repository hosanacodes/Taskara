import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/providers/auth_providers.dart';
import 'package:taskara/repositories/account_repository.dart';
import 'package:taskara/services/api_client.dart';
import 'package:taskara/services/reminder_scheduler.dart';

const _failure = 'Could not delete your account. Try again.';

/// A signed-in user, as the app is once sign-in has finished.
class _SignedIn extends AuthNotifier {
  @override
  AuthState build() => const AuthState(
        status: AuthStatus.authenticated,
        userId: 'user-1',
        accessToken: 'access',
        displayName: 'Test',
        email: 'test@example.com',
      );
}

/// A guest, who has no account to delete.
class _Guest extends AuthNotifier {
  @override
  AuthState build() =>
      const AuthState(status: AuthStatus.guest, userId: 'guest');
}

/// A server that answers each request with what the test says.
class _Server implements HttpClientAdapter {
  _Server(this.answer);

  final Future<ResponseBody> Function(RequestOptions options) answer;
  final requests = <RequestOptions>[];

  /// 204 with no body, as DELETE /auth/account answers.
  static Future<ResponseBody> noContent(RequestOptions _) async =>
      ResponseBody.fromString('', 204);

  /// The server cannot be reached.
  static Future<ResponseBody> down(RequestOptions options) async =>
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'no connection',
      );

  static Future<ResponseBody> status(int code) =>
      Future.value(ResponseBody.fromString('{"detail":"no"}', code, headers: {
        Headers.contentTypeHeader: ['application/json'],
      }));

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    return answer(options);
  }

  @override
  void close({bool force = false}) {}
}

/// Counts the reminders cancelled, and when.
class _Scheduler extends Fake implements ReminderScheduler {
  _Scheduler(this.log);

  final List<String> log;

  @override
  Future<void> cancelAll() async => log.add('cancel reminders');
}

/// Removes nothing, and says so, or fails.
class _Accounts extends Fake implements AccountRepository {
  _Accounts(this.log, {this.fails = false});

  final List<String> log;
  final bool fails;

  @override
  Future<void> removeLocalAccountData(String userId) async {
    log.add('remove $userId');
    if (fails) throw StateError('disk full');
  }
}

void main() {
  late AppDatabase db;
  late SharedPreferences prefs;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    SharedPreferences.setMockInitialValues({
      'last_sync_timestamp_user-1': 1000,
      'subtask_backfill_done_user-1': true,
    });
    prefs = await SharedPreferences.getInstance();
    FlutterSecureStorage.setMockInitialValues({
      'access_token': 'access',
      'refresh_token': 'refresh',
      'user_id': 'user-1',
      'email': 'test@example.com',
    });
  });

  tearDown(() => db.close());

  Future<void> addTask(String id, String userId) {
    return db.tasksDao.insertTask(TasksTableCompanion.insert(
      id: id,
      userId: userId,
      title: 'Task $id',
      createdAt: 1,
      updatedAt: 1,
    ));
  }

  ProviderContainer makeContainer(
    _Server server, {
    AuthNotifier Function() auth = _SignedIn.new,
    List<String>? log,
    bool removalFails = false,
    bool realRepository = false,
  }) {
    final events = log ?? <String>[];
    final container = ProviderContainer(
      overrides: [
        authProvider.overrideWith(auth),
        dioProvider.overrideWithValue(Dio()..httpClientAdapter = server),
        reminderSchedulerProvider.overrideWithValue(_Scheduler(events)),
        accountRepositoryProvider.overrideWithValue(
          realRepository
              ? AccountRepository(db, prefs)
              : _Accounts(events, fails: removalFails),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  group('deleteAccount', () {
    test('on success removes the local data and ends signed out', () async {
      await addTask('mine', 'user-1');
      await addTask('theirs', 'user-2');
      await addTask('guest-task', 'guest');
      final server = _Server(_Server.noContent);
      final container = makeContainer(server, realRepository: true);

      await container.read(authProvider.notifier).deleteAccount();

      // One request, to the account route.
      expect(server.requests, hasLength(1));
      expect(server.requests.single.method, 'DELETE');
      expect(server.requests.single.path, '/auth/account');

      // The account's tasks and keys are gone; nobody else's are.
      final left = {
        for (final t in await db.select(db.tasksTable).get()) t.id,
      };
      expect(left, {'theirs', 'guest-task'});
      expect(prefs.containsKey('last_sync_timestamp_user-1'), isFalse);
      expect(prefs.containsKey('subtask_backfill_done_user-1'), isFalse);

      // Signed out, as signOut() leaves the app.
      final state = container.read(authProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.userId, isNull);
      const storage = FlutterSecureStorage();
      expect(await storage.read(key: 'access_token'), isNull);
      expect(await storage.read(key: 'refresh_token'), isNull);
      expect(await storage.read(key: 'user_id'), isNull);
    });

    test('cancels the reminders, then removes the data, then signs out',
        () async {
      final log = <String>[];
      final container = makeContainer(_Server(_Server.noContent), log: log);
      container.listen<AuthState>(authProvider, (_, next) {
        log.add('state ${next.status.name}');
      });

      await container.read(authProvider.notifier).deleteAccount();

      expect(log, ['cancel reminders', 'remove user-1', 'state unauthenticated']);
    });

    test('with no connection changes nothing and throws the message',
        () async {
      await addTask('mine', 'user-1');
      final log = <String>[];
      final container = makeContainer(
        _Server(_Server.down),
        log: log,
        realRepository: true,
      );

      await expectLater(
        container.read(authProvider.notifier).deleteAccount(),
        throwsA(
          isA<AuthFailure>().having((e) => e.message, 'message', _failure),
        ),
      );

      // Still signed in, with the data and the keys where they were.
      final state = container.read(authProvider);
      expect(state.status, AuthStatus.authenticated);
      expect(state.userId, 'user-1');
      expect(
        {for (final t in await db.select(db.tasksTable).get()) t.id},
        {'mine'},
      );
      expect(prefs.getInt('last_sync_timestamp_user-1'), 1000);
      expect(prefs.getBool('subtask_backfill_done_user-1'), isTrue);
      const storage = FlutterSecureStorage();
      expect(await storage.read(key: 'access_token'), 'access');
      expect(await storage.read(key: 'user_id'), 'user-1');
      // No reminder was cancelled.
      expect(log, isEmpty);
    });

    for (final code in [400, 401, 500]) {
      test('a $code from the server changes nothing and throws the message',
          () async {
        final log = <String>[];
        final container = makeContainer(
          _Server((_) => _Server.status(code)),
          log: log,
        );

        await expectLater(
          container.read(authProvider.notifier).deleteAccount(),
          throwsA(
            isA<AuthFailure>().having((e) => e.message, 'message', _failure),
          ),
        );

        expect(container.read(authProvider).status, AuthStatus.authenticated);
        expect(log, isEmpty);
      });
    }

    test('can be tried again after a failure', () async {
      var up = false;
      final container = makeContainer(
        _Server((options) => up ? _Server.noContent(options) : _Server.down(options)),
      );

      await expectLater(
        container.read(authProvider.notifier).deleteAccount(),
        throwsA(isA<AuthFailure>()),
      );
      up = true;
      await container.read(authProvider.notifier).deleteAccount();

      expect(container.read(authProvider).status, AuthStatus.unauthenticated);
    });

    test('still signs out when the server accepted but the data would not go',
        () async {
      final log = <String>[];
      final container = makeContainer(
        _Server(_Server.noContent),
        log: log,
        removalFails: true,
      );

      await container.read(authProvider.notifier).deleteAccount();

      expect(log, ['cancel reminders', 'remove user-1']);
      expect(container.read(authProvider).status, AuthStatus.unauthenticated);
    });

    test('is refused for a guest, without asking the server', () async {
      final server = _Server(_Server.noContent);
      final container = makeContainer(server, auth: _Guest.new);

      await expectLater(
        container.read(authProvider.notifier).deleteAccount(),
        throwsA(isA<AuthFailure>()),
      );

      expect(server.requests, isEmpty);
      expect(container.read(authProvider).status, AuthStatus.guest);
    });
  });

  group('signInWithEmail', () {
    // The app reads the user id from the access token's `sub`.
    final claims = base64Url.encode(utf8.encode(jsonEncode({'sub': 'user-1'})));

    Map<String, Object?> tokens({Object? restored}) => {
          'access_token': 'a.$claims.c',
          'refresh_token': 'refresh',
          'name': 'Test',
          if (restored != null) 'restored': restored,
        };

    Future<ResponseBody> json(Map<String, Object?> body) async {
      return ResponseBody.fromString(jsonEncode(body), 200, headers: {
        Headers.contentTypeHeader: ['application/json'],
      });
    }

    for (final (label, restored, expected) in [
      ('is true when the server says it restored the account', true, true),
      ('is false when the server says it did not', false, false),
      ('is false when the response has no flag', null, false),
    ]) {
      test('returns what the response says: $label', () async {
        final container = makeContainer(
          _Server((_) => json(tokens(restored: restored))),
        );

        final result = await container
            .read(authProvider.notifier)
            .signInWithEmail(email: 'test@example.com', password: 'secret');

        expect(result, expected);
        expect(container.read(authProvider).isAuthenticated, isTrue);
      });
    }
  });
}
