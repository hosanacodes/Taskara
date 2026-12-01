import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../providers/auth_providers.dart';

// Storage keys — single source of truth, shared with AuthNotifier
abstract class AuthKeys {
  static const accessToken  = 'access_token';
  static const refreshToken = 'refresh_token';
  static const userId       = 'user_id';
}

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

  dio.interceptors.add(_AuthInterceptor(dio: dio, storage: storage, ref: ref));

  return dio;
});

final _secureStorageProvider = Provider<FlutterSecureStorage>((ref) {
  return const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
});

// ── Auth interceptor ──────────────────────────────────────────────────────────

class _AuthInterceptor extends Interceptor {
  _AuthInterceptor({
    required Dio dio,
    required FlutterSecureStorage storage,
    required Ref ref,
  })  : _dio     = dio,
        _storage = storage,
        _ref     = ref;

  final Dio _dio;
  final FlutterSecureStorage _storage;
  final Ref _ref;

  bool _isRefreshing = false;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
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
    if (err.response?.statusCode != 401 || _isRefreshing) {
      handler.next(err);
      return;
    }

    _isRefreshing = true;
    try {
      final refreshed = await _tryRefresh();
      if (refreshed) {
        // Retry the original request with the new token
        final newToken = await _storage.read(key: AuthKeys.accessToken);
        final opts = err.requestOptions;
        opts.headers['Authorization'] = 'Bearer $newToken';
        final response = await _dio.fetch(opts);
        handler.resolve(response);
      } else {
        // Refresh failed — clear tokens, router will redirect to login
        await _storage.delete(key: AuthKeys.accessToken);
        await _storage.delete(key: AuthKeys.refreshToken);
        handler.next(err);
      }
    } catch (_) {
      handler.next(err);
    } finally {
      _isRefreshing = false;
    }
  }

  Future<bool> _tryRefresh() async {
    try {
      final refreshToken = await _storage.read(key: AuthKeys.refreshToken);
      if (refreshToken == null) return false;

      // Use a plain Dio (no interceptors) to avoid infinite loop
      final plain = Dio(BaseOptions(baseUrl: _baseUrl));
      final res   = await plain.post('/auth/refresh', data: {
        'refresh_token': refreshToken,
      });

      final newAccess  = res.data['access_token']  as String?;
      final newRefresh = res.data['refresh_token'] as String?;

      if (newAccess == null) return false;

      await _storage.write(key: AuthKeys.accessToken,  value: newAccess);
      if (newRefresh != null) {
        await _storage.write(key: AuthKeys.refreshToken, value: newRefresh);
      }

      // Keep AuthNotifier in sync
      _ref.read(authProvider.notifier).onTokenRefresh(newAccess);
      return true;
    } catch (_) {
      return false;
    }
  }
}