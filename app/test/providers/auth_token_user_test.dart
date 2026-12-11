import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'package:taskara/providers/auth_providers.dart';
import 'package:taskara/services/api_client.dart';

String _part(Object? json) =>
    base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');

/// Access tokens that name no user.
final _noUserId = {
  'not a JWT': 'opaque-token',
  'a payload that does not decode': 'a.b.c',
  'no sub': '${_part({'alg': 'none'})}.${_part({'name': 'Ada'})}.sig',
  'an empty sub': '${_part({'alg': 'none'})}.${_part({'sub': ''})}.sig',
};

/// Answers every sign-in with [accessToken].
class _Server implements HttpClientAdapter {
  _Server(this.accessToken);

  final String accessToken;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async =>
      ResponseBody.fromString(
        jsonEncode({
          'access_token': accessToken,
          'refresh_token': 'refresh',
          'name': 'Ada',
        }),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );

  @override
  void close({bool force = false}) {}
}

class _SignedOut extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

class _GoogleAuthentication extends Fake implements GoogleSignInAuthentication {
  @override
  String? get idToken => 'google-id-token';
}

class _GoogleAccount extends Fake implements GoogleSignInAccount {
  @override
  String? get displayName => 'Ada';

  @override
  String get email => 'ada@example.com';

  @override
  Future<GoogleSignInAuthentication> get authentication async =>
      _GoogleAuthentication();
}

class _Google extends Fake implements GoogleSignIn {
  @override
  Future<GoogleSignInAccount?> signIn() async => _GoogleAccount();
}

void main() {
  const storage = FlutterSecureStorage();

  /// How a person gets a token: the three ways in.
  final ways = <String, Future<Object?> Function(AuthNotifier auth)>{
    'sign-in': (auth) =>
        auth.signInWithEmail(email: 'ada@example.com', password: 'pw'),
    'sign-up': (auth) => auth.register(
        name: 'Ada', email: 'ada@example.com', password: 'pw'),
    'Google sign-in': (auth) => auth.signInWithGoogle(),
  };

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final MapEntry(key: way, value: signIn) in ways.entries) {
    for (final MapEntry(key: what, value: token) in _noUserId.entries) {
      test('a $way whose token has $what fails and stores nothing', () async {
        final container = ProviderContainer(overrides: [
          authProvider.overrideWith(_SignedOut.new),
          dioProvider.overrideWithValue(
              Dio()..httpClientAdapter = _Server(token)),
          googleSignInProvider.overrideWithValue(_Google()),
        ]);
        addTearDown(container.dispose);

        await expectLater(
          signIn(container.read(authProvider.notifier)),
          throwsA(isA<Exception>()),
        );

        expect(await storage.readAll(), isEmpty);
        expect(
          container.read(authProvider).status,
          AuthStatus.unauthenticated,
        );
      });
    }
  }
}
