import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart' show AppLifecycleListener;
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

enum SyncStatus { idle, syncing, offline, unreachable, error }

class SyncState {
  final SyncStatus status;
  final DateTime?  lastSyncedAt;
  final String?    errorMessage;

  /// The signed-in user's changes still waiting to go up: queued, and never
  /// refused by the server.
  final int        pendingCount;

  /// The signed-in user's queued changes the server has refused.
  final int        refusedCount;

  const SyncState({
    required this.status,
    this.lastSyncedAt,
    this.errorMessage,
    this.pendingCount = 0,
    this.refusedCount = 0,
  });

  const SyncState.idle({
    DateTime? lastSyncedAt,
    int pendingCount = 0,
    this.refusedCount = 0,
  })  : status       = SyncStatus.idle,
        lastSyncedAt = lastSyncedAt,
        errorMessage = null,
        pendingCount = pendingCount;

  // Syncing, offline, unreachable and error keep the time of the last sync that
  // worked, so that it changes only when a sync succeeds.
  const SyncState.syncing({
    this.lastSyncedAt,
    this.pendingCount = 0,
    this.refusedCount = 0,
  })  : status       = SyncStatus.syncing,
        errorMessage = null;

  const SyncState.offline({
    this.lastSyncedAt,
    this.pendingCount = 0,
    this.refusedCount = 0,
  })  : status       = SyncStatus.offline,
        errorMessage = null;

  const SyncState.unreachable({
    this.lastSyncedAt,
    this.pendingCount = 0,
    this.refusedCount = 0,
  })  : status       = SyncStatus.unreachable,
        errorMessage = null;

  const SyncState.error(
    String message, {
    this.lastSyncedAt,
    this.pendingCount = 0,
    this.refusedCount = 0,
  })  : status       = SyncStatus.error,
        errorMessage = message;
}

// ── Automatic sync timings ────────────────────────────────────────────────────

/// How long after the last local save the app syncs.
const _saveWait = Duration(seconds: 3);

/// A return to the foreground syncs only when no run has ended this recently.
const _resumeQuiet = Duration(seconds: 30);

/// The waits before the retries of a failed sync. The last one repeats.
const _retryWaits = [
  Duration(seconds: 30),
  Duration(minutes: 1),
  Duration(minutes: 2),
  Duration(minutes: 5),
  Duration(minutes: 15),
];

// ── Sync notifier ─────────────────────────────────────────────────────────────

class SyncNotifier extends Notifier<SyncState> {
  /// The watch on the sync queue: set exactly while the app syncs by itself.
  StreamSubscription<int?>? _queueWatch;

  /// The watch on the signed-in user's queued changes, kept alongside it.
  StreamSubscription<PendingCounts>? _pendingWatch;
  AppLifecycleListener? _lifecycle;

  /// The service that was told to report the network.
  SyncService? _service;

  /// The service that was told who is signed in. Unlike [_service] it is kept
  /// through a sign-out, so that a run still going sees its account has gone.
  SyncService? _askingWho;

  Timer? _saveTimer;
  Timer? _retryTimer;

  /// Retries timed since the last sync that worked.
  int _retries = 0;

  /// Whether a sync was asked for while one was running.
  bool _followUp = false;

  DateTime? _lastRunEnded;

  @override
  SyncState build() {
    // Signing out sends the status back to where it started, so that the next
    // account does not show this one's last backup. It listens instead of
    // watching: a watch would rebuild, and so reset, on every change of the
    // auth state, a refreshed token included.
    ref.listen<AuthState>(authProvider, (previous, next) {
      if (next.status == AuthStatus.unauthenticated &&
          previous?.status != AuthStatus.unauthenticated) {
        _stopAutoSync();
        state = const SyncState.idle();
      }
    });
    ref.onDispose(() {
      _stopAutoSync();
      _askingWho?.currentUserId = null;
      _askingWho = null;
    });
    return const SyncState.idle();
  }

  // ── State setters (called by this notifier only) ─────────────────────────

  void setSyncing() {
    state = SyncState.syncing(
      lastSyncedAt: state.lastSyncedAt,
      pendingCount: state.pendingCount,
      refusedCount: state.refusedCount,
    );
  }

  void setOffline() {
    state = SyncState.offline(
      lastSyncedAt: state.lastSyncedAt,
      pendingCount: state.pendingCount,
      refusedCount: state.refusedCount,
    );
  }

  void setUnreachable() {
    state = SyncState.unreachable(
      lastSyncedAt: state.lastSyncedAt,
      pendingCount: state.pendingCount,
      refusedCount: state.refusedCount,
    );
  }

  void setError(String message) {
    state = SyncState.error(
      message,
      lastSyncedAt: state.lastSyncedAt,
      pendingCount: state.pendingCount,
      refusedCount: state.refusedCount,
    );
  }

  void setIdle() {
    state = SyncState.idle(
      lastSyncedAt: DateTime.now(),
      pendingCount: state.pendingCount,
      refusedCount: state.refusedCount,
    );
  }

  void _setPendingCounts(PendingCounts counts) {
    if (counts.waiting == state.pendingCount &&
        counts.refused == state.refusedCount) {
      return;
    }
    state = SyncState(
      status:       state.status,
      lastSyncedAt: state.lastSyncedAt,
      errorMessage: state.errorMessage,
      pendingCount: counts.waiting,
      refusedCount: counts.refused,
    );
  }

  // ── Actions (from main.dart, the dashboard, Settings and the triggers) ───

