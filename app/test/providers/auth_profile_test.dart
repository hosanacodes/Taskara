import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'package:taskara/providers/auth_providers.dart';
import 'package:taskara/services/api_client.dart';

const _saveFailed = 'Could not save. Check your connection and try again.';

/// A JWT whose `sub` is [userId]; the app reads nothing else from it.
String _jwt(String userId) {
  String part(Map<String, Object?> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  return '${part({'alg': 'none'})}.${part({'sub': userId})}.sig';
}

/// A signed-in user, as the app is once sign-in has finished.
class _SignedIn extends AuthNotifier {
  @override
  AuthState build() => const AuthState(
        status: AuthStatus.authenticated,
        userId: 'user-1',
        accessToken: 'access',
        displayName: 'Test',
        email: 'test@example.com',
        hasPassword: true,
      );
}

/// Nobody signed in.
class _SignedOut extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

/// A server that answers each request with what the test says.
class _Server implements HttpClientAdapter {
  _Server(this.answer);

  final Future<ResponseBody> Function(RequestOptions options) answer;
  final requests = <RequestOptions>[];

  static Future<ResponseBody> json(Object body, [int code = 200]) =>
      Future.value(ResponseBody.fromString(jsonEncode(body), code, headers: {
        Headers.contentTypeHeader: ['application/json'],
      }));

  /// The server cannot be reached.
  static Future<ResponseBody> down(RequestOptions options) async =>
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'no connection',
      );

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

class _GoogleAuthentication extends Fake implements GoogleSignInAuthentication {
  @override
  String? get idToken => 'google-id-token';
}

class _GoogleAccount extends Fake implements GoogleSignInAccount {
  _GoogleAccount(this.displayName);

  @override
  final String? displayName;

  @override
  String get email => 'ada@example.com';

  @override
  Future<GoogleSignInAuthentication> get authentication async =>
      _GoogleAuthentication();
}

class _Google extends Fake implements GoogleSignIn {
  _Google(this.account);

  final GoogleSignInAccount account;

  @override
  Future<GoogleSignInAccount?> signIn() async => account;
}

void main() {
  const storage = FlutterSecureStorage();

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  ProviderContainer makeContainer(
    _Server server, {
    AuthNotifier Function() auth = _SignedIn.new,
    GoogleSignIn? google,
  }) {
    final container = ProviderContainer(
      overrides: [
        authProvider.overrideWith(auth),
        dioProvider.overrideWithValue(Dio()..httpClientAdapter = server),
        if (google != null) googleSignInProvider.overrideWithValue(google),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  /// The tokens the server sends at sign-in, with [extra] on top.
  Map<String, Object?> tokens([Map<String, Object?> extra = const {}]) => {
        'access_token': _jwt('user-9'),
        'refresh_token': 'refresh',
        'token_type': 'bearer',
        ...extra,
      };

  /// Waits for a notifier that reads its state from storage to finish.
  Future<AuthState> started(ProviderContainer container) async {
    container.read(authProvider);
    for (var i = 0; i < 50; i++) {
      if (container.read(authProvider).status != AuthStatus.loading) break;
      await Future<void>.delayed(Duration.zero);
    }
    return container.read(authProvider);
  }

  group('has_password', () {
    Future<ProviderContainer> signInWith(Map<String, Object?> extra) async {
      final container = makeContainer(
        _Server((_) => _Server.json(tokens(extra))),
        auth: _SignedOut.new,
      );
      await container
          .read(authProvider.notifier)
          .signInWithEmail(email: 'ada@example.com', password: 'secret-pass');
      return container;
    }

    test('true is stored and put on the state', () async {
      final container = await signInWith({'has_password': true});

      expect(container.read(authProvider).hasPassword, isTrue);
      expect(await storage.read(key: 'has_password'), 'true');
    });

    test('false is stored and put on the state', () async {
      final container = await signInWith({'has_password': false});

      expect(container.read(authProvider).hasPassword, isFalse);
      expect(await storage.read(key: 'has_password'), 'false');
    });

    test('left out by the server, it is not known, and an old value goes',
        () async {
      FlutterSecureStorage.setMockInitialValues({'has_password': 'true'});
      final container = await signInWith({});

      expect(container.read(authProvider).hasPassword, isNull);
      expect(await storage.read(key: 'has_password'), isNull);
    });

    test('is read back from storage when the app starts', () async {
      for (final (stored, expected) in [
        ('true', true),
        ('false', false),
        (null, null),
        ('maybe', null),
      ]) {
        FlutterSecureStorage.setMockInitialValues({
          'access_token': 'access',
          'user_id': 'user-1',
          if (stored != null) 'has_password': stored,
        });
        final container = makeContainer(
          _Server(_Server.down),
          auth: AuthNotifier.new,
        );

        final state = await started(container);

        expect(state.status, AuthStatus.authenticated);
        expect(state.hasPassword, expected, reason: 'stored: $stored');
      }
    });

    test('is removed with the other keys at sign-out', () async {
      FlutterSecureStorage.setMockInitialValues({
        'access_token': 'access',
        'refresh_token': 'refresh',
        'user_id': 'user-1',
        'display_name': 'Test',
        'email': 'test@example.com',
        'has_password': 'true',
      });
      final container = makeContainer(_Server(_Server.down));

      await container.read(authProvider.notifier).signOut();

      expect(container.read(authProvider).hasPassword, isNull);
      expect(await storage.readAll(), isEmpty);
    });
  });

  group('the name at sign-in', () {
    Future<ProviderContainer> googleSignIn(
      String? deviceName,
      Map<String, Object?> extra,
    ) async {
      final container = makeContainer(
        _Server((_) => _Server.json(tokens(extra))),
        auth: _SignedOut.new,
        google: _Google(_GoogleAccount(deviceName)),
      );
      await container.read(authProvider.notifier).signInWithGoogle();
      return container;
    }

    test("the server's name wins over the one the device has", () async {
      final container = await googleSignIn('Google Name', {'name': 'Server Name'});

      expect(container.read(authProvider).displayName, 'Server Name');
      expect(await storage.read(key: 'display_name'), 'Server Name');
    });

    test('the device name is used when the server returns none', () async {
      for (final extra in [
        <String, Object?>{},
        {'name': null},
        {'name': '   '},
      ]) {
        final container = await googleSignIn('Google Name', extra);

        expect(container.read(authProvider).displayName, 'Google Name');
        expect(await storage.read(key: 'display_name'), 'Google Name');
      }
    });

    test('with no name anywhere there is none, and an old one goes', () async {
      FlutterSecureStorage.setMockInitialValues({'display_name': 'Earlier'});
      final container = await googleSignIn(null, {});

      expect(container.read(authProvider).displayName, isNull);
      expect(await storage.read(key: 'display_name'), isNull);
    });

    test("the server's name is used at an email sign-in", () async {
      final container = makeContainer(
        _Server((_) => _Server.json(tokens({'name': 'Ada Lovelace'}))),
        auth: _SignedOut.new,
      );

      await container
          .read(authProvider.notifier)
          .signInWithEmail(email: 'ada@example.com', password: 'secret-pass');

      expect(container.read(authProvider).displayName, 'Ada Lovelace');
    });
  });

  group('loadProfile', () {
    test('keeps the name, the email and has_password the server gives',
        () async {
      final server = _Server((_) => _Server.json({
            'id': 'user-1',
            'name': 'Ada Lovelace',
            'email': 'ada@example.com',
            'has_password': false,
          }));
      final container = makeContainer(server);

      await container.read(authProvider.notifier).loadProfile();

      expect(server.requests, hasLength(1));
      expect(server.requests.single.method, 'GET');
      expect(server.requests.single.path, '/auth/me');
      final state = container.read(authProvider);
      expect(state.displayName, 'Ada Lovelace');
      expect(state.email, 'ada@example.com');
      expect(state.hasPassword, isFalse);
      expect(state.userId, 'user-1');
      expect(await storage.read(key: 'display_name'), 'Ada Lovelace');
      expect(await storage.read(key: 'email'), 'ada@example.com');
      expect(await storage.read(key: 'has_password'), 'false');
    });

    test('leaves alone what the server does not say', () async {
      final container = makeContainer(_Server((_) => _Server.json({
            'id': 'user-1',
            'email': 'ada@example.com',
          })));

      await container.read(authProvider.notifier).loadProfile();

      final state = container.read(authProvider);
      expect(state.displayName, 'Test');
      expect(state.email, 'ada@example.com');
      expect(state.hasPassword, isTrue);
    });

    test('swallows a failure and changes nothing', () async {
      for (final answer in <Future<ResponseBody> Function(RequestOptions)>[
        _Server.down,
        (_) => _Server.json({'detail': 'Server error'}, 500),
        (_) => _Server.json(['not', 'a', 'profile']),
      ]) {
        final container = makeContainer(_Server(answer));
        final before = container.read(authProvider);

        await container.read(authProvider.notifier).loadProfile();

        final after = container.read(authProvider);
        expect(after.displayName, before.displayName);
        expect(after.email, before.email);
        expect(after.hasPassword, before.hasPassword);
        expect(await storage.readAll(), isEmpty);
      }
    });

    test('asks nothing when nobody is signed in', () async {
      final server = _Server(_Server.down);
      final container = makeContainer(server, auth: _SignedOut.new);

      await container.read(authProvider.notifier).loadProfile();

      expect(server.requests, isEmpty);
    });

    test('an answer that comes after sign-out changes and stores nothing',
        () async {
      final gate = Completer<void>();
      final server = _Server((_) async {
        await gate.future;
        return _Server.json({
          'id': 'user-1',
          'name': 'Ada Lovelace',
          'email': 'ada@example.com',
          'has_password': true,
        });
      });
      final container = makeContainer(server);
      final notifier = container.read(authProvider.notifier);

      final loading = notifier.loadProfile();
      await notifier.signOut();
      gate.complete();
      await loading;

      expect(container.read(authProvider).status, AuthStatus.unauthenticated);
      expect(container.read(authProvider).displayName, isNull);
      expect(await storage.readAll(), isEmpty);
    });
  });

  group('updateName', () {
    test('sends the name and keeps the one the server returns', () async {
      final server = _Server((_) => _Server.json({
            'id': 'user-1',
            'name': 'Ada Lovelace',
            'email': 'test@example.com',
            'has_password': true,
          }));
      final container = makeContainer(server);

      await container.read(authProvider.notifier).updateName('  Ada Lovelace ');

      expect(server.requests.single.method, 'PATCH');
      expect(server.requests.single.path, '/auth/me');
      expect(server.requests.single.data, {'name': '  Ada Lovelace '});
      expect(container.read(authProvider).displayName, 'Ada Lovelace');
      expect(await storage.read(key: 'display_name'), 'Ada Lovelace');
    });

    test("throws the server's own sentence when it gives one", () async {
      final container = makeContainer(_Server(
        (_) => _Server.json({'detail': 'Name is too long.'}, 400),
      ));

      await expectLater(
        container.read(authProvider.notifier).updateName('x'),
        throwsA(isA<AuthFailure>()
            .having((e) => e.message, 'message', 'Name is too long.')),
      );
      expect(container.read(authProvider).displayName, 'Test');
      expect(await storage.readAll(), isEmpty);
    });

    test('throws the fallback when there is no sentence from the server',
        () async {
      final answers = <Future<ResponseBody> Function(RequestOptions)>[
        _Server.down,
        (_) => Future.value(ResponseBody.fromString('oops', 500)),
        // Validation errors carry a list, not a sentence.
        (_) => _Server.json({
              'detail': [
                {'msg': 'field required'},
              ],
            }, 422),
        (_) => Future.value(ResponseBody.fromString('', 502)),
      ];

      for (final answer in answers) {
        final container = makeContainer(_Server(answer));

        await expectLater(
          container.read(authProvider.notifier).updateName('Ada'),
          throwsA(isA<AuthFailure>()
              .having((e) => e.message, 'message', _saveFailed)),
        );
        expect(container.read(authProvider).displayName, 'Test');
      }
    });

    test('an answer that comes after sign-out changes and stores nothing',
        () async {
      final gate = Completer<void>();
      final container = makeContainer(_Server((_) async {
        await gate.future;
        return _Server.json({'id': 'user-1', 'name': 'Ada Lovelace'});
      }));
      final notifier = container.read(authProvider.notifier);

      final saving = notifier.updateName('Ada Lovelace');
      await notifier.signOut();
      gate.complete();
      await saving;

      expect(container.read(authProvider).status, AuthStatus.unauthenticated);
      expect(container.read(authProvider).displayName, isNull);
      expect(await storage.readAll(), isEmpty);
    });
  });

  group('changePassword', () {
    test('sends both passwords and changes nothing on the state', () async {
      final server = _Server((_) => Future.value(ResponseBody.fromString('', 204)));
      final container = makeContainer(server);
      final before = container.read(authProvider);

      await container
          .read(authProvider.notifier)
          .changePassword('old-secret', 'new-secret-1');

      expect(server.requests.single.method, 'POST');
      expect(server.requests.single.path, '/auth/password');
      expect(server.requests.single.data, {
        'current_password': 'old-secret',
        'new_password': 'new-secret-1',
      });
      final after = container.read(authProvider);
      expect(after.displayName, before.displayName);
      expect(after.hasPassword, before.hasPassword);
      expect(after.accessToken, before.accessToken);
      expect(await storage.readAll(), isEmpty);
    });

    test("throws the server's own sentence when it gives one", () async {
      for (final sentence in [
        'Your current password is incorrect.',
        'Your new password must be at least 8 characters.',
        'This account signs in with Google.',
      ]) {
        final container = makeContainer(
          _Server((_) => _Server.json({'detail': sentence}, 400)),
        );

        await expectLater(
          container.read(authProvider.notifier).changePassword('a', 'b'),
          throwsA(isA<AuthFailure>()
              .having((e) => e.message, 'message', sentence)),
        );
      }
    });

    test('throws the fallback when there is no sentence from the server',
        () async {
      final answers = <Future<ResponseBody> Function(RequestOptions)>[
        _Server.down,
        (_) => Future.value(ResponseBody.fromString('oops', 500)),
        (_) => _Server.json({
              'detail': [
                {'msg': 'field required'},
              ],
            }, 422),
      ];

      for (final answer in answers) {
        final container = makeContainer(_Server(answer));

        await expectLater(
          container.read(authProvider.notifier).changePassword('a', 'b'),
          throwsA(isA<AuthFailure>()
              .having((e) => e.message, 'message', _saveFailed)),
        );
      }
    });
  });
}
