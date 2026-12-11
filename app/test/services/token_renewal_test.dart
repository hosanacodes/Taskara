import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/providers/auth_providers.dart';
import 'package:taskara/providers/task_providers.dart';
import 'package:taskara/repositories/sync_repository.dart';
import 'package:taskara/repositories/task_repository.dart';
import 'package:taskara/services/api_client.dart';
import 'package:taskara/services/sync_service.dart';

const _storage = FlutterSecureStorage();

/// Answers each request with what [answer] says, and keeps what it was sent.
class _Server implements HttpClientAdapter {
  _Server(this.answer);

  Future<ResponseBody> Function(RequestOptions options) answer;

  /// The requests received, with the token each carried when it arrived.
  final requests = <({String path, Object? token, Object? body})>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add((
      path: options.path,
      token: options.headers['Authorization'],
      body: options.data,
    ));
    return answer(options);
  }

  @override
  void close({bool force = false}) {}
}

Future<ResponseBody> _json(Object body, [int code = 200]) =>
    Future.value(ResponseBody.fromString(jsonEncode(body), code, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    }));

/// Refuses the old token and takes the new one.
Future<ResponseBody> _wantsNewToken(RequestOptions options) =>
    options.headers['Authorization'] == 'Bearer new-access'
        ? _json({'ok': true})
        : _json({'detail': 'expired'}, 401);

const _newTokens = {
  'access_token': 'new-access',
  'refresh_token': 'new-refresh',
};

class _SignedIn extends AuthNotifier {
  @override
  AuthState build() => const AuthState(
        status: AuthStatus.authenticated,
        userId: 'user-1',
        accessToken: 'old-access',
      );
}

