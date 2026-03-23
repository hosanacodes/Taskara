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

/// The Google Sign-In instance.
/// Flutter uses this SDK only to get the ID token from Google.
/// The actual user creation / JWT issuing is done by your FastAPI backend.
final googleSignInProvider = Provider<GoogleSignIn>((ref) {
  return GoogleSignIn(
    // Your Android OAuth 2.0 client ID from Google Cloud Console.
    // Format: XXXXXXXXXX-xxxx.apps.googleusercontent.com
    // Found at: console.cloud.google.com → APIs & Services → Credentials
    clientId: 'YOUR_GOOGLE_CLIENT_ID.apps.googleusercontent.com',
    scopes: ['email', 'profile'],
  );
});

// ── Auth state ────────────────────────────────────────────────────────────────

enum AuthStatus { loading, authenticated, unauthenticated, guest }

class AuthState {
  final AuthStatus status;
  final String? userId;
  final String? accessToken;
  final DateTime? guestStartedAt;
  final DateTime? nudgeDismissedAt;

  /// Set during sign-in so the UI can show a loading overlay.
  final bool isLoading;

  /// Set if the last sign-in attempt failed.
  final String? errorMessage;

  const AuthState({
    required this.status,
    this.userId,
    this.accessToken,
    this.guestStartedAt,
    this.nudgeDismissedAt,
    this.isLoading  = false,
    this.errorMessage,
  });

  const AuthState.loading()
      : status = AuthStatus.loading,
        userId = null,
        accessToken = null,
        guestStartedAt = null,
        nudgeDismissedAt = null,
        isLoading = false,
        errorMessage = null;

  const AuthState.unauthenticated()
      : status = AuthStatus.unauthenticated,
        userId = null,
        accessToken = null,
        guestStartedAt = null,
        nudgeDismissedAt = null,
        isLoading = false,
        errorMessage = null;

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
    String? userId,
    String? accessToken,
    DateTime? guestStartedAt,
    DateTime? nudgeDismissedAt,
    bool? isLoading,
    String? errorMessage,
  }) {
    return AuthState(
      status:           status           ?? this.status,
      userId:           userId           ?? this.userId,
      accessToken:      accessToken      ?? this.accessToken,
      guestStartedAt:   guestStartedAt   ?? this.guestStartedAt,
      nudgeDismissedAt: nudgeDismissedAt ?? this.nudgeDismissedAt,
      isLoading:        isLoading        ?? this.isLoading,
      errorMessage:     errorMessage,   // always replace (null clears it)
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

  FlutterSecureStorage get _storage  => ref.read(secureStorageProvider);
  Dio                  get _dio      => ref.read(dioProvider);
  GoogleSignIn         get _google   => ref.read(googleSignInProvider);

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
  //
  // Flow:
  //   1. Google SDK opens the consent screen on device
  //   2. Google returns an ID token (proves the user is who they say they are)
  //   3. We send that ID token to POST /auth/google on your FastAPI backend
  //   4. FastAPI verifies it with Google, creates/finds the user, returns JWTs
  //   5. We store the JWTs and update state

  Future<void> signInWithGoogle() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final account = await _google.signIn();
      if (account == null) {
        // User cancelled the picker
        state = state.copyWith(isLoading: false);
        return;
      }

      final googleAuth = await account.authentication;
      final idToken    = googleAuth.idToken;
      if (idToken == null) throw Exception('Google did not return an ID token');

      // Send to your FastAPI backend
      final response = await _dio.post('/auth/google', data: {
        'id_token': idToken,
      });

      await _handleTokenResponse(response.data);
    } on DioException catch (e) {
      state = state.copyWith(
        isLoading:    false,
        errorMessage: _parseDioError(e),
      );
    } catch (e) {
      state = state.copyWith(
        isLoading:    false,
        errorMessage: 'Sign-in failed. Please try again.',
      );
    }
  }

  // ── Email / Password Login ────────────────────────────────────────────────
  //
  // Calls POST /auth/login on your FastAPI backend.
  // Backend verifies the password hash and returns JWTs.

  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final response = await _dio.post('/auth/login', data: {
        'email':    email,
        'password': password,
      });
      await _handleTokenResponse(response.data);
    } on DioException catch (e) {
      state = state.copyWith(
        isLoading:    false,
        errorMessage: _parseDioError(e),
      );
    }
  }

  // ── Register ──────────────────────────────────────────────────────────────
  //
  // Calls POST /auth/register on your FastAPI backend.
  // Backend creates the account and returns JWTs immediately (no verify email in v1).

  Future<void> register({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final response = await _dio.post('/auth/register', data: {
        'email':    email,
        'password': password,
      });
      await _handleTokenResponse(response.data);
    } on DioException catch (e) {
      state = state.copyWith(
        isLoading:    false,
        errorMessage: _parseDioError(e),
      );
    }
  }

  // ── Token handling ────────────────────────────────────────────────────────

  /// Called by all three auth methods — stores tokens and flips state.
  /// Also called externally after a silent refresh.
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

  /// Called by the Dio interceptor after a silent token refresh.
  Future<void> onTokenRefresh(String newAccessToken) async {
    await _storage.write(key: _accessTokenKey, value: newAccessToken);
    state = state.copyWith(accessToken: newAccessToken);
  }

  /// Get the stored refresh token — used by the Dio interceptor.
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

  /// Parses the token response from any of the three auth endpoints.
  /// All three return the same shape: { access_token, refresh_token, token_type }.
  /// The backend doesn't currently return user_id in the token response,
  /// so we decode it from the JWT payload (middle segment, base64).
  Future<void> _handleTokenResponse(Map<String, dynamic> data) async {
    final accessToken  = data['access_token']  as String?;
    final refreshToken = data['refresh_token'] as String?;

    if (accessToken == null || refreshToken == null) {
      state = state.copyWith(
        isLoading:    false,
        errorMessage: 'Invalid response from server',
      );
      return;
    }

    // Decode user ID from JWT payload (no library needed — just base64)
    final userId = _decodeUserIdFromJwt(accessToken) ?? 'unknown';

    await onLoginSuccess(
      userId:       userId,
      accessToken:  accessToken,
      refreshToken: refreshToken,
    );
  }

  /// Extracts the `sub` claim from a JWT without a library.
  /// JWT structure: header.payload.signature (base64url encoded)
  String? _decodeUserIdFromJwt(String token) {
    try {
      final parts   = token.split('.');
      if (parts.length != 3) return null;
      final payload = parts[1];
      // Base64url → base64 (pad to multiple of 4)
      final padded  = payload.padRight((payload.length + 3) ~/ 4 * 4, '=')
          .replaceAll('-', '+')
          .replaceAll('_', '/');
      final decoded = String.fromCharCodes(
        Uri.decodeFull(padded).codeUnits,
      );
      // Simple extraction of "sub" without dart:convert to keep import clean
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