import 'dart:async';
import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/app_database.dart';
import '../database/tables/tasks_table.dart';
import '../database/tables/categories_table.dart';
import '../models/task.dart' show validReminderMins;
import '../repositories/sync_repository.dart';
import '../repositories/task_repository.dart' show subtaskEntity;
import '../providers/sync_providers.dart';
import '../providers/task_providers.dart';         // appDatabaseProvider
import '../providers/notification_providers.dart'; // sharedPreferencesProvider
import 'api_client.dart';
import 'reminder_scheduler.dart';

// Result type returned by sync() — SyncNotifier maps this to SyncState.
// Cancelled: the run's user stopped being the signed-in one, and it stopped.
enum ServiceSyncResult { synced, offline, unreachable, error, cancelled }

// ── SyncService ───────────────────────────────────────────────────────────────

/// Handles all HTTP sync operations between local SQLite and FastAPI backend.
/// State management lives in SyncNotifier (sync_providers.dart).
/// Besides the requests, this class writes the server's copies into the local
/// database, settles queued items by the replies, readies local rows for the
/// push (ownerless rows, guest data, older sub-tasks) and reports when the
/// network comes back.
class SyncService {
  SyncService({
    required Dio               dio,
    required SyncRepository    syncRepository,
    required AppDatabase       db,
    required SharedPreferences prefs,
    this.onTasksChanged,
  })  : _dio            = dio,
        _syncRepository = syncRepository,
        _db             = db,
        _prefs          = prefs;

  /// Called once at the end of a run in which a task was written, deleted or
  /// adopted from the guest, so that reminder notifications can follow. It is
  /// given no say in the run's result: an error from it is ignored.
  final Future<void> Function()? onTasksChanged;

  final Dio               _dio;
  final SyncRepository    _syncRepository;
  final AppDatabase       _db;
  final SharedPreferences _prefs;

  static const _lastSyncKey = 'last_sync_timestamp';
  static const _subtaskBackfillKey = 'subtask_backfill_done';
  static const _batchSize   = 20;

  /// An item the server has refused this many times is parked: only the run
  /// [initialise] starts sends it.
  static const _parkedAttempts = 5;

  /// Sync replies can be slow, and a push the app gives up on is applied by
  /// the server anyway and then sent again. These two calls wait longer than
  /// the client-wide timeout.
  static const _syncReceiveTimeout = Duration(seconds: 60);

  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  /// Called 2 seconds after the network last reported a connection. This
  /// service starts no sync of its own: nothing happens while this is not set.
  void Function()? onNetworkAvailable;

  /// The id of the user signed in now, or null when nobody who can sync is.
  /// A run for anyone else is stale and stops. While this is not set, no run
  /// is stale.
  String? Function()? currentUserId;

  /// The wait after a network event; a further event starts it again.
  Timer? _networkWait;

  /// The sync in progress, if any, and the user it is for. A second caller for
  /// that user waits for it and gets its real result instead of a made-up one.
  Future<ServiceSyncResult>? _running;
  String? _runningFor;

  /// Whether the run in progress has changed a task on the device.
  bool _tasksChanged = false;

  /// Whether a request of the run in progress got no reply at all.
  bool _noReply = false;

  // ── Lifecycle ─────────────────────────────────────────────────────────────

