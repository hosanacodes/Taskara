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

  /// When the user first tapped "Continue as Guest".
  /// Persists across app restarts via secure storage.
  final DateTime? guestStartedAt;

  /// When the user last dismissed the backup nudge banner.
  /// Banner re-appears after another 7 days.
  final DateTime? nudgeDismissedAt;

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

  // ── Derived booleans ──────────────────────────────────────────────────────

  bool get isAuthenticated => status == AuthStatus.authenticated;
  bool get isGuest         => status == AuthStatus.guest;
  bool get canSync         => isAuthenticated;

  /// True once the guest has been using the app for 7+ days.
  bool get isGuestOver7Days {
    if (guestStartedAt == null) return false;
    return DateTime.now().difference(guestStartedAt!) >= const Duration(days: 7);
  }

  /// True when the nudge banner should be visible on the dashboard.
  ///
  /// Conditions (all must be true):
  ///   - user is a guest
  ///   - 7+ days since they chose guest mode
  ///   - never dismissed, OR dismissed 7+ days ago
  bool get showNudgeBanner {
    if (!isGuest || !isGuestOver7Days) return false;
    if (nudgeDismissedAt == null) return true;
    return DateTime.now().difference(nudgeDismissedAt!) >= const Duration(days: 7);
  }

  // ── copyWith ──────────────────────────────────────────────────────────────

  AuthState copyWith({
    AuthStatus? status,
    String? userId,
    String? accessToken,
    DateTime? guestStartedAt,
    DateTime? nudgeDismissedAt,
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

/// Manages authentication state — reads tokens from secure storage on
/// startup and exposes sign-in / sign-out / guest mode actions.
///
/// The actual HTTP calls (Google OAuth, email login) are handled by
/// AuthService in Step 10. This notifier handles token storage and
/// state transitions.
class AuthNotifier extends Notifier<AuthState> {
  static const _accessTokenKey    = 'access_token';
  static const _refreshTokenKey   = 'refresh_token';
  static const _userIdKey         = 'user_id';
  static const _guestModeKey      = 'guest_mode';
  static const _guestStartedAtKey = 'guest_started_at';
  static const _nudgeDismissedKey = 'nudge_dismissed_at';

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
      // Read guest-specific timestamps so the timer survives app restarts.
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

  /// Called by AuthService after a successful login.
  /// Stores tokens securely and updates state.
  Future<void> onLoginSuccess({
    required String userId,
    required String accessToken,
    required String refreshToken,
  }) async {
    await _storage.write(key: _accessTokenKey,    value: accessToken);
    await _storage.write(key: _refreshTokenKey,   value: refreshToken);
    await _storage.write(key: _userIdKey,         value: userId);
    // Clear all guest data — they now have a real account.
    await _storage.delete(key: _guestModeKey);
    await _storage.delete(key: _guestStartedAtKey);
    await _storage.delete(key: _nudgeDismissedKey);

    state = AuthState(
      status:      AuthStatus.authenticated,
      userId:      userId,
      accessToken: accessToken,
    );
  }

  /// Updates the access token after a silent refresh.
  Future<void> onTokenRefresh(String newAccessToken) async {
    await _storage.write(key: _accessTokenKey, value: newAccessToken);
    state = state.copyWith(accessToken: newAccessToken);
  }

  /// Enter guest mode — records the current timestamp so the 7-day
  /// nudge timer starts from the exact moment the user chose guest mode.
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

  /// Dismiss the nudge banner for 7 days.
  /// Writes the dismissal timestamp to storage so it survives restarts.
  Future<void> dismissNudge() async {
    final now = DateTime.now();
    await _storage.write(key: _nudgeDismissedKey, value: now.toIso8601String());
    state = state.copyWith(nudgeDismissedAt: now);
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