/// Reads what is stored, and cannot write.
class _CannotSave extends Fake implements FlutterSecureStorage {
  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) =>
      _storage.read(key: key);

  @override
  Future<void> write({
    required String key,
    required String? value,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      throw PlatformException(code: 'storage full');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;
  late AppDatabase db;
  late _Server api;
  late _Server renewal;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'access_token': 'old-access',
      'refresh_token': 'old-refresh',
      'user_id': 'user-1',
    });
    api = _Server(_wantsNewToken);
    renewal = _Server((_) => _json(_newTokens));
    db = AppDatabase.forTesting(NativeDatabase.memory());
    container = ProviderContainer(overrides: [
      authProvider.overrideWith(_SignedIn.new),
      appDatabaseProvider.overrideWithValue(db),
    ]);
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
  });

  /// The app's interceptor on a client whose two servers are the fakes.
  Dio client({FlutterSecureStorage storage = _storage}) =>
      container.read(Provider<Dio>((ref) {
        final dio = Dio(BaseOptions(baseUrl: 'http://server.test'))
          ..httpClientAdapter = api;
        dio.interceptors.add(AuthInterceptor(
          dio: dio,
          storage: storage,
          ref: ref,
          renewalDio: Dio(BaseOptions(baseUrl: 'http://server.test'))
            ..httpClientAdapter = renewal,
        ));
        return dio;
      }));

  Future<DioException> failureOf(Future<Object?> request) async {
    try {
      await request;
    } on DioException catch (e) {
      return e;
    }
    fail('the request did not fail');
  }

  Future<Map<String, String?>> tokens() async => {
        'access': await _storage.read(key: 'access_token'),
        'refresh': await _storage.read(key: 'refresh_token'),
        'user': await _storage.read(key: 'user_id'),
      };

  const untouched = {
    'access': 'old-access',
    'refresh': 'old-refresh',
    'user': 'user-1',
  };

  AuthState auth() => container.read(authProvider);

  group('renewed', () {
    test('saves the tokens and sends the request once more', () async {
      final response = await client().get('/tasks');

      expect(response.data, {'ok': true});
      expect(api.requests.map((r) => r.token),
          ['Bearer old-access', 'Bearer new-access']);
      expect(renewal.requests.single.path, '/auth/refresh');
      expect(renewal.requests.single.body, {'refresh_token': 'old-refresh'});
      expect(await tokens(),
          {'access': 'new-access', 'refresh': 'new-refresh', 'user': 'user-1'});
      expect(auth().isAuthenticated, isTrue);
      expect(auth().accessToken, 'new-access');
    });

    test('keeps the refresh token when no new one comes', () async {
      renewal.answer = (_) => _json({'access_token': 'new-access'});

      await client().get('/tasks');

      expect(await _storage.read(key: 'refresh_token'), 'old-refresh');
    });

    test('gives the caller the second send\'s own error', () async {
      api.answer = (options) =>
          options.headers['Authorization'] == 'Bearer new-access'
              ? _json({'detail': 'broken'}, 500)
              : _json({'detail': 'expired'}, 401);

      final error = await failureOf(client().get('/tasks'));

      expect(error.response?.statusCode, 500);
    });

    test('does not renew again when the second send is refused', () async {
      api.answer = (_) => _json({'detail': 'expired'}, 401);

      final error = await failureOf(client().get('/tasks'));

      expect(error.response?.statusCode, 401);
      expect(api.requests, hasLength(2));
      expect(renewal.requests, hasLength(1));
      expect(auth().isAuthenticated, isTrue);
    });
  });

  group('rejected', () {
    Future<void> expectSignedOut() async {
      expect(await tokens(), {'access': null, 'refresh': null, 'user': null});
      expect(auth().status, AuthStatus.unauthenticated);
    }

    test('by a 401 signs out, keeping the tasks and the queue', () async {
      await TaskRepository(db).createTask(userId: 'user-1', title: 'Pack');
      renewal.answer = (_) => _json({'detail': 'no'}, 401);

      final error = await failureOf(client().get('/tasks'));

      expect(error.response?.statusCode, 401);
      expect(api.requests, hasLength(1));
      await expectSignedOut();
      expect(await db.select(db.tasksTable).get(), hasLength(1));
      expect(await db.select(db.syncQueueTable).get(), hasLength(1));
    });

    test('with no refresh token stored signs out without asking', () async {
      await _storage.delete(key: 'refresh_token');

      await failureOf(client().get('/tasks'));

      expect(renewal.requests, isEmpty);
      await expectSignedOut();
    });
  });

  group('failed', () {
    /// Nothing deleted, nobody signed out and the request not sent again.
    Future<void> expectSessionKept() async {
      expect(await tokens(), untouched);
      expect(auth().isAuthenticated, isTrue);
      expect(api.requests, hasLength(1));
    }

    for (final type in [
      DioExceptionType.connectionError,
      DioExceptionType.receiveTimeout,
    ]) {
      test('with no reply (${type.name}) fails with the renewal\'s error',
          () async {
        renewal.answer = (options) =>
            Future.error(DioException(requestOptions: options, type: type));

        final error = await failureOf(client().get('/tasks'));

        expect(error.requestOptions.path, '/auth/refresh');
        expect(error.response, isNull);
        await expectSessionKept();
      });
    }

    for (final code in [500, 503, 403, 429]) {
      test('answered $code fails with the renewal\'s error', () async {
        renewal.answer = (_) => _json({'detail': 'no'}, code);

        final error = await failureOf(client().get('/tasks'));

        expect(error.requestOptions.path, '/auth/refresh');
        expect(error.response?.statusCode, code);
        await expectSessionKept();
      });
    }

    test('with no access token in the answer fails as refused', () async {
      renewal.answer = (_) => _json({'refresh_token': 'new-refresh'});

      final error = await failureOf(client().get('/tasks'));

      expect(error.response?.statusCode, 401);
      await expectSessionKept();
    });

    test('with an unreadable body keeps the session', () async {
      renewal.answer = (_) => Future.value(
            ResponseBody.fromString('<html></html>', 200, headers: {
              Headers.contentTypeHeader: ['text/html'],
            }),
          );

      final error = await failureOf(client().get('/tasks'));

      expect(error.response?.statusCode, 401);
      await expectSessionKept();
    });

    test('to save the new token keeps the session', () async {
      final error = await failureOf(
          client(storage: _CannotSave()).get('/tasks'));

      expect(error.response?.statusCode, 401);
      await expectSessionKept();
    });

    for (final (what, answer) in [
      ('no reply', null),
      ('a 503', 503),
    ]) {
      test('with $what reads as unreachable to a sync', () async {
        renewal.answer = (options) => answer == null
            ? Future.error(DioException.connectionError(
                requestOptions: options, reason: 'down'))
            : _json({'detail': 'down'}, answer);
        SharedPreferences.setMockInitialValues({});
        final service = SyncService(
          dio: client(),
          syncRepository: SyncRepository(db),
          db: db,
          prefs: await SharedPreferences.getInstance(),
        );

        expect(await service.deltaSync('user-1'), ServiceSyncResult.unreachable);
      });
    }
  });

  group('requests refused together', () {
    /// Sends two requests and holds the renewal until both have been refused.
    Future<List<Future<Response<dynamic>>>> sendTwo(
      Completer<ResponseBody> held,
    ) async {
      renewal.answer = (_) => held.future;
      final dio = client();
      final both = [dio.get('/tasks'), dio.get('/categories')];
      for (final request in both) {
        request.ignore();
      }
      await pumpEventQueue();
      expect(api.requests, hasLength(2));
      return both;
    }

    test('share one renewal and are both sent again', () async {
      final held = Completer<ResponseBody>();
      final both = await sendTwo(held);

      held.complete(await _json(_newTokens));
      final responses = await Future.wait(both);

      expect(renewal.requests, hasLength(1));
      expect(api.requests, hasLength(4));
      expect(responses.map((r) => r.statusCode), [200, 200]);
    });

    test('share one rejection', () async {
      final held = Completer<ResponseBody>();
      final both = await sendTwo(held);

      held.complete(await _json({'detail': 'no'}, 401));
      for (final request in both) {
        await failureOf(request);
      }

      expect(renewal.requests, hasLength(1));
      expect(auth().status, AuthStatus.unauthenticated);
    });
  });

  test('a request sent without a token renews nothing', () async {
    await _storage.delete(key: 'access_token');

    final error = await failureOf(client().get('/tasks'));

    expect(error.response?.statusCode, 401);
    expect(api.requests.single.token, isNull);
    expect(renewal.requests, isEmpty);
    expect(await _storage.read(key: 'refresh_token'), 'old-refresh');
    expect(auth().isAuthenticated, isTrue);
  });

  group('when the stored refresh token changes during the renewal', () {
    /// Answers with [body] and [code] after another sign-in has stored its own.
    void answerAfterChange(Object body, [int code = 200]) {
      renewal.answer = (_) async {
        await _storage.write(key: 'refresh_token', value: 'other-refresh');
        return _json(body, code);
      };
    }

    test('nothing of the answer is saved', () async {
      answerAfterChange(_newTokens);

      final error = await failureOf(client().get('/tasks'));

      expect(error.response?.statusCode, 401);
      expect(await _storage.read(key: 'access_token'), 'old-access');
      expect(await _storage.read(key: 'refresh_token'), 'other-refresh');
      expect(api.requests, hasLength(1));
    });

    test('a 401 signs nobody out', () async {
      answerAfterChange({'detail': 'no'}, 401);

      await failureOf(client().get('/tasks'));

      expect(await _storage.read(key: 'access_token'), 'old-access');
      expect(auth().isAuthenticated, isTrue);
    });
  });

  group('a request tied to a user', () {
    Options forUser(String id) => Options(extra: {syncUserIdKey: id});

    setUp(() => api.answer = (_) => _json({'ok': true}));

    test('is sent while that user is the one stored', () async {
      await client().get('/tasks', options: forUser('user-1'));

      expect(api.requests, hasLength(1));
    });

    test('is not sent while another user is stored', () async {
      final error = await failureOf(
          client().get('/tasks', options: forUser('user-2')));

      expect(error.type, DioExceptionType.cancel);
      expect(api.requests, isEmpty);
    });

    test('is held back by the client the app uses', () async {
      final dio = container.read(dioProvider)..httpClientAdapter = api;

      final error =
          await failureOf(dio.get('/tasks', options: forUser('user-2')));

      expect(error.type, DioExceptionType.cancel);
      expect(api.requests, isEmpty);
    });

    test('is not sent again once another user is stored', () async {
      api.answer = _wantsNewToken;
      renewal.answer = (_) async {
        await _storage.write(key: 'user_id', value: 'user-2');
        return _json(_newTokens);
      };

      final error = await failureOf(
          client().get('/tasks', options: forUser('user-1')));

      expect(error.type, DioExceptionType.cancel);
      expect(api.requests, hasLength(1));
    });
  });
}
