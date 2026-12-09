import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskara/repositories/sync_repository.dart';
import 'auth_providers.dart';
import 'task_providers.dart';
import '../services/sync_service.dart';

// ── Repository provider ───────────────────────────────────────────────────────

final syncRepositoryProvider = Provider<SyncRepository>((ref) {
  return SyncRepository(ref.read(appDatabaseProvider));
});

// ── Sync status ───────────────────────────────────────────────────────────────

enum SyncStatus { idle, syncing, offline, error }

class SyncState {
  final SyncStatus status;
  final DateTime?  lastSyncedAt;
  final String?    errorMessage;
  final int        pendingCount;

  const SyncState({
    required this.status,
    this.lastSyncedAt,
    this.errorMessage,
    this.pendingCount = 0,
  });

  const SyncState.idle({DateTime? lastSyncedAt, int pendingCount = 0})
      : status       = SyncStatus.idle,
        lastSyncedAt = lastSyncedAt,
        errorMessage = null,
        pendingCount = pendingCount;

  // Syncing, offline and error keep the time of the last sync that worked, so
  // that it changes only when a sync succeeds.
  const SyncState.syncing({this.lastSyncedAt})
      : status       = SyncStatus.syncing,
        errorMessage = null,
        pendingCount = 0;

  const SyncState.offline({this.lastSyncedAt})
      : status       = SyncStatus.offline,
        errorMessage = null,
        pendingCount = 0;

  const SyncState.error(String message, {this.lastSyncedAt})
      : status       = SyncStatus.error,
        errorMessage = message,
        pendingCount = 0;

  String get lastSyncedLabel {
    if (lastSyncedAt == null) return 'Never';
    final diff = DateTime.now().difference(lastSyncedAt!);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24)   return '${diff.inHours} hours ago';
    return '${diff.inDays} days ago';
  }
}

// ── Sync notifier ─────────────────────────────────────────────────────────────

class SyncNotifier extends Notifier<SyncState> {
  @override
  SyncState build() {
    // Signing out sends the status back to where it started, so that the next
    // account does not show this one's last backup. It listens instead of
    // watching: a watch would rebuild, and so reset, on every change of the
    // auth state, a refreshed token included.
    ref.listen<AuthState>(authProvider, (previous, next) {
      if (next.status == AuthStatus.unauthenticated &&
          previous?.status != AuthStatus.unauthenticated) {
        state = const SyncState.idle();
      }
    });
    return const SyncState.idle();
  }

  // ── State setters (called internally + by SyncService) ───────────────────

  void setSyncing() {
    state = SyncState.syncing(lastSyncedAt: state.lastSyncedAt);
  }

  void setOffline() {
    state = SyncState.offline(lastSyncedAt: state.lastSyncedAt);
  }

  void setError(String message) {
    state = SyncState.error(message, lastSyncedAt: state.lastSyncedAt);
  }

  void setIdle({int pendingCount = 0}) {
    state = SyncState.idle(
      lastSyncedAt: DateTime.now(),
      pendingCount: pendingCount,
    );
  }

  // ── Actions (called from main.dart and Settings screen) ──────────────────

  /// Called once after the user authenticates.
  /// Starts the connectivity listener, runs delta sync, then flushes queue.
  Future<void> initialise() async {
    setSyncing();
    final userId = _signedInUserId();
    if (userId == null) {
      setError(_signInMessage);
      return;
    }
    try {
      _apply(await ref.read(syncServiceProvider).initialise(userId));
    } catch (_) {
      setError('Sync failed on startup');
    }
  }

  /// Manual sync — triggered by pull-to-refresh or "Sync now" in Settings.
  Future<void> sync() async {
    if (state.status == SyncStatus.syncing) return;
    setSyncing();
    final userId = _signedInUserId();
    if (userId == null) {
      setError(_signInMessage);
      return;
    }
    try {
      _apply(await ref.read(syncServiceProvider).sync(userId));
    } catch (_) {
      setError('Sync failed — tap to retry');
    }
  }

  static const _signInMessage = 'Sign in to sync';

  /// The signed-in user's id, or null for guests and signed-out users.
  String? _signedInUserId() {
    final auth = ref.read(authProvider);
    final userId = auth.userId;
    if (!auth.canSync || userId == null || userId.isEmpty) return null;
    return userId;
  }

  /// Maps the service's real result to the state screens read.
  void _apply(ServiceSyncResult result) {
    switch (result) {
      case ServiceSyncResult.synced:
        setIdle();
      case ServiceSyncResult.offline:
        setOffline();
      case ServiceSyncResult.error:
        setError('Sync failed — tap to retry');
    }
  }
}

final syncStatusProvider =
    NotifierProvider<SyncNotifier, SyncState>(SyncNotifier.new);

final pendingSyncCountProvider = FutureProvider<int>((ref) {
  return ref.read(syncRepositoryProvider).getPendingCount();
});