  /// Starts the connectivity listener, then runs a full sync for [userId],
  /// parked items included.
  Future<ServiceSyncResult> initialise(String userId) async {
    _connectivitySub?.cancel();
    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
      if (results.any((r) => r != ConnectivityResult.none)) {
        _onCameOnline();
      }
    });
    return _joinOrStart(userId, sendParked: true);
  }

  void dispose() {
    _connectivitySub?.cancel();
    _connectivitySub = null;
    _networkWait?.cancel();
    _networkWait = null;
  }

  // ── Full sync ─────────────────────────────────────────────────────────────

  /// Repairs local rows, pulls server changes, then pushes the queue, all for
  /// [userId] alone. Returns [ServiceSyncResult.synced] only when the server
  /// was reached and both the pull and the push got their replies; an item the
  /// server refuses does not change that. Parked items are not sent.
  ///
  /// Joins a run in progress for [userId]. A run for another user is waited
  /// for, and then one for [userId] starts.
  Future<ServiceSyncResult> sync(String userId) =>
      _joinOrStart(userId, sendParked: false);

  /// [sync], with [sendParked] for a run that has to start.
  Future<ServiceSyncResult> _joinOrStart(
    String userId, {
    required bool sendParked,
  }) {
    final running = _running;
    if (running == null) {
      _runningFor = userId;
      return _running = _runSync(userId, sendParked: sendParked)
          .whenComplete(() => _running = null);
    }
    if (_runningFor == userId) return running;
    Future<ServiceSyncResult> next() =>
        _joinOrStart(userId, sendParked: sendParked);
    return running.then((_) => next(), onError: (_) => next());
  }

  Future<ServiceSyncResult> _runSync(
    String userId, {
    required bool sendParked,
  }) async {
    _tasksChanged = false;
    final result = await _syncOnce(userId, sendParked: sendParked);
    if (_tasksChanged) {
      _tasksChanged = false;
      try {
        await onTasksChanged?.call();
      } catch (_) {
        // Reminders catch up the next time a task changes.
      }
    }
    return result;
  }

  Future<ServiceSyncResult> _syncOnce(
    String userId, {
    required bool sendParked,
  }) async {
    if (!await _isOnline()) return ServiceSyncResult.offline;
    if (_isStale(userId)) return ServiceSyncResult.cancelled;
    try {
      // Repair, on every run: tasks and categories with no owner, as older
      // builds wrote them, become this user's.
      await _db.tasksDao.assignOwnerToUnowned(userId);
      await _db.categoriesDao.assignOwnerToUnowned(userId);
    } catch (_) {
      return ServiceSyncResult.error;
    }

    _noReply = false;
    final pull = await deltaSync(userId);
    if (pull == ServiceSyncResult.cancelled) return pull;
    // With no reply there is no one to push to. After any reply, a 5xx
    // included, the push is still tried.
    if (_noReply) return pull;

    // Guest rows join the account once its own data has been pulled, so
    // same-named categories can be merged into the account's.
    if (_isStale(userId)) return ServiceSyncResult.cancelled;
    if (pull == ServiceSyncResult.synced) {
      try {
        if (await _syncRepository.adoptGuestData(userId) > 0) {
          _tasksChanged = true;
        }
      } catch (_) {
        return ServiceSyncResult.error;
      }
    }

    // Once per account: sub-tasks made before sub-tasks were synced are
    // queued, so the push below takes them up.
    if (_isStale(userId)) return ServiceSyncResult.cancelled;
    if (!_subtaskBackfillDone(userId)) {
      try {
        await _syncRepository.queueSubtasksNeverQueued(userId);
        await _markSubtaskBackfillDone(userId);
      } catch (_) {
        return ServiceSyncResult.error;
      }
    }

    final push = await processQueue(userId, sendParked: sendParked);
    if (push == ServiceSyncResult.cancelled) return push;
    if (pull == ServiceSyncResult.unreachable ||
        push == ServiceSyncResult.unreachable) {
      return ServiceSyncResult.unreachable;
    }
    if (pull == ServiceSyncResult.error || push == ServiceSyncResult.error) {
      return ServiceSyncResult.error;
    }
    return ServiceSyncResult.synced;
  }

  // ── Delta sync — GET /sync/delta ──────────────────────────────────────────

  Future<ServiceSyncResult> deltaSync(String userId) async {
    try {
      if (_isStale(userId)) return ServiceSyncResult.cancelled;
      final response = await _dio.get(
        '/sync/delta',
        queryParameters: {
          'since': _lastSyncTimestamp(userId).toIso8601String(),
        },
        options: _requestOptions(userId),
      );
      if (_isStale(userId)) return ServiceSyncResult.cancelled;
      final data = response.data as Map<String, dynamic>;
      // Rules first, so pulled tasks find the rule they point at. The server
      // sends every rule of the user on each pull.
      final remoteRules = data['recurrence_rules'] as List?;
      final rules = [
        for (final r in remoteRules ?? const []) r as Map<String, dynamic>,
      ];
      await _syncRepository.mergeRemoteRules(rules, userId);
      for (final t in (data['tasks']      as List? ?? [])) {
        await _mergeRemoteTask(t as Map<String, dynamic>, userId);
      }
      // After the tasks, so each sub-task finds its task. A server from
      // before sub-tasks were synced sends no such key.
      final remoteSubtasks = data['subtasks'] as List?;
      if (remoteSubtasks != null) {
        await _syncRepository.mergeRemoteSubtasks([
          for (final s in remoteSubtasks) s as Map<String, dynamic>,
        ]);
      }
      for (final c in (data['categories'] as List? ?? [])) {
        await _mergeRemoteCategory(c as Map<String, dynamic>, userId);
      }
      // The server's clock marks what has been pulled — never the device's.
      if (_isStale(userId)) return ServiceSyncResult.cancelled;
      await _saveLastSyncTimestamp(userId, DateTime.parse(data['server_time'] as String));

      // Rules the server lacks (made before rules were synced) go up on the
      // next push. Skipped against a server that does not send rules at all.
      if (_isStale(userId)) return ServiceSyncResult.cancelled;
      if (remoteRules != null) {
        await _syncRepository.queueRulesMissingOnServer(
          userId,
          {for (final r in rules) r['id'] as String},
        );
      }
      return ServiceSyncResult.synced;
    } on DioException catch (e) {
      return _resultFor(e);
    } catch (_) {
      return ServiceSyncResult.error;
    }
  }

  // ── Queue processing — POST /sync ─────────────────────────────────────────

  /// Pushes [userId]'s queued changes, the parked ones only with [sendParked].
  /// An item the server refuses stays queued with one more attempt, and the
  /// push still counts as synced.
  Future<ServiceSyncResult> processQueue(
    String userId, {
    bool sendParked = false,
  }) async {
    try {
      // Only this user's own changes go up; other users' items wait for them.
      final pending = [
        for (final item in await _syncRepository.getPendingItemsFor(userId))
          if (sendParked || item.attempts < _parkedAttempts) item,
      ];

      for (var i = 0; i < pending.length; i += _batchSize) {
        final batch   = pending.skip(i).take(_batchSize).toList();
        final changes = batch.map((item) {
          final payload = jsonDecode(item.payload);
          return {
            'entity_type': item.entityType,
            'entity_id':   item.entityId,
            'operation':   item.operation,
            'payload':     payload is Map<String, dynamic>
                ? _zonedPayload(payload)
                : payload,
          };
        }).toList();

        if (_isStale(userId)) return ServiceSyncResult.cancelled;
        final response = await _dio.post(
          '/sync',
          data: {'changes': changes},
          options: _requestOptions(userId),
        );
        // Left queued: the account's next run sends the batch again.
        if (_isStale(userId)) return ServiceSyncResult.cancelled;
        final results  = (response.data['results'] as List? ?? []);

        for (var j = 0; j < batch.length; j++) {
          final item = batch[j];
          if (j >= results.length) {
            await _syncRepository.recordFailure(item.id, 'No result from server');
            continue;
          }
          final result = results[j] as Map<String, dynamic>;
          final nowMs  = DateTime.now().millisecondsSinceEpoch;

          if (result['status'] == 'ok') {
            final serverCopy = result['data'];
            if (result['server_newer'] == true && serverCopy is Map<String, dynamic>) {
              // The server kept its newer copy — take it over the local row.
              if (item.entityType == 'task') {
                await _writeRemoteTask(serverCopy, userId);
              } else if (item.entityType == 'category') {
                await _writeRemoteCategory(serverCopy, userId);
              } else if (item.entityType == subtaskEntity) {
                await _syncRepository.writeRemoteSubtask(serverCopy);
              }
            }
            // A sub-task whose task is deleted on the server comes back ok
            // with task_deleted and is stored nowhere: the item is done with.
            if (item.operation == 'delete') {
              await _syncRepository.removeAcceptedDelete(item);
            } else {
              await _syncRepository.removeAcceptedChange(item);
            }
            // Categories have no synced_at column; their updated_at is left alone.
            if (item.entityType == 'task') {
              await _db.tasksDao.markTaskSynced(item.entityId, nowMs);
            }
          } else {
            await _syncRepository.recordFailure(
              item.id,
              result['error']?.toString() ?? 'Unknown error',
            );
          }
        }
      }

      return ServiceSyncResult.synced;
    } on DioException catch (e) {
      return _resultFor(e);
    } catch (_) {
      return ServiceSyncResult.error;
    }
  }

  // ── Remote → local merge ──────────────────────────────────────────────────

  /// Whether the server copy [r] is strictly newer than a local row updated at
  /// [localMs]. A missing or unreadable updated_at is not newer.
  bool _isNewer(Map<String, dynamic> r, int localMs) {
    final remoteMs = _parseMs(r['updated_at']);
    return remoteMs != null && remoteMs > localMs;
  }

  Future<void> _mergeRemoteTask(Map<String, dynamic> r, String userId) async {
    final id = r['id'] as String?;
    if (id == null) return;
    final existing = await _db.tasksDao.getTaskById(id);

    if (existing == null) {
      // Nothing to hide locally for a task deleted on the server.
      if (r['deleted_at'] != null) return;
      await _writeRemoteTask(r, userId, existing: existing);
      return;
    }

    if (r['deleted_at'] != null) {
      await _writeRemoteTask(r, userId, existing: existing);
      return;
    }

    if (_isNewer(r, existing.updatedAt)) {
      await _writeRemoteTask(r, userId, existing: existing);
    }
  }

  /// Writes the server copy [r] of a task over the local row, and its tags in
  /// the same transaction: see [SyncRepository.writeRemoteTaskTags].
  /// Nothing is written when the local row is as new as [r] or newer, unless
  /// [r] is a deletion. A deleted task stays deleted, and the owner is never
  /// blanked.
  Future<void> _writeRemoteTask(
    Map<String, dynamic> r,
    String userId, {
    TaskRow? existing,
  }) async {
    final id = r['id'] as String?;
    if (id == null) return;

    // Read, compare and write together, so that no edit lands in between.
    final changed = await _db.transaction(() async {
      final local = existing ?? await _db.tasksDao.getTaskById(id);
      if (r['deleted_at'] == null &&
          local != null &&
          !_isNewer(r, local.updatedAt)) {
        return false;
      }

      final remoteDeletedMs = _parseMs(r['deleted_at']);
      if (remoteDeletedMs != null) {
        if (local == null || local.deletedAt != null) return false;
        await _db.tasksDao.softDeleteTask(id, remoteDeletedMs);
        return true;
      }

      final owner = _owner(r['user_id'], local?.userId, userId);
      final companion = _taskCompanion(r, owner, local).copyWith(
        deletedAt: Value(local?.deletedAt),
        syncedAt:  Value(local?.syncedAt),
        // A server copy with no recurrence_id never blanks the local link.
        recurrenceId: Value(
          r['recurrence_id'] as String? ?? local?.recurrenceId,
        ),
      );
      if (local == null) {
        await _db.tasksDao.insertTask(companion);
      } else {
        await _db.tasksDao.updateTask(companion);
      }
      await _syncRepository.writeRemoteTaskTags(id, owner, r['tags']);
      return true;
    });
    if (changed) _tasksChanged = true;
  }

  Future<void> _mergeRemoteCategory(Map<String, dynamic> r, String userId) async {
    final id = r['id'] as String?;
    if (id == null) return;
    // Deleted rows count too, so a category deleted here is never re-inserted.
    final existing = await _db.categoriesDao.getCategoryByIdIncludingDeleted(id);

    if (existing == null) {
      // Nothing to hide locally for a category deleted on the server.
      if (r['deleted_at'] != null) return;
      await _writeRemoteCategory(r, userId, existing: existing);
      return;
    }

    if (r['deleted_at'] != null) {
      await _writeRemoteCategory(r, userId, existing: existing);
      return;
    }

    if (_isNewer(r, existing.updatedAt)) {
      await _writeRemoteCategory(r, userId, existing: existing);
    }
  }

  /// Writes the server copy [r] of a category over the local row.
  /// Nothing is written when the local row is as new as [r] or newer, unless
  /// [r] is a deletion. A deleted category stays deleted, and the owner is
  /// never blanked.
  Future<void> _writeRemoteCategory(
    Map<String, dynamic> r,
    String userId, {
    CategoryRow? existing,
  }) async {
    final id = r['id'] as String?;
    if (id == null) return;

    // Read, compare and write together, so that no edit lands in between.
    await _db.transaction(() async {
      final local = existing ??
          await _db.categoriesDao.getCategoryByIdIncludingDeleted(id);
      if (r['deleted_at'] == null &&
          local != null &&
          !_isNewer(r, local.updatedAt)) {
        return;
      }

      final remoteDeletedMs = _parseMs(r['deleted_at']);
      if (remoteDeletedMs != null) {
        if (local != null && local.deletedAt == null) {
          await _db.categoriesDao.softDeleteCategory(id, remoteDeletedMs);
        }
        return;
      }

      final owner = _owner(r['user_id'], local?.userId, userId);
      final companion = _categoryCompanion(r, owner, local?.icon)
          .copyWith(deletedAt: Value(local?.deletedAt));
      if (local == null) {
        await _db.categoriesDao.insertCategory(companion);
      } else {
        await _db.categoriesDao.updateCategory(companion);
      }
    });
  }

  // ── Companion builders ────────────────────────────────────────────────────

  /// An event field the server copy has no key for (a server from before
  /// events) keeps the value of [local], the row on this device; a null end or
  /// location clears it.
  TasksTableCompanion _taskCompanion(
    Map<String, dynamic> r,
    String owner,
    TaskRow? local,
  ) {
    return TasksTableCompanion(
      id:           Value(r['id'] as String),
      userId:       Value(owner),
      title:        Value(r['title'] as String? ?? ''),
      description:  Value(r['description'] as String?),
      status:       Value(r['status'] as String? ?? 'pending'),
      priority:     Value(r['priority'] as String? ?? 'medium'),
      kind:         Value((r.containsKey('kind') ? r['kind'] as String? : local?.kind) ?? 'task'),
      startAt:      Value(_parseMs(r['start_at'])),
      dueAt:        Value(_parseMs(r['due_at'])),
      endAt:        Value(r.containsKey('end_at') ? _parseMs(r['end_at']) : local?.endAt),
      isAllDay:     Value((r.containsKey('is_all_day') ? r['is_all_day'] as bool? : local?.isAllDay) ?? false),
      location:     Value(r.containsKey('location') ? r['location'] as String? : local?.location),
      durationMins: Value(r['duration_mins'] as int?),
      reminderMins: Value(validReminderMins(r['reminder_mins'])),
      categoryId:   Value(r['category_id'] as String?),
      recurrenceId: Value(r['recurrence_id'] as String?),
      isRecurring:  Value(r['is_recurring'] as bool? ?? false),
      completedAt:  Value(_parseMs(r['completed_at'])),
      createdAt:    Value(_parseMs(r['created_at']) ?? DateTime.now().millisecondsSinceEpoch),
      updatedAt:    Value(_parseMs(r['updated_at']) ?? DateTime.now().millisecondsSinceEpoch),
    );
  }

  /// [keptIcon] is the local row's icon, kept when the server copy has no
  /// icon key at all (a server from before icons); a null icon clears it.
  CategoriesTableCompanion _categoryCompanion(
    Map<String, dynamic> r,
    String owner,
    String? keptIcon,
  ) {
    return CategoriesTableCompanion(
      id:        Value(r['id'] as String),
      userId:    Value(owner),
      name:      Value(r['name'] as String? ?? ''),
      colour:    Value(r['colour'] as String? ?? '#9E9E9E'),
      icon:      Value(r.containsKey('icon') ? r['icon'] as String? : keptIcon),
      createdAt: Value(_parseMs(r['created_at']) ?? DateTime.now().millisecondsSinceEpoch),
      updatedAt: Value(_parseMs(r['updated_at']) ?? DateTime.now().millisecondsSinceEpoch),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  /// The owner to write: the server's user_id, else the row's current owner,
  /// else the signed-in user. Never empty.
  String _owner(dynamic remote, String? current, String userId) {
    if (remote is String && remote.isNotEmpty) return remote;
    if (current != null && current.isNotEmpty) return current;
    return userId;
  }

  /// Whether the run for [userId] has outlived its account: see
  /// [currentUserId].
  bool _isStale(String userId) {
    final current = currentUserId;
    return current != null && current() != userId;
  }

  /// The options of every request of a run: the longer wait for the reply, and
  /// the user it may be sent for, which the API client checks.
  Options _requestOptions(String userId) => Options(
        receiveTimeout: _syncReceiveTimeout,
        extra: {syncUserIdKey: userId},
      );

  /// No reply at all, or a 5xx, means the server cannot be reached; any other
  /// reply is an error. Offline is only what [_isOnline] says before a run.
  /// A cancelled request is one the API client would not send for the run.
  ServiceSyncResult _resultFor(DioException e) {
    if (e.type == DioExceptionType.cancel) return ServiceSyncResult.cancelled;
    final response = e.response;
    if (response == null) {
      _noReply = true;
      return ServiceSyncResult.unreachable;
    }
    return (response.statusCode ?? 0) >= 500
        ? ServiceSyncResult.unreachable
        : ServiceSyncResult.error;
  }

  static final _isoDateTime = RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}');
  static final _zoneSuffix  = RegExp(r'(Z|[+-]\d{2}(:?\d{2})?)$', caseSensitive: false);

  /// Queued payloads from older builds hold device-local times with no zone.
  /// Converts each such `*_at` value to UTC with a zone marker.
  Map<String, dynamic> _zonedPayload(Map<String, dynamic> payload) {
    return payload.map((key, value) {
      if (key.endsWith('_at') &&
          value is String &&
          _isoDateTime.hasMatch(value) &&
          !_zoneSuffix.hasMatch(value)) {
        final local = DateTime.tryParse(value);
        if (local != null) return MapEntry(key, local.toUtc().toIso8601String());
      }
      return MapEntry(key, value);
    });
  }

  Future<bool> _isOnline() async {
    final results = await Connectivity().checkConnectivity();
    return results.any((r) => r != ConnectivityResult.none);
  }

  void _onCameOnline() {
    _networkWait?.cancel();
    _networkWait = Timer(
      const Duration(seconds: 2),
      () => onNetworkAvailable?.call(),
    );
  }

  /// Each account keeps its own pull marker; one never reads another's.
  String _lastSyncKeyFor(String userId) => '${_lastSyncKey}_$userId';

  /// The account's pull marker, or the epoch (a full pull) when it has none.
  DateTime _lastSyncTimestamp(String userId) {
    final ms = _prefs.getInt(_lastSyncKeyFor(userId));
    if (ms == null) return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  Future<void> _saveLastSyncTimestamp(String userId, DateTime t) async {
    await _prefs.setInt(_lastSyncKeyFor(userId), t.millisecondsSinceEpoch);
  }

  /// Each account remembers on its own that its sub-tasks were backfilled.
  bool _subtaskBackfillDone(String userId) =>
      _prefs.getBool('${_subtaskBackfillKey}_$userId') ?? false;

  Future<void> _markSubtaskBackfillDone(String userId) async {
    await _prefs.setBool('${_subtaskBackfillKey}_$userId', true);
  }

  int? _parseMs(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    try {
      return DateTime.parse(value.toString()).millisecondsSinceEpoch;
    } catch (_) {
      return null;
    }
  }
}

// ── Provider ──────────────────────────────────────────────────────────────────

final syncServiceProvider = Provider<SyncService>((ref) {
  return SyncService(
    dio:            ref.read(dioProvider),
    syncRepository: ref.read(syncRepositoryProvider),
    db:             ref.read(appDatabaseProvider),
    prefs:          ref.read(sharedPreferencesProvider),
    onTasksChanged: () => ref.read(reminderSchedulerProvider).rescheduleAll(),
  );
});