  /// Called once after the user authenticates.
  /// Starts the automatic triggers and the connectivity listener, runs delta
  /// sync, then flushes queue.
  Future<void> initialise() async {
    setSyncing();
    final userId = _signedInUserId();
    if (userId == null) {
      setError(_signInMessage);
      return;
    }
    _startAutoSync(userId);
    try {
      final result = await ref.read(syncServiceProvider).initialise(userId);
      if (_changesNothing(userId, result)) return;
      _apply(result);
    } catch (_) {
      if (_signedInUserId() != userId) return;
      setError('Sync failed on startup');
    }
    _runEnded();
  }

  /// Syncs now: pull-to-refresh, the dashboard's cloud button, "Sync now" and
  /// [requestAutoSync]. Asked while a run is going, it starts nothing yet but
  /// has one more run follow that one.
  Future<void> sync() async {
    if (state.status == SyncStatus.syncing) {
      _followUp = true;
      return;
    }
    setSyncing();
    final userId = _signedInUserId();
    if (userId == null) {
      setError(_signInMessage);
      return;
    }
    try {
      final result = await ref.read(syncServiceProvider).sync(userId);
      if (_changesNothing(userId, result)) return;
      _apply(result);
    } catch (_) {
      if (_signedInUserId() != userId) return;
      setError('Sync failed — tap to retry');
    }
    _runEnded();
  }

  /// A sync the app starts by itself. For a guest, or anyone else who cannot
  /// sync, nothing happens and the status stays as it is.
  Future<void> requestAutoSync() async {
    if (_signedInUserId() == null) return;
    await sync();
  }

  // ── After a run ───────────────────────────────────────────────────────────

  /// Whether a run asked for by [userId] leaves everything as it is — status,
  /// backup time, retry and follow-up: it was cancelled, or that user is no
  /// longer the signed-in one.
  bool _changesNothing(String userId, ServiceSyncResult result) =>
      result == ServiceSyncResult.cancelled || _signedInUserId() != userId;

  void _runEnded() {
    _lastRunEnded = DateTime.now();
    // Read before a follow-up run changes the status.
    if (state.status == SyncStatus.idle) {
      _retryTimer?.cancel();
      _retryTimer = null;
      _retries = 0;
    } else {
      unawaited(_planRetry(
        evenIfEmpty: state.status == SyncStatus.unreachable,
      ));
    }
    if (_followUp) {
      _followUp = false;
      unawaited(sync());
    }
  }

  /// Times a retry of a failed run while changes are still waiting, or whatever
  /// is queued when [evenIfEmpty]. A refused change is not a reason for one.
  /// Only one waits at a time, and none once the automatic triggers have
  /// stopped.
  Future<void> _planRetry({required bool evenIfEmpty}) async {
    bool wanted() => _queueWatch != null && _retryTimer?.isActive != true;
    if (!wanted()) return;
    if (!evenIfEmpty) {
      final waiting = await ref.read(syncRepositoryProvider).getWaitingCount();
      if (waiting == 0 || !wanted()) return;
    }
    final wait = _retryWaits[math.min(_retries, _retryWaits.length - 1)];
    _retries++;
    _retryTimer = Timer(wait, requestAutoSync);
  }

  // ── Automatic triggers ────────────────────────────────────────────────────

  /// Starts what makes the app sync by itself: a local save, a return to the
  /// foreground and the network; and the counts of [userId]'s queued changes.
  /// Does nothing when they are already on.
  void _startAutoSync(String userId) {
    if (_queueWatch != null) return;

    _pendingWatch = ref
        .read(syncRepositoryProvider)
        .watchPendingCountFor(userId)
        .listen(_setPendingCounts);

    // The first value is what was queued already. After it, a newer row is a
    // save.
    int? newest;
    var first = true;
    _queueWatch = ref
        .read(syncRepositoryProvider)
        .watchNewestQueuedAt()
        .listen((value) {
      final before = newest;
      newest = value;
      if (first) {
        first = false;
        return;
      }
      if (value == null || (before != null && value <= before)) return;
      _saveTimer?.cancel();
      _saveTimer = Timer(_saveWait, requestAutoSync);
    });

    _lifecycle = AppLifecycleListener(onResume: () {
      final ended = _lastRunEnded;
      if (ended != null && DateTime.now().difference(ended) < _resumeQuiet) {
        return;
      }
      requestAutoSync();
    });

    final service = ref.read(syncServiceProvider);
    service.onNetworkAvailable = requestAutoSync;
    service.currentUserId = _signedInUserId;
    _service = service;
    _askingWho = service;
  }

  /// Ends all of that and forgets what was waiting.
  void _stopAutoSync() {
    _queueWatch?.cancel();
    _queueWatch = null;
    _pendingWatch?.cancel();
    _pendingWatch = null;
    _lifecycle?.dispose();
    _lifecycle = null;
    _service?.onNetworkAvailable = null;
    _service = null;
    _saveTimer?.cancel();
    _saveTimer = null;
    _retryTimer?.cancel();
    _retryTimer = null;
    _retries = 0;
    _followUp = false;
    _lastRunEnded = null;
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
      case ServiceSyncResult.unreachable:
        setUnreachable();
      case ServiceSyncResult.error:
        setError('Sync failed — tap to retry');
      case ServiceSyncResult.cancelled:
        break; // Changes nothing: the callers stop before this.
    }
  }
}

final syncStatusProvider =
    NotifierProvider<SyncNotifier, SyncState>(SyncNotifier.new);

final pendingSyncCountProvider = FutureProvider<int>((ref) {
  return ref.read(syncRepositoryProvider).getPendingCount();
});