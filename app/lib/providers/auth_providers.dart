import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../services/api_client.dart';

// ── Secure storage provider ───────────────────────────────────────────────────

final secureStorageProvider = Provider<FlutterSecureStorage>((ref) {
  return const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
});

// ── Google Sign-In provider ───────────────────────────────────────────────────

final googleSignInProvider = Provider<GoogleSignIn>((ref) {
  return GoogleSignIn(
    // Your Android OAuth 2.0 client ID from Google Cloud Console.
    clientId: '223525461744-dun06akcpiepoegjhr8eobaeh8ce3stv.apps.googleusercontent.com',
    scopes: ['email', 'profile'],
  );
});

// ── Auth state ────────────────────────────────────────────────────────────────

enum AuthStatus { loading, authenticated, unauthenticated, guest }

class AuthState {
  final AuthStatus status;
  final String?    userId;
  final String?    accessToken;
  final DateTime?  guestStartedAt;
  final DateTime?  nudgeDismissedAt;

  const AuthState({
    required this.status,
    this.userId,
    this.accessToken,
    this.guestStartedAt,
    this.nudgeDismissedAt,
  });

  const AuthState.loading()
      : status = AuthStatus.loading,
        userId = null,
        accessToken = null,
        guestStartedAt = null,
        nudgeDismissedAt = null;

  const AuthState.unauthenticated()
      : status = AuthStatus.unauthenticated,
        userId = null,
        accessToken = null,
        guestStartedAt = null,
        nudgeDismissedAt = null;

  bool get isAuthenticated => status == AuthStatus.authenticated;
  bool get isGuest         => status == AuthStatus.guest;
  bool get canSync         => isAuthenticated;

  bool get isGuestOver7Days {
    if (guestStartedAt == null) return false;
    return DateTime.now().difference(guestStartedAt!) >= const Duration(days: 7);
  }

  bool get showNudgeBanner {
    if (!isGuest || !isGuestOver7Days) return false;
    if (nudgeDismissedAt == null) return true;
    return DateTime.now().difference(nudgeDismissedAt!) >= const Duration(days: 7);
  }

  AuthState copyWith({
    AuthStatus? status,
    String?     userId,
    String?     accessToken,
    DateTime?   guestStartedAt,
    DateTime?   nudgeDismissedAt,
  }) {
    return AuthState(
      status:           status           ?? this.status,
      userId:           userId           ?? this.userId,
      accessToken:      accessToken      ?? this.accessToken,
      guestStartedAt:   guestStartedAt   ?? this.guestStartedAt,
      nudgeDismissedAt: nudgeDismissedAt ?? this.nudgeDismissedAt,
    );
  }
}

// ── Auth notifier ─────────────────────────────────────────────────────────────

class AuthNotifier extends Notifier<AuthState> {
  static const _accessTokenKey    = 'access_token';
  static const _refreshTokenKey   = 'refresh_token';
  static const _userIdKey         = 'user_id';
  static const _guestModeKey      = 'guest_mode';
  static const _guestStartedAtKey = 'guest_started_at';
  static const _nudgeDismissedKey = 'nudge_dismissed_at';

  FlutterSecureStorage get _storage => ref.read(secureStorageProvider);
  Dio                  get _dio     => ref.read(dioProvider);
  GoogleSignIn         get _google  => ref.read(googleSignInProvider);

  @override
  AuthState build() {
    _init();
    return const AuthState.loading();
  }

  // ── Startup ───────────────────────────────────────────────────────────────

  Future<void> _init() async {
    final storage = ref.read(secureStorageProvider);

    final guestMode = await storage.read(key: _guestModeKey);
    if (guestMode == 'true') {
      final startedAtStr   = await storage.read(key: _guestStartedAtKey);
      final dismissedAtStr = await storage.read(key: _nudgeDismissedKey);
      state = AuthState(
        status:           AuthStatus.guest,
        userId:           'guest',
        guestStartedAt:   startedAtStr   != null ? DateTime.tryParse(startedAtStr)   : null,
        nudgeDismissedAt: dismissedAtStr != null ? DateTime.tryParse(dismissedAtStr) : null,
      );
      return;
    }

    final accessToken = await storage.read(key: _accessTokenKey);
    final userId      = await storage.read(key: _userIdKey);

    if (accessToken != null && userId != null) {
      state = AuthState(
        status:      AuthStatus.authenticated,
        userId:      userId,
        accessToken: accessToken,
      );
    } else {
      state = const AuthState.unauthenticated();
    }
  }

  // ── Google Sign-In ────────────────────────────────────────────────────────

