import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kReleaseMode, visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../providers/auth_providers.dart';

// Storage keys — single source of truth, shared with AuthNotifier
abstract class AuthKeys {
  static const accessToken  = 'access_token';
  static const refreshToken = 'refresh_token';
  static const userId       = 'user_id';
}

/// A request with a user id under this key in its extra map is sent, or sent
/// again, only while that user is the one stored on the phone. Otherwise it
/// fails here, as a cancelled request.
const syncUserIdKey = 'syncUserId';

// Override with --dart-define=API_BASE_URL=... when running or building.
// Without it, release builds use production and all other builds use the
// local backend (10.0.2.2 is the host machine, seen from the Android emulator).
const _baseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: kReleaseMode
      ? 'https://taskara-production.up.railway.app/api/v1'
      : 'http://10.0.2.2:8000/api/v1',
);

/// The single Dio instance used across the entire app.
///
/// Configured with:
/// - base URL from `API_BASE_URL`, defaulting by build mode
/// - auth interceptor: attaches Bearer token on every request
/// - silent refresh on 401: calls POST /auth/refresh, retries once
///
/// Provided via [dioProvider]. Never instantiate Dio directly in the app.
final dioProvider = Provider<Dio>((ref) {
  final storage = ref.read(_secureStorageProvider);

  final dio = Dio(BaseOptions(
    baseUrl: _baseUrl,
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 15),
    headers: {'Content-Type': 'application/json'},
  ));

  dio.interceptors.add(AuthInterceptor(dio: dio, storage: storage, ref: ref));

  return dio;
});

final _secureStorageProvider = Provider<FlutterSecureStorage>((ref) {
  return const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
});

// ── Auth interceptor ──────────────────────────────────────────────────────────

/// The ways a token renewal can end. Rejected: the server answered it with a
/// 401, or there is no refresh token to send. Failed: anything else that left
/// the app without new tokens, which says nothing against the session.
enum _RenewalOutcome { renewed, rejected, failed }

/// How a renewal ended. [error] is the renewal request's own, when it failed
/// with one.
typedef _Renewal = ({_RenewalOutcome outcome, DioException? error});

/// Marks a request that has had its one retry.
const _retriedKey = 'retried_after_renewal';

/// Public only so that a test can build it with a [renewalDio]. The app makes
/// its one in [dioProvider].
@visibleForTesting
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required Dio dio,
    required FlutterSecureStorage storage,
    required Ref ref,
    Dio? renewalDio,
  })  : _dio        = dio,
        _storage    = storage,
        _ref        = ref,
        _renewalDio = renewalDio;

  final Dio _dio;
  final FlutterSecureStorage _storage;
  final Ref _ref;

  /// What a test sends renewals with. Null in the app, where each renewal makes
  /// a client of its own.
  final Dio? _renewalDio;

  /// The renewal in progress, if any. Every request refused while it runs
  /// waits for this one and takes its outcome.
  Future<_Renewal>? _renewing;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    // The user id before the token: a sign-in stores the token first, so one
    // read after a matching id is not an earlier account's.
    if (!await _isForStoredUser(options)) {
      handler.reject(_notSent(options));
      return;
    }
    final token = await _storage.read(key: AuthKeys.accessToken);
    if (token != null) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    // A request sent without a token has none to renew.
    if (err.response?.statusCode != 401 ||
        options.headers['Authorization'] == null ||
        options.extra[_retriedKey] == true) {
      handler.next(err);
      return;
    }

    try {
      final renewal = await _sharedRenewal();
      switch (renewal.outcome) {
        case _RenewalOutcome.renewed:
          // The new token may be another account's: see [syncUserIdKey].
          if (!await _isForStoredUser(options)) {
            handler.next(_notSent(options));
            return;
          }
          // Retry the original request once, with the new token
          final newToken = await _storage.read(key: AuthKeys.accessToken);
          options.headers['Authorization'] = 'Bearer $newToken';
          options.extra[_retriedKey] = true;
          handler.resolve(await _dio.fetch(options));
        case _RenewalOutcome.rejected:
          // AuthNotifier has been told, and signs out. The tokens go with
          // that sign-out, not here.
          handler.next(err);
        case _RenewalOutcome.failed:
          // The session is kept: nothing is deleted.
          handler.next(renewal.error ?? err);
      }
    } on DioException catch (retryError) {
      handler.next(retryError);
    } catch (_) {
      handler.next(err);
    }
  }

  /// Whether [options] names no user, or the one stored now.
  Future<bool> _isForStoredUser(RequestOptions options) async {
    final userId = options.extra[syncUserIdKey];
    if (userId == null) return true;
    return await _storage.read(key: AuthKeys.userId) == userId;
  }

  DioException _notSent(RequestOptions options) =>
      DioException.requestCancelled(
        requestOptions: options,
        reason: 'The signed-in account has changed',
      );

  Future<_Renewal> _sharedRenewal() {
    return _renewing ??= _renewAndReport().whenComplete(() => _renewing = null);
  }

  /// Renews, and tells AuthNotifier of a rejection: once for each renewal,
  /// however many requests are waiting on it.
  Future<_Renewal> _renewAndReport() async {
    final renewal = await _renew();
    if (renewal.outcome == _RenewalOutcome.rejected) {
      await _ref.read(authProvider.notifier).onSessionExpired();
    }
    return renewal;
  }

  Future<_Renewal> _renew() async {
    const rejected = (outcome: _RenewalOutcome.rejected, error: null);
    const failed   = (outcome: _RenewalOutcome.failed, error: null);

    try {
      final sent = await _storage.read(key: AuthKeys.refreshToken);
      if (sent == null) return rejected;

      // Use a plain Dio (no interceptors) to avoid infinite loop
      final plain = _renewalDio ??
          Dio(BaseOptions(
            baseUrl:        _baseUrl,
            connectTimeout: _dio.options.connectTimeout,
            receiveTimeout: _dio.options.receiveTimeout,
          ));
      final Response<dynamic> res;
      try {
        res = await plain.post('/auth/refresh', data: {'refresh_token': sent});
      } on DioException catch (e) {
        // A 401 for a token that is no longer the stored one says nothing
        // about whoever is signed in now.
        if (e.response?.statusCode == 401 && await _isStillStored(sent)) {
          return rejected;
        }
        return (outcome: _RenewalOutcome.failed, error: e);
      }

      final newAccess  = res.data['access_token']  as String?;
      final newRefresh = res.data['refresh_token'] as String?;

      if (newAccess == null) return failed;
      // Signed out, or in as someone else, while the answer was on its way.
      if (!await _isStillStored(sent)) return failed;

      await _storage.write(key: AuthKeys.accessToken,  value: newAccess);
      if (newRefresh != null) {
        await _storage.write(key: AuthKeys.refreshToken, value: newRefresh);
      }

      // Keep AuthNotifier in sync
      _ref.read(authProvider.notifier).onTokenRefresh(newAccess);
      return (outcome: _RenewalOutcome.renewed, error: null);
    } catch (_) {
      return failed;
    }
  }

  Future<bool> _isStillStored(String refreshToken) async {
    return await _storage.read(key: AuthKeys.refreshToken) == refreshToken;
  }
}