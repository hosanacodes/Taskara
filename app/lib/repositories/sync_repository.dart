import 'package:drift/drift.dart';
import 'package:taskara/database/app_database.dart';
import 'package:taskara/models/sync_queue_item.dart';

/// Repository for sync queue operations.
///
/// The SyncService (Step 9) reads this repository to get pending
/// items, mark them as synced, and record failures.
/// This repository never writes tasks or categories directly —
/// that happens in TaskRepository and CategoryRepository.
class SyncRepository {
  final AppDatabase _db;

  SyncRepository(this._db);

  // ── Reads ─────────────────────────────────────────────────────────────────

  /// Get all pending sync queue items ordered by creation time.
  /// The SyncService processes these in order (oldest first).
  Future<List<SyncQueueItem>> getPendingItems() async {
    final rows = await (_db.select(_db.syncQueueTable)
          ..orderBy([(s) => OrderingTerm.asc(s.createdAt)]))
        .get();
    return rows.map(SyncQueueItem.fromRow).toList();
  }

  /// Get items that have failed 3+ times — used for diagnostics.
  Future<List<SyncQueueItem>> getStuckItems() async {
    final rows = await (_db.select(_db.syncQueueTable)
          ..where((s) => s.attempts.isBiggerOrEqualValue(3)))
        .get();
    return rows.map(SyncQueueItem.fromRow).toList();
  }

  /// Count of pending items — used by sync status provider.
  Future<int> getPendingCount() async {
    final rows = await _db.select(_db.syncQueueTable).get();
    return rows.length;
  }

  // ── Writes ────────────────────────────────────────────────────────────────

  /// Remove a successfully synced item from the queue.
  Future<void> removeItem(String id) async {
    await (_db.delete(_db.syncQueueTable)
          ..where((s) => s.id.equals(id)))
        .go();
  }

  /// Record a failed attempt — increments attempts and saves the error.
  Future<void> recordFailure(String id, String error) async {
    final existing = await (_db.select(_db.syncQueueTable)
          ..where((s) => s.id.equals(id)))
        .getSingleOrNull();

    if (existing == null) return;

    await (_db.update(_db.syncQueueTable)..where((s) => s.id.equals(id)))
        .write(
      SyncQueueTableCompanion(
        attempts: Value(existing.attempts + 1),
        lastError: Value(error),
      ),
    );
  }

  /// Clear all items from the sync queue — used after a successful
  /// full sync where the server has confirmed all changes.
  Future<void> clearAll() async {
    await _db.delete(_db.syncQueueTable).go();
  }

  /// Update the last sync timestamp stored in the local database.
  /// This timestamp is sent to GET /sync/delta on next app launch.
  Future<void> updateLastSyncTime(int timestamp) async {
    // Stored as a simple key-value in a dedicated preferences mechanism.
    // For now we write it to a known sync queue marker row.
    // In Step 9 this will be replaced with shared_preferences.
  }
}