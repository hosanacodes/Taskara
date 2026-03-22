import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskara/repositories/sync_repository.dart';
import 'task_providers.dart';

// ── Repository provider ───────────────────────────────────────────────────────

/// SyncRepository instance.
final syncRepositoryProvider = Provider<SyncRepository>((ref) {
  return SyncRepository(ref.read(appDatabaseProvider));
});

// ── Sync status ───────────────────────────────────────────────────────────────

/// The current sync status — shown in the app bar sync icon.
enum SyncStatus {
  /// No pending items, last sync was successful
  idle,

  /// Actively pushing items to the backend
  syncing,

  /// Device has no internet connection
  offline,

  /// Last sync attempt failed
  error,
}

/// Holds sync status and metadata for display in the app bar.
class SyncState {
  final SyncStatus status;
  final DateTime? lastSyncedAt;
  final String? errorMessage;
  final int pendingCount;

  const SyncState({
    required this.status,
    this.lastSyncedAt,
    this.errorMessage,
    this.pendingCount = 0,
  });

  const SyncState.idle({DateTime? lastSyncedAt, int pendingCount = 0})
      : status = SyncStatus.idle,
        lastSyncedAt = lastSyncedAt,
        errorMessage = null,
        pendingCount = pendingCount;

  const SyncState.syncing()
      : status = SyncStatus.syncing,
        lastSyncedAt = null,
        errorMessage = null,
        pendingCount = 0;

  const SyncState.offline()
      : status = SyncStatus.offline,
        lastSyncedAt = null,
        errorMessage = null,
        pendingCount = 0;

  const SyncState.error(String message)
      : status = SyncStatus.error,
        lastSyncedAt = null,
        errorMessage = message,
        pendingCount = 0;

  /// Human-readable label for Settings screen "Last synced" row.
  String get lastSyncedLabel {
    if (lastSyncedAt == null) return 'Never';
    final diff = DateTime.now().difference(lastSyncedAt!);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} hours ago';
    return '${diff.inDays} days ago';
  }
}

// ── Sync notifier ─────────────────────────────────────────────────────────────

/// Manages sync status state.
/// The SyncService calls methods on this notifier to
/// update the UI as sync progresses.
class SyncNotifier extends StateNotifier<SyncState> {
  SyncNotifier() : super(const SyncState.idle());

  void setSyncing() => state = const SyncState.syncing();

  void setOffline() => state = const SyncState.offline();

  void setError(String message) => state = SyncState.error(message);

  void setIdle({int pendingCount = 0}) {
    state = SyncState.idle(
      lastSyncedAt: DateTime.now(),
      pendingCount: pendingCount,
    );
  }
}

/// The sync status provider — watched by the app bar sync icon
/// and the Settings screen "Last synced" row.
final syncStatusProvider =
    StateNotifierProvider<SyncNotifier, SyncState>((ref) {
  return SyncNotifier();
});

/// Count of pending sync queue items — shown as a badge if > 0.
final pendingSyncCountProvider = FutureProvider<int>((ref) {
  return ref.read(syncRepositoryProvider).getPendingCount();
});