import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

// ── Secure storage provider ───────────────────────────────────────────────────

/// Singleton FlutterSecureStorage instance.
/// Used to store and retrieve JWT tokens securely via Android Keystore.
final secureStorageProvider = Provider<FlutterSecureStorage>((ref) {
  return const FlutterSecureStorage();
});

// ── Auth state ────────────────────────────────────────────────────────────────

/// Represents the current authentication state of the app.
enum AuthStatus {
  /// App is checking stored tokens on launch — show splash/loading
  loading,

  /// User is authenticated — show main app
  authenticated,

  /// No valid tokens found — show login screen
  unauthenticated,

  /// User chose to use the app without an account — local only
  guest,
}

/// Holds auth state and the current user ID.
class AuthState {
  final AuthStatus status;
  final String? userId;
  final String? accessToken;

  const AuthState({
    required this.status,
    this.userId,
    this.accessToken,
  });

  const AuthState.loading()
      : status = AuthStatus.loading,
        userId = null,
        accessToken = null;

  const AuthState.unauthenticated()
      : status = AuthStatus.unauthenticated,
        userId = null,
        accessToken = null;

  const AuthState.guest()
      : status = AuthStatus.guest,
        userId = 'guest',
        accessToken = null;

  bool get isAuthenticated => status == AuthStatus.authenticated;
  bool get isGuest => status == AuthStatus.guest;
  bool get canSync => isAuthenticated;
}

// ── Auth notifier ─────────────────────────────────────────────────────────────

/// Manages authentication state — reads tokens from secure storage on
/// startup and exposes sign-in / sign-out / guest mode actions.
///
/// The actual HTTP calls (Google OAuth, email login) are handled by
/// AuthService in Step 9. This notifier will call that service.
/// For now it handles token storage and state transitions.
class AuthNotifier extends Notifier<AuthState> {
  static const _accessTokenKey = 'access_token';
  static const _refreshTokenKey = 'refresh_token';
  static const _userIdKey = 'user_id';
  static const _guestModeKey = 'guest_mode';

  FlutterSecureStorage get _storage => ref.read(secureStorageProvider);

  @override
  AuthState build() {
    // Kick off async init — state starts as loading.
    _init();
    return const AuthState.loading();
  }

  /// Called on startup — checks secure storage for existing tokens.
  Future<void> _init() async {
    final storage = ref.read(secureStorageProvider);

    final guestMode = await storage.read(key: _guestModeKey);
    if (guestMode == 'true') {
      state = const AuthState.guest();
      return;
    }

    final accessToken = await storage.read(key: _accessTokenKey);
    final userId = await storage.read(key: _userIdKey);

    if (accessToken != null && userId != null) {
      state = AuthState(
        status: AuthStatus.authenticated,
        userId: userId,
        accessToken: accessToken,
      );
    } else {
      state = const AuthState.unauthenticated();
    }
  }

  /// Called by AuthService after a successful login.
  /// Stores tokens securely and updates state.
  Future<void> onLoginSuccess({
    required String userId,
    required String accessToken,
    required String refreshToken,
  }) async {
    await _storage.write(key: _accessTokenKey, value: accessToken);
    await _storage.write(key: _refreshTokenKey, value: refreshToken);
    await _storage.write(key: _userIdKey, value: userId);
    await _storage.delete(key: _guestModeKey);

    state = AuthState(
      status: AuthStatus.authenticated,
      userId: userId,
      accessToken: accessToken,
    );
  }

  /// Updates the access token after a silent refresh.
  Future<void> onTokenRefresh(String newAccessToken) async {
    await _storage.write(key: _accessTokenKey, value: newAccessToken);
    state = AuthState(
      status: AuthStatus.authenticated,
      userId: state.userId,
      accessToken: newAccessToken,
    );
  }

  /// Enter guest mode — app works fully offline with no account.
  Future<void> continueAsGuest() async {
    await _storage.write(key: _guestModeKey, value: 'true');
    state = const AuthState.guest();
  }

  /// Sign out — clears all stored tokens and returns to login.
  Future<void> signOut() async {
    await _storage.deleteAll();
    state = const AuthState.unauthenticated();
  }

  /// Get the stored refresh token — used by AuthService for silent refresh.
  Future<String?> getRefreshToken() {
    return _storage.read(key: _refreshTokenKey);
  }

  // ── Stubs — implemented in Step 10 (auth_service.dart) ───────────────────

  /// Sign in with Google OAuth.
  /// Full implementation wired in Step 10 via AuthService.
  Future<void> signInWithGoogle() async {
    throw UnimplementedError('signInWithGoogle: implement in Step 10');
  }

  /// Sign in with email and password.
  /// Full implementation wired in Step 10 via AuthService.
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    throw UnimplementedError('signInWithEmail: implement in Step 10');
  }

  /// Register a new account with email and password.
  /// Full implementation wired in Step 10 via AuthService.
  Future<void> register({
    required String email,
    required String password,
  }) async {
    throw UnimplementedError('register: implement in Step 10');
  }
}

/// The auth state provider — watched by the router to decide
/// which screen to show (login vs main app vs loading).
final authProvider = NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);

/// Alias used by screens and the router.
/// Both names point to the same provider instance.
final authStateProvider = authProvider;

/// Convenience provider — just the current user ID.
/// Returns 'guest' in guest mode, null if unauthenticated.
final currentUserIdProvider = Provider<String?>((ref) {
  return ref.watch(authProvider).userId;
});