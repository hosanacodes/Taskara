import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../repositories/account_repository.dart';
import '../services/api_client.dart';
import '../services/reminder_scheduler.dart';
import 'category_providers.dart';
import 'notification_providers.dart' show sharedPreferencesProvider;
import 'task_providers.dart' show appDatabaseProvider;

// ── Secure storage provider ───────────────────────────────────────────────────

final secureStorageProvider = Provider<FlutterSecureStorage>((ref) {
  return const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
});

// ── Google Sign-In provider ───────────────────────────────────────────────────

final googleSignInProvider = Provider<GoogleSignIn>((ref) {
  return GoogleSignIn(
    // serverClientId must be the WEB client ID — this tells Google to return
    // an ID token that the FastAPI backend can verify via POST /auth/google.
    // Do NOT use the Android client ID here — that causes ApiException error 10.
    serverClientId: '223525461744-8en93cosjm02kp6ekvqr7ndtffjccebm.apps.googleusercontent.com',
    scopes: ['email', 'profile'],
  );
});

// ── Auth state ────────────────────────────────────────────────────────────────

enum AuthStatus { loading, authenticated, unauthenticated, guest }

class AuthState {
  final AuthStatus status;
  final String?    userId;
  final String?    accessToken;
  final String?    displayName;
  final String?    email;
  final DateTime?  guestStartedAt;
  final DateTime?  nudgeDismissedAt;

  const AuthState({
    required this.status,
    this.userId,
    this.accessToken,
    this.displayName,
    this.email,
    this.guestStartedAt,
    this.nudgeDismissedAt,
  });

  const AuthState.loading()
      : status = AuthStatus.loading,
        userId = null,
        accessToken = null,
        displayName = null,
        email = null,
        guestStartedAt = null,
        nudgeDismissedAt = null;

  const AuthState.unauthenticated()
      : status = AuthStatus.unauthenticated,
        userId = null,
        accessToken = null,
        displayName = null,
        email = null,
        guestStartedAt = null,
        nudgeDismissedAt = null;

  bool get isAuthenticated => status == AuthStatus.authenticated;
  bool get isGuest         => status == AuthStatus.guest;
  bool get canSync         => isAuthenticated;

  /// Best available display label — name → email → userId (if not a UUID) → dash.
  String get displayLabel {
    if (displayName != null && displayName!.isNotEmpty) return displayName!;
    if (email != null && email!.isNotEmpty) return email!;
    // Don't surface raw UUIDs to the user
    final id = userId;
    if (id == null) return '—';
    final isUuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    ).hasMatch(id);
    return isUuid ? '—' : id;
  }

  /// First character for the avatar, uppercased.
  String get avatarInitial {
    final src = displayName ?? email;
    if (src != null && src.isNotEmpty) return src.substring(0, 1).toUpperCase();
    return '?';
  }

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
    String?     displayName,
    String?     email,
    DateTime?   guestStartedAt,
    DateTime?   nudgeDismissedAt,
  }) {
    return AuthState(
      status:           status           ?? this.status,
      userId:           userId           ?? this.userId,
      accessToken:      accessToken      ?? this.accessToken,
      displayName:      displayName      ?? this.displayName,
      email:            email            ?? this.email,
      guestStartedAt:   guestStartedAt   ?? this.guestStartedAt,
      nudgeDismissedAt: nudgeDismissedAt ?? this.nudgeDismissedAt,
    );
  }
}

// ── Account repository provider ───────────────────────────────────────────────

/// What deleting an account removes from this phone.
final accountRepositoryProvider = Provider<AccountRepository>((ref) {
  return AccountRepository(
    ref.read(appDatabaseProvider),
    ref.read(sharedPreferencesProvider),
  );
});

// ── Auth failure ──────────────────────────────────────────────────────────────

/// A sign-in, register or delete-account request that failed, with the message
/// to show.
class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

// ── Auth notifier ─────────────────────────────────────────────────────────────

