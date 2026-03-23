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
import '../repositories/sync_repository.dart';
import '../providers/sync_providers.dart';
import '../providers/task_providers.dart';         // appDatabaseProvider
import '../providers/notification_providers.dart'; // sharedPreferencesProvider
import 'api_client.dart';

// Result type returned by processQueue() — SyncNotifier maps this to SyncState
enum ServiceSyncResult { synced, offline, error }

// ── SyncService ───────────────────────────────────────────────────────────────

/// Handles all HTTP sync operations between local SQLite and FastAPI backend.
/// State management lives in SyncNotifier (sync_providers.dart).
/// This class only does the actual network work.
class SyncService {
  SyncService({
    required Dio               dio,
    required SyncRepository    syncRepository,
    required AppDatabase       db,
    required SharedPreferences prefs,
  })  : _dio            = dio,
        _syncRepository = syncRepository,
        _db             = db,
        _prefs          = prefs;

  final Dio               _dio;
  final SyncRepository    _syncRepository;
  final AppDatabase       _db;
  final SharedPreferences _prefs;

  static const _lastSyncKey = 'last_sync_timestamp';
  static const _batchSize   = 50;

  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  bool _isSyncing = false;

  // ── Lifecycle ─────────────────────────────────────────────────────────────

  Future<void> initialise() async {
    _connectivitySub?.cancel();
    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
      if (results.any((r) => r != ConnectivityResult.none)) {
        _onCameOnline();
      }
    });
    await deltaSync();
    await processQueue();
  }

  void dispose() {
    _connectivitySub?.cancel();
    _connectivitySub = null;
  }

  // ── Delta sync — GET /sync/delta ──────────────────────────────────────────

  Future<void> deltaSync() async {
    if (!await _isOnline()) return;
    try {
      final response = await _dio.get('/sync/delta', queryParameters: {
        'since': _lastSyncTimestamp().toIso8601String(),
      });
      final data = response.data as Map<String, dynamic>;
      for (final t in (data['tasks']      as List? ?? [])) {
        await _mergeRemoteTask(t as Map<String, dynamic>);
      }
      for (final c in (data['categories'] as List? ?? [])) {
        await _mergeRemoteCategory(c as Map<String, dynamic>);
      }
      await _saveLastSyncTimestamp(DateTime.parse(data['server_time'] as String));
    } on DioException {
      // Offline or backend unreachable — silently skip
    }
  }

  // ── Queue processing — POST /sync ─────────────────────────────────────────

  Future<ServiceSyncResult> processQueue() async {
    if (_isSyncing) return ServiceSyncResult.synced;
    if (!await _isOnline()) return ServiceSyncResult.offline;

    _isSyncing = true;
    try {
      final pending = await _syncRepository.getPendingItems();
      if (pending.isEmpty) return ServiceSyncResult.synced;

      for (var i = 0; i < pending.length; i += _batchSize) {
        final batch   = pending.skip(i).take(_batchSize).toList();
        final changes = batch.map((item) => {
          'entity_type': item.entityType,
          'entity_id':   item.entityId,
          'operation':   item.operation,
          'payload':     jsonDecode(item.payload),
        }).toList();

        final response = await _dio.post('/sync', data: {'changes': changes});
        final results  = (response.data['results'] as List? ?? []);

        for (var j = 0; j < results.length && j < batch.length; j++) {
          final result = results[j] as Map<String, dynamic>;
          final item   = batch[j];
          final nowMs  = DateTime.now().millisecondsSinceEpoch;

          if (result['status'] == 'ok') {
            await _syncRepository.removeItem(item.id);
            if (item.entityType == 'task') {
              await _db.tasksDao.markTaskSynced(item.entityId, nowMs);
            } else if (item.entityType == 'category') {
              await _db.categoriesDao.markCategorySynced(item.entityId, nowMs);
            }
          } else {
            await _syncRepository.recordFailure(
              item.id,
              result['error']?.toString() ?? 'Unknown error',
            );
          }
        }
      }

      await _saveLastSyncTimestamp(DateTime.now().toUtc());
      return ServiceSyncResult.synced;
    } on DioException {
      return ServiceSyncResult.offline;
    } catch (_) {
      return ServiceSyncResult.error;
    } finally {
      _isSyncing = false;
    }
  }

  // ── Remote → local merge ──────────────────────────────────────────────────

  Future<void> _mergeRemoteTask(Map<String, dynamic> r) async {
    final id = r['id'] as String?;
    if (id == null) return;
    final existing = await _db.tasksDao.getTaskById(id);

    if (r['deleted_at'] != null) {
      if (existing != null) {
        await _db.tasksDao.softDeleteTask(id, DateTime.now().millisecondsSinceEpoch);
      }
      return;
    }

    if (existing == null) {
      await _db.tasksDao.insertTask(_taskCompanion(r));
    } else {
      final remoteMs = _parseMs(r['updated_at']);
      if (remoteMs != null && remoteMs > existing.updatedAt) {
        await _db.tasksDao.updateTask(_taskCompanion(r));
      }
    }
  }

  Future<void> _mergeRemoteCategory(Map<String, dynamic> r) async {
    final id = r['id'] as String?;
    if (id == null) return;
    final existing = await _db.categoriesDao.getCategoryById(id);

    if (r['deleted_at'] != null) {
      if (existing != null) {
        await _db.categoriesDao.softDeleteCategory(id, DateTime.now().millisecondsSinceEpoch);
      }
      return;
    }

    if (existing == null) {
      await _db.categoriesDao.insertCategory(_categoryCompanion(r));
    } else {
      final remoteMs = _parseMs(r['updated_at']);
      if (remoteMs != null && remoteMs > existing.updatedAt) {
        await _db.categoriesDao.updateCategory(_categoryCompanion(r));
      }
    }
  }

  // ── Companion builders ────────────────────────────────────────────────────

  TasksTableCompanion _taskCompanion(Map<String, dynamic> r) {
    return TasksTableCompanion(
      id:           Value(r['id'] as String),
      userId:       Value(r['user_id'] as String? ?? ''),
      title:        Value(r['title'] as String? ?? ''),
      description:  Value(r['description'] as String?),
      status:       Value(r['status'] as String? ?? 'pending'),
      priority:     Value(r['priority'] as String? ?? 'medium'),
      startAt:      Value(_parseMs(r['start_at'])),
      dueAt:        Value(_parseMs(r['due_at'])),
      durationMins: Value(r['duration_mins'] as int?),
      categoryId:   Value(r['category_id'] as String?),
      recurrenceId: Value(r['recurrence_id'] as String?),
      isRecurring:  Value(r['is_recurring'] as bool? ?? false),
      completedAt:  Value(_parseMs(r['completed_at'])),
      createdAt:    Value(_parseMs(r['created_at']) ?? DateTime.now().millisecondsSinceEpoch),
      updatedAt:    Value(_parseMs(r['updated_at']) ?? DateTime.now().millisecondsSinceEpoch),
    );
  }

  CategoriesTableCompanion _categoryCompanion(Map<String, dynamic> r) {
    return CategoriesTableCompanion(
      id:        Value(r['id'] as String),
      userId:    Value(r['user_id'] as String? ?? ''),
      name:      Value(r['name'] as String? ?? ''),
      colour:    Value(r['colour'] as String? ?? '#9E9E9E'),
      createdAt: Value(_parseMs(r['created_at']) ?? DateTime.now().millisecondsSinceEpoch),
      updatedAt: Value(_parseMs(r['updated_at']) ?? DateTime.now().millisecondsSinceEpoch),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  Future<bool> _isOnline() async {
    final results = await Connectivity().checkConnectivity();
    return results.any((r) => r != ConnectivityResult.none);
  }

  void _onCameOnline() {
    Future.delayed(const Duration(seconds: 2), () async {
      await deltaSync();
      await processQueue();
    });
  }

  DateTime _lastSyncTimestamp() {
    final ms = _prefs.getInt(_lastSyncKey);
    if (ms == null) return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  Future<void> _saveLastSyncTimestamp(DateTime t) async {
    await _prefs.setInt(_lastSyncKey, t.millisecondsSinceEpoch);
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
  );
});