  Future<void> signInWithGoogle() async {
    try {
      final account = await _google.signIn();
      if (account == null) return; // user cancelled

      final googleAuth = await account.authentication;
      final idToken    = googleAuth.idToken;
      if (idToken == null) throw Exception('Google did not return an ID token');

      final response = await _dio.post('/auth/google', data: {'id_token': idToken});
      await _handleTokenResponse(response.data);
    } on DioException catch (e) {
      // Rethrow so the login/register screen catch block can show the error
      throw Exception(_parseDioError(e));
    } catch (e) {
      throw Exception('Sign-in failed. Please try again.');
    }
  }

  // ── Email / Password Login ────────────────────────────────────────────────

  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _dio.post('/auth/login', data: {
        'email':    email,
        'password': password,
      });
      await _handleTokenResponse(response.data);
    } on DioException catch (e) {
      throw Exception(_parseDioError(e));
    }
  }

  // ── Register ──────────────────────────────────────────────────────────────

  Future<void> register({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _dio.post('/auth/register', data: {
        'email':    email,
        'password': password,
      });
      await _handleTokenResponse(response.data);
    } on DioException catch (e) {
      throw Exception(_parseDioError(e));
    }
  }

  // ── Token handling ────────────────────────────────────────────────────────

  Future<void> onLoginSuccess({
    required String userId,
    required String accessToken,
    required String refreshToken,
  }) async {
    await _storage.write(key: _accessTokenKey,  value: accessToken);
    await _storage.write(key: _refreshTokenKey, value: refreshToken);
    await _storage.write(key: _userIdKey,       value: userId);
    await _storage.delete(key: _guestModeKey);
    await _storage.delete(key: _guestStartedAtKey);
    await _storage.delete(key: _nudgeDismissedKey);

    state = AuthState(
      status:      AuthStatus.authenticated,
      userId:      userId,
      accessToken: accessToken,
    );
  }

  Future<void> onTokenRefresh(String newAccessToken) async {
    await _storage.write(key: _accessTokenKey, value: newAccessToken);
    state = state.copyWith(accessToken: newAccessToken);
  }

  Future<String?> getRefreshToken() {
    return _storage.read(key: _refreshTokenKey);
  }

  // ── Guest mode ────────────────────────────────────────────────────────────

  Future<void> continueAsGuest() async {
    final now = DateTime.now();
    await _storage.write(key: _guestModeKey,      value: 'true');
    await _storage.write(key: _guestStartedAtKey, value: now.toIso8601String());
    state = AuthState(
      status:         AuthStatus.guest,
      userId:         'guest',
      guestStartedAt: now,
    );
  }

  Future<void> dismissNudge() async {
    final now = DateTime.now();
    await _storage.write(key: _nudgeDismissedKey, value: now.toIso8601String());
    state = state.copyWith(nudgeDismissedAt: now);
  }

  // ── Sign out ──────────────────────────────────────────────────────────────

  Future<void> signOut() async {
    await _storage.deleteAll();
    try { await _google.signOut(); } catch (_) {}
    state = const AuthState.unauthenticated();
  }

  // ── Private helpers ───────────────────────────────────────────────────────

  Future<void> _handleTokenResponse(Map<String, dynamic> data) async {
    final accessToken  = data['access_token']  as String?;
    final refreshToken = data['refresh_token'] as String?;

    if (accessToken == null || refreshToken == null) {
      throw Exception('Invalid response from server');
    }

    final userId = _decodeUserIdFromJwt(accessToken) ?? 'unknown';
    await onLoginSuccess(
      userId:       userId,
      accessToken:  accessToken,
      refreshToken: refreshToken,
    );
  }

  /// Extracts the `sub` claim from a JWT without any extra packages.
  String? _decodeUserIdFromJwt(String token) {
    try {
      final parts   = token.split('.');
      if (parts.length != 3) return null;
      var payload   = parts[1];
      // Pad base64url to a multiple of 4, convert to standard base64
      payload = payload
          .padRight((payload.length + 3) ~/ 4 * 4, '=')
          .replaceAll('-', '+')
          .replaceAll('_', '/');
      final decoded = Uri.decodeFull(
        String.fromCharCodes(base64Decode(payload)),
      );
      final match = RegExp(r'"sub"\s*:\s*"([^"]+)"').firstMatch(decoded);
      return match?.group(1);
    } catch (_) {
      return null;
    }
  }

  String _parseDioError(DioException e) {
    final data = e.response?.data;
    if (data is Map && data['detail'] != null) return data['detail'].toString();
    return switch (e.response?.statusCode) {
      400 => 'Please check your details and try again.',
      401 => 'Incorrect email or password.',
      409 => 'An account with this email already exists.',
      _   => 'Connection failed. Check your internet and try again.',
    };
  }
}

// ── Providers ─────────────────────────────────────────────────────────────────

final authProvider      = NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);
final authStateProvider = authProvider;

final currentUserIdProvider = Provider<String?>((ref) {
  return ref.watch(authProvider).userId;
});