class AuthNotifier extends Notifier<AuthState> {
  static const _accessTokenKey    = 'access_token';
  static const _refreshTokenKey   = 'refresh_token';
  static const _userIdKey         = 'user_id';
  static const _displayNameKey    = 'display_name';
  static const _emailKey          = 'email';
  static const _guestModeKey      = 'guest_mode';
  static const _guestStartedAtKey = 'guest_started_at';
  static const _nudgeDismissedKey = 'nudge_dismissed_at';
  // Kept through sign-out: a device gets the guest's categories once.
  static const _guestDefaultsKey  = 'guest_defaults_created';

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
    final displayName = await storage.read(key: _displayNameKey);
    final email       = await storage.read(key: _emailKey);

    if (accessToken != null && userId != null) {
      state = AuthState(
        status:      AuthStatus.authenticated,
        userId:      userId,
        accessToken: accessToken,
        displayName: displayName,
        email:       email,
      );
    } else {
      state = const AuthState.unauthenticated();
    }
  }

  // ── Google Sign-In ────────────────────────────────────────────────────────

  /// Signs in with Google. Returns true when the server brought back an account
  /// that was deleted and still within its grace period, and false otherwise,
  /// also when the person closed Google's account chooser and nothing happened.
  Future<bool> signInWithGoogle() async {
    try {
      final account = await _google.signIn();
      if (account == null) return false; // user cancelled

      final googleAuth = await account.authentication;
      final idToken    = googleAuth.idToken;
      if (idToken == null) throw Exception('Google did not return an ID token');

      final response = await _dio.post('/auth/google', data: {'id_token': idToken});
      return await _handleTokenResponse(
        response.data,
        displayName: account.displayName,
        email:       account.email,
      );
    } on DioException catch (e) {
      throw Exception(_parseDioError(e));
    } catch (e) {
      throw Exception('Sign-in failed. Please try again.');
    }
  }

  // ── Email / Password Login ────────────────────────────────────────────────

  /// Signs in with an email and password. Returns true when the server brought
  /// back an account that was deleted and still within its grace period.
  Future<bool> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _dio.post('/auth/login', data: {
        'email':    email,
        'password': password,
      });
      return await _handleTokenResponse(response.data, email: email);
    } on DioException catch (e) {
      throw AuthFailure(_parseDioError(e));
    }
  }

  // ── Register ──────────────────────────────────────────────────────────────

  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    try {
      final response = await _dio.post('/auth/register', data: {
        'name':     name.trim(),
        'email':    email,
        'password': password,
      });
      await _handleTokenResponse(response.data, email: email);
    } on DioException catch (e) {
      throw AuthFailure(_parseDioError(e));
    }
  }

  // ── Token handling ────────────────────────────────────────────────────────

  Future<void> onLoginSuccess({
    required String userId,
    required String accessToken,
    required String refreshToken,
    String? displayName,
    String? email,
  }) async {
    await _storage.write(key: _accessTokenKey,  value: accessToken);
    await _storage.write(key: _refreshTokenKey, value: refreshToken);
    await _storage.write(key: _userIdKey,       value: userId);
    // With no name, drop any stored one: it would be an earlier account's.
    if (displayName != null) {
      await _storage.write(key: _displayNameKey, value: displayName);
    } else {
      await _storage.delete(key: _displayNameKey);
    }
    if (email != null)       await _storage.write(key: _emailKey,       value: email);
    await _storage.delete(key: _guestModeKey);
    await _storage.delete(key: _guestStartedAtKey);
    await _storage.delete(key: _nudgeDismissedKey);

    state = AuthState(
      status:      AuthStatus.authenticated,
      userId:      userId,
      accessToken: accessToken,
      displayName: displayName,
      email:       email,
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
    await _createGuestDefaults();
    state = AuthState(
      status:         AuthStatus.guest,
      userId:         'guest',
      guestStartedAt: now,
    );
  }

  /// Gives the guest the default categories the first time guest mode starts
  /// on this device, and never again: a guest who deletes them does not get
  /// them back. An account's own come from the server.
  Future<void> _createGuestDefaults() async {
    try {
      if (await _storage.read(key: _guestDefaultsKey) != null) return;
      await ref.read(categoryRepositoryProvider).createDefaultCategories('guest');
      await _storage.write(key: _guestDefaultsKey, value: 'true');
    } catch (_) {
      // Guest mode starts without them; the next start tries again.
    }
  }

  Future<void> dismissNudge() async {
    final now = DateTime.now();
    await _storage.write(key: _nudgeDismissedKey, value: now.toIso8601String());
    state = state.copyWith(nudgeDismissedAt: now);
  }

  // ── Sign out ──────────────────────────────────────────────────────────────

  Future<void> signOut() async {
    for (final key in [
      _accessTokenKey,
      _refreshTokenKey,
      _userIdKey,
      _displayNameKey,
      _emailKey,
      _guestModeKey,
      _guestStartedAtKey,
      _nudgeDismissedKey,
    ]) {
      try { await _storage.delete(key: key); } catch (_) {}
    }
    // Do NOT call _google.signOut() here — it corrupts the GoogleSignIn
    // instance state on Android and causes ApiException error 10 on the
    // next signIn() call. Clearing local tokens is sufficient.
    state = const AuthState.unauthenticated();
  }

  // ── Delete account ────────────────────────────────────────────────────────

  static const _deleteFailedMessage = 'Could not delete your account. Try again.';

  /// Deletes the signed-in account. The server keeps it for a grace period,
  /// during which signing in brings it back. Once it has answered, this phone
  /// forgets the account: its reminders are cancelled, its tasks and the rest
  /// of its data are removed, and the person is signed out as by [signOut].
  ///
  /// If the server cannot be reached, or does not accept the request, nothing
  /// changes: the person stays signed in with everything in place, and this
  /// throws an [AuthFailure] with the message to show.
  ///
  /// Once the server has accepted the request, the sign-out always happens,
  /// even if removing the data fails: the account is gone, and staying signed
  /// in to it would only fail. Rows left behind belong to no signed-in user,
  /// and are logged.
  Future<void> deleteAccount() async {
    final userId = state.userId;
    if (!state.isAuthenticated || userId == null) {
      throw const AuthFailure(_deleteFailedMessage);
    }

    try {
      await _dio.delete('/auth/account');
    } catch (error) {
      debugPrint('Deleting the account failed: $error');
      throw const AuthFailure(_deleteFailedMessage);
    }

    // A reminder for a task that is gone must not outlive it.
    await ref.read(reminderSchedulerProvider).cancelAll();
    try {
      await ref.read(accountRepositoryProvider).removeLocalAccountData(userId);
    } catch (error) {
      debugPrint("Removing the deleted account's data failed: $error");
    }
    await signOut();
  }

  // ── Private helpers ───────────────────────────────────────────────────────

  /// Signs in with the tokens in [data]. Returns whether the server says it
  /// restored the account: the response's optional `restored` flag.
  Future<bool> _handleTokenResponse(
    Map<String, dynamic> data, {
    String? displayName,
    String? email,
  }) async {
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
      // A name the device already has (Google's) is kept; the server's is
      // used when the device has none.
      displayName:  _nameOrNull(displayName) ?? _nameOrNull(data['name']),
      email:        email,
    );
    return data['restored'] == true;
  }

  /// [value] trimmed, or null when it is not a name.
  static String? _nameOrNull(Object? value) {
    if (value is! String) return null;
    final name = value.trim();
    return name.isEmpty ? null : name;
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
    // The server's own errors carry a sentence; validation errors carry a list.
    if (data is Map && data['detail'] is String) return data['detail'] as String;
    return switch (e.response?.statusCode) {
      400 || 422 => 'Please check your details and try again.',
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