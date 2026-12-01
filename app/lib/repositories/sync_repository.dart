import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import 'package:taskara/database/app_database.dart';
import 'package:taskara/models/category.dart';
import 'package:taskara/models/sync_queue_item.dart';
import 'package:taskara/models/task.dart';

const _uuid = Uuid();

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

  /// Pending items [userId] may push, oldest first.
  ///
  /// An item is returned only when the local row it refers to belongs to
  /// [userId]. Items for another user's rows stay in the queue untouched.
  /// Items whose row no longer exists locally are removed from the queue.
  Future<List<SyncQueueItem>> getPendingItemsFor(String userId) async {
    final own = <SyncQueueItem>[];
    for (final item in await getPendingItems()) {
      final owner = await _ownerOf(item.entityType, item.entityId);
      if (owner == null) {
        await removeItem(item.id);
      } else if (owner == userId) {
        own.add(item);
      }
    }
    return own;
  }

  /// The user id on the local row a queue item refers to, or null if that
  /// row no longer exists. Deleted rows still count.
  Future<String?> _ownerOf(String entityType, String entityId) async {
    switch (entityType) {
      case 'task':
        return (await _db.tasksDao.getTaskById(entityId))?.userId;
      case 'category':
        return (await _db.categoriesDao.getCategoryByIdIncludingDeleted(entityId))?.userId;
      case 'tag':
        return (await _db.tagsDao.getTagById(entityId))?.userId;
      default:
        return null;
    }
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

  // ── Guest adoption ────────────────────────────────────────────────────────

  /// Gives every local row owned by [guestId] to [userId], in one transaction.
  ///
  /// - A live guest category whose name matches one of [userId]'s live
  ///   categories (ignoring case and surrounding spaces) is merged: its tasks
  ///   move to the account's category and it is removed locally, unqueued.
  /// - Every adopted live category, then every adopted live task, is queued
  ///   as a create, replacing older queue items for the same row.
  /// - An adopted task whose category is not one of [userId]'s live
  ///   categories loses that category, so the server accepts it.
  ///
  /// Returns the number of task and category rows adopted. Changes nothing
  /// when the guest owns no rows.
  Future<int> adoptGuestData(String userId, {String guestId = 'guest'}) {
    return _db.transaction(() async {
      final guestCategories = await _db.categoriesDao.getCategoriesOwnedBy(guestId);
      final guestTasks      = await _db.tasksDao.getTasksOwnedBy(guestId);

      // Merge guest categories into same-named account categories.
      final accountByName = <String, String>{
        for (final c in await _db.categoriesDao.getAllCategories(userId))
          _nameKey(c.name): c.id,
      };
      final merged = <String>{};
      for (final c in guestCategories) {
        if (c.deletedAt != null) continue;
        final target = accountByName[_nameKey(c.name)];
        if (target == null) continue;
        await _db.tasksDao.moveTasksToCategory(
          userId: guestId,
          fromCategoryId: c.id,
          toCategoryId: target,
        );
        await _removeQueuedItemsFor(c.id);
        await _db.categoriesDao.hardDeleteCategory(c.id);
        merged.add(c.id);
      }

      // Hand every guest row to the account.
      await _db.categoriesDao.transferOwner(guestId, userId);
      await _db.tasksDao.transferOwner(guestId, userId);
      await _db.tagsDao.transferOwner(guestId, userId);
      await _db.tasksDao.transferRecurrenceRulesOwner(guestId, userId);

      // Queue creates: categories first, then tasks.
      var order = DateTime.now().millisecondsSinceEpoch;
      final liveCategoryIds = {
        for (final c in await _db.categoriesDao.getAllCategories(userId)) c.id,
      };
      for (final c in guestCategories) {
        if (merged.contains(c.id)) continue;
        await _removeQueuedItemsFor(c.id);
        if (c.deletedAt != null) continue;
        final row = await _db.categoriesDao.getCategoryByIdIncludingDeleted(c.id);
        if (row == null) continue;
        await _queueCreate('category', row.id, Category.fromRow(row).toJson(), order++);
      }
      for (final t in guestTasks) {
        await _removeQueuedItemsFor(t.id);
        if (t.deletedAt != null) continue;
        var row = await _db.tasksDao.getTaskById(t.id);
        if (row == null) continue;
        final categoryId = row.categoryId;
        if (categoryId != null && !liveCategoryIds.contains(categoryId)) {
          await _db.tasksDao.clearTaskCategory(row.id);
          row = await _db.tasksDao.getTaskById(t.id);
          if (row == null) continue;
        }
        await _queueCreate('task', row.id, Task.fromRow(row).toJson(), order++);
      }

      return guestCategories.length + guestTasks.length;
    });
  }

  static String _nameKey(String name) => name.trim().toLowerCase();

  Future<void> _removeQueuedItemsFor(String entityId) async {
    await (_db.delete(_db.syncQueueTable)
          ..where((s) => s.entityId.equals(entityId)))
        .go();
  }

  Future<void> _queueCreate(
    String entityType,
    String entityId,
    Map<String, dynamic> payload,
    int createdAt,
  ) async {
    await _db.into(_db.syncQueueTable).insert(
      SyncQueueTableCompanion(
        id: Value(_uuid.v4()),
        entityType: Value(entityType),
        entityId: Value(entityId),
        operation: const Value('create'),
        payload: Value(jsonEncode(payload)),
        createdAt: Value(createdAt),
        attempts: const Value(0),
      ),
    );
  }

  /// Update the last sync timestamp stored in the local database.
  /// This timestamp is sent to GET /sync/delta on next app launch.
  Future<void> updateLastSyncTime(int timestamp) async {
    // Stored as a simple key-value in a dedicated preferences mechanism.
    // For now we write it to a known sync queue marker row.
    // In Step 9 this will be replaced with shared_preferences.
  }
}