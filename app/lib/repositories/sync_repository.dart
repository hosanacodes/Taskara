import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import 'package:taskara/database/app_database.dart';
import 'package:taskara/models/category.dart';
import 'package:taskara/models/recurrence_rule.dart';
import 'package:taskara/models/subtask.dart';
import 'package:taskara/models/sync_queue_item.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/models/task_form_values.dart' show cleanTagName;
import 'package:taskara/repositories/recurrence_repository.dart'
    show recurrenceRuleEntity;
import 'package:taskara/repositories/task_repository.dart'
    show subtaskEntity, taskSyncPayload;

const _uuid = Uuid();

/// A user's queued changes: see [SyncRepository.watchPendingCountFor].
typedef PendingCounts = ({int waiting, int refused});

/// Repository for the sync queue and for some of the local writes a sync makes.
///
/// SyncService reads the pending items through it, removes them or records
/// failures, and stores pulled recurrence rules, sub-tasks and task tags;
/// SyncNotifier watches and counts the queue. Guest adoption, here too, changes
/// tasks, categories, tags and rules. SyncService writes pulled tasks and
/// categories itself.
class SyncRepository {
  final AppDatabase _db;

  SyncRepository(this._db);

  // ── Reads ─────────────────────────────────────────────────────────────────

  /// Every queued item, of every user, oldest first. A push does not send this
  /// list as it is: [getPendingItemsFor] filters and reorders it.
  Future<List<SyncQueueItem>> getPendingItems() async {
    final rows = await (_db.select(_db.syncQueueTable)
          ..orderBy([(s) => OrderingTerm.asc(s.createdAt)]))
        .get();
    return rows.map(SyncQueueItem.fromRow).toList();
  }

  /// Pending items [userId] may push: recurrence rules first, so the server
  /// knows a rule before any task that points at it; then everything else,
  /// oldest first; then sub-tasks, oldest first, so the server knows a task
  /// before any sub-task of it.
  ///
  /// An item is returned only when the local row it refers to belongs to
  /// [userId]. Items for another user's rows stay in the queue untouched.
  /// Items whose row no longer exists locally are removed from the queue.
  Future<List<SyncQueueItem>> getPendingItemsFor(String userId) async {
    final rules = <SyncQueueItem>[];
    final others = <SyncQueueItem>[];
    final subtasks = <SyncQueueItem>[];
    for (final item in await getPendingItems()) {
      final owner = await _ownerOf(item.entityType, item.entityId);
      if (owner == null) {
        await removeItem(item.id);
      } else if (owner == userId) {
        switch (item.entityType) {
          case recurrenceRuleEntity:
            rules.add(item);
          case subtaskEntity:
            subtasks.add(item);
          default:
            others.add(item);
        }
      }
    }
    return [...rules, ...others, ...subtasks];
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
      case recurrenceRuleEntity:
        return (await _db.recurrenceRulesDao.getRuleById(entityId))?.userId;
      case subtaskEntity:
        // A sub-task has no owner of its own: its task's owner counts.
        final subtask = await _db.subtasksDao.getSubtaskById(entityId);
        if (subtask == null) return null;
        return (await _db.tasksDao.getTaskById(subtask.taskId))?.userId;
      default:
        return null;
    }
  }

  /// Items that have failed 3 times or more. Nothing calls this.
  Future<List<SyncQueueItem>> getStuckItems() async {
    final rows = await (_db.select(_db.syncQueueTable)
          ..where((s) => s.attempts.isBiggerOrEqualValue(3)))
        .get();
    return rows.map(SyncQueueItem.fromRow).toList();
  }

  /// Count of every queued item, of every user, refused ones included. Only
  /// pendingSyncCountProvider calls this, and nothing reads that provider.
  Future<int> getPendingCount() async {
    final rows = await _db.select(_db.syncQueueTable).get();
    return rows.length;
  }

  /// Count of queued items the server has never refused: what a retry is for.
  Future<int> getWaitingCount() async {
    final rows = await (_db.select(_db.syncQueueTable)
          ..where((s) => s.attempts.equals(0)))
        .get();
    return rows.length;
  }

  /// The newest created_at in the queue, or null while the queue is empty.
  /// Emits again after each write to the queue.
  Stream<int?> watchNewestQueuedAt() {
    final newest = _db.syncQueueTable.createdAt.max();
    return (_db.selectOnly(_db.syncQueueTable)..addColumns([newest]))
        .watchSingle()
        .map((row) => row.read(newest));
  }

  /// How many queued changes are [userId]'s, by the rule of
  /// [getPendingItemsFor]: the local row an item refers to, deleted or not,
  /// belongs to [userId], a sub-task going by its task. Counted apart: those
  /// waiting, never refused, and those refused at least once. A pure read:
  /// nothing is removed, and an item whose row is gone is not counted. Emits
  /// again after each write to the queue.
  Stream<PendingCounts> watchPendingCountFor(String userId) {
    final queue = _db.syncQueueTable;
    final tasks = _db.tasksTable;
    final subtasks = _db.subtasksTable;
    final rules = _db.recurrenceRulesTable;
    final tags = _db.tagsTable;
    final categories = _db.categoriesTable;

    // One statement for each list: a statement is not used twice.
    final taskIds = _db.selectOnly(tasks)
      ..addColumns([tasks.id])
      ..where(tasks.userId.equals(userId));
    final tasksOfUser = _db.selectOnly(tasks)
      ..addColumns([tasks.id])
      ..where(tasks.userId.equals(userId));
    final subtaskIds = _db.selectOnly(subtasks)
      ..addColumns([subtasks.id])
      ..where(subtasks.taskId.isInQuery(tasksOfUser));
    final ruleIds = _db.selectOnly(rules)
      ..addColumns([rules.id])
      ..where(rules.userId.equals(userId));
    final tagIds = _db.selectOnly(tags)
      ..addColumns([tags.id])
      ..where(tags.userId.equals(userId));
    final categoryIds = _db.selectOnly(categories)
      ..addColumns([categories.id])
      ..where(categories.userId.equals(userId));

    Expression<bool> owned(String type, BaseSelectStatement ids) =>
        queue.entityType.equals(type) & queue.entityId.isInQuery(ids);

    final waiting = queue.id.count(filter: queue.attempts.equals(0));
    final refused =
        queue.id.count(filter: queue.attempts.isBiggerThanValue(0));
    final query = _db.selectOnly(queue)
      ..addColumns([waiting, refused])
      ..where(
        owned('task', taskIds) |
            owned('category', categoryIds) |
            owned('tag', tagIds) |
            owned(recurrenceRuleEntity, ruleIds) |
            owned(subtaskEntity, subtaskIds),
      );
    return query.watchSingle().map(
          (row) => (
            waiting: row.read(waiting) ?? 0,
            refused: row.read(refused) ?? 0,
          ),
        );
  }

  // ── Writes ────────────────────────────────────────────────────────────────

  /// Remove a successfully synced item from the queue.
  Future<void> removeItem(String id) async {
    await (_db.delete(_db.syncQueueTable)
          ..where((s) => s.id.equals(id)))
        .go();
  }

  /// Removes [item], a delete the server accepted, with everything queued for
  /// the same record at or before it, and for a task what was queued for its
  /// sub-tasks by then, all in one transaction.
  Future<void> removeAcceptedDelete(SyncQueueItem item) {
    final queuedAt = item.createdAt.millisecondsSinceEpoch;
    return _db.transaction(() async {
      await (_db.delete(_db.syncQueueTable)
            ..where((s) =>
                s.entityType.equals(item.entityType) &
                s.entityId.equals(item.entityId) &
                s.createdAt.isSmallerOrEqualValue(queuedAt)))
          .go();
      if (item.entityType != 'task') return;
      final subtasks = await _db.subtasksDao
          .getSubtasksForTaskIncludingDeleted(item.entityId);
      await (_db.delete(_db.syncQueueTable)
            ..where((s) =>
                s.entityType.equals(subtaskEntity) &
                s.entityId.isIn([for (final row in subtasks) row.id]) &
                s.createdAt.isSmallerOrEqualValue(queuedAt)))
          .go();
    });
  }

  /// Removes [item], a create or update the server accepted, with the refused
  /// items queued for the same record at or before it, all in one transaction.
  Future<void> removeAcceptedChange(SyncQueueItem item) {
    final queuedAt = item.createdAt.millisecondsSinceEpoch;
    return _db.transaction(() async {
      await removeItem(item.id);
      await (_db.delete(_db.syncQueueTable)
            ..where((s) =>
                s.entityType.equals(item.entityType) &
                s.entityId.equals(item.entityId) &
                s.createdAt.isSmallerOrEqualValue(queuedAt) &
                s.attempts.isBiggerThanValue(0)))
          .go();
    });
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

  /// Removes every item from the sync queue. Nothing calls this.
  Future<void> clearAll() async {
    await _db.delete(_db.syncQueueTable).go();
  }

  // ── Guest adoption ────────────────────────────────────────────────────────

  /// Gives every local row owned by [guestId] to [userId], in one transaction.
  ///
  /// - A live guest category whose name matches one of [userId]'s live
  ///   categories (ignoring case and surrounding spaces) is merged: its tasks
  ///   move to the account's category and it is removed locally, unqueued.
  /// - A guest tag whose cleaned name one of [userId]'s tags has is merged
  ///   into that tag: its task links move there and it is removed. Tags are
  ///   never queued; their names go up with their tasks.
  /// - Every adopted live category, then every adopted recurrence rule, then
  ///   every adopted live task, is queued as a create, replacing older queue
  ///   items for the same row.
  /// - An adopted task whose category is not one of [userId]'s live
  ///   categories loses that category, so the server accepts it.
  /// - Older queue items for an adopted task's sub-tasks are dropped, and
  ///   every live sub-task of an adopted live task is queued as a create,
  ///   after its task.
  ///
  /// Returns the number of task and category rows adopted. Changes nothing
  /// when the guest owns no rows.
  Future<int> adoptGuestData(String userId, {String guestId = 'guest'}) {
    return _db.transaction(() async {
      final guestCategories = await _db.categoriesDao.getCategoriesOwnedBy(guestId);
      final guestTasks      = await _db.tasksDao.getTasksOwnedBy(guestId);
      final guestRules      = await _db.recurrenceRulesDao.getRulesOwnedBy(guestId);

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
      await _mergeGuestTags(userId, guestId);
      await _db.tagsDao.transferOwner(guestId, userId);
      await _db.tasksDao.transferRecurrenceRulesOwner(guestId, userId);

      // Queue creates: categories first, then rules, then tasks.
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
      for (final r in guestRules) {
        await _removeQueuedItemsFor(r.id);
        final row = await _db.recurrenceRulesDao.getRuleById(r.id);
        if (row == null) continue;
        await _queueCreate(
            recurrenceRuleEntity, row.id, RecurrenceRule.fromRow(row).toJson(), order++);
      }
      for (final t in guestTasks) {
        await _removeQueuedItemsFor(t.id);
        final subtasks =
            await _db.subtasksDao.getSubtasksForTaskIncludingDeleted(t.id);
        for (final s in subtasks) {
          await _removeQueuedItemsFor(s.id);
        }
        if (t.deletedAt != null) continue;
        var row = await _db.tasksDao.getTaskById(t.id);
        if (row == null) continue;
        final categoryId = row.categoryId;
        if (categoryId != null && !liveCategoryIds.contains(categoryId)) {
          await _db.tasksDao.clearTaskCategory(row.id);
          row = await _db.tasksDao.getTaskById(t.id);
          if (row == null) continue;
        }
        // The row alone holds no tags; the payload reads them.
        await _queueCreate('task', row.id,
            await taskSyncPayload(_db, Task.fromRow(row)), order++);
        for (final s in await _db.subtasksDao.getSubtasksForTask(row.id)) {
          await _queueCreate(
              subtaskEntity, s.id, Subtask.fromRow(s).toJson(), order++);
        }
      }

      return guestCategories.length + guestTasks.length;
    });
  }

  static String _nameKey(String name) => name.trim().toLowerCase();

  /// Merges each of [guestId]'s tags that has a namesake, by cleaned name,
  /// into it: one of [userId]'s tags, or else a guest tag seen before it.
  Future<void> _mergeGuestTags(String userId, String guestId) async {
    final idByName = <String, String>{};
    for (final tag in await _db.tagsDao.getTagsOwnedBy(userId)) {
      final name = cleanTagName(tag.name);
      if (name != null) idByName.putIfAbsent(name, () => tag.id);
    }
    for (final tag in await _db.tagsDao.getTagsOwnedBy(guestId)) {
      final name = cleanTagName(tag.name);
      if (name == null) continue;
      final keptId = idByName.putIfAbsent(name, () => tag.id);
      if (keptId != tag.id) await _db.tagsDao.mergeTag(tag.id, keptId);
    }
  }

  // ── Recurrence rules from the server ──────────────────────────────────────

  /// Stores each pulled rule in [remoteRules], inserting it or replacing the
  /// local copy, unless a change to that rule is still waiting to upload: the
  /// local rule is then newer and is kept. The owner is the server's user_id,
  /// else the local owner, else [userId].
  Future<void> mergeRemoteRules(
    List<Map<String, dynamic>> remoteRules,
    String userId,
  ) async {
    for (final r in remoteRules) {
      final id = r['id'] as String?;
      if (id == null || await _hasQueuedItemsFor(id)) continue;
      final existing = await _db.recurrenceRulesDao.getRuleById(id);
      final remoteOwner = r['user_id'];
      final owner = remoteOwner is String && remoteOwner.isNotEmpty
          ? remoteOwner
          : (existing?.userId ?? userId);
      final rule = RecurrenceRule.fromJson(r).copyWith(userId: owner);
      await _db.recurrenceRulesDao.upsertRule(RecurrenceRulesTableCompanion(
        id: Value(rule.id),
        userId: Value(rule.userId),
        frequency: Value(rule.frequency),
        interval: Value(rule.interval),
        daysOfWeek: Value(rule.daysOfWeek == null || rule.daysOfWeek!.isEmpty
            ? null
            : jsonEncode(rule.daysOfWeek)),
        dayOfMonth: Value(rule.dayOfMonth),
        weekOfMonth: Value(rule.weekOfMonth),
        endDate: Value(rule.endDate?.millisecondsSinceEpoch),
        maxCount: Value(rule.maxCount),
        createdAt: Value(rule.createdAt.millisecondsSinceEpoch),
      ));
    }
  }

  /// Queues a create for every rule of [userId] that the server does not
  /// have ([serverRuleIds] is the server's full list) and that has nothing
  /// queued, so rules made before rules were synced reach the server.
  /// Returns how many were queued.
  Future<int> queueRulesMissingOnServer(
    String userId,
    Set<String> serverRuleIds,
  ) async {
    var queued = 0;
    var order = DateTime.now().millisecondsSinceEpoch;
    for (final row in await _db.recurrenceRulesDao.getRulesOwnedBy(userId)) {
      if (serverRuleIds.contains(row.id) || await _hasQueuedItemsFor(row.id)) {
        continue;
      }
      await _queueCreate(
          recurrenceRuleEntity, row.id, RecurrenceRule.fromRow(row).toJson(), order++);
      queued++;
    }
    return queued;
  }

  // ── Task tags from the server ─────────────────────────────────────────────

  /// Links task [taskId] to exactly the tags in [remoteTags], the "tags" list
  /// of the server's copy of the task, finding or creating each of [userId]'s
  /// tags by cleaned name. Anything but a list, such as no "tags" key, leaves
  /// the links as they are. Runs inside the caller's transaction.
  Future<void> writeRemoteTaskTags(
    String taskId,
    String userId,
    Object? remoteTags,
  ) async {
    if (remoteTags is! List) return;
    final names = <String>{};
    for (final tag in remoteTags) {
      final raw = tag is Map ? tag['name'] : null;
      final name = raw is String ? cleanTagName(raw) : null;
      if (name != null) names.add(name);
    }
    final tagIds = <String>[];
    for (final name in names) {
      tagIds.add((await _db.tagsDao.findOrCreateTag(name, userId)).id);
    }
    await _db.tasksDao.setTagsForTask(taskId, tagIds);
  }

  // ── Sub-tasks from the server ─────────────────────────────────────────────

  /// Merges each pulled sub-task in [remoteSubtasks] into the local table.
  ///
  /// A row is skipped when its task is not on this device, when a change to
  /// it is still waiting to upload (the local row is then newer), or when it
  /// is unknown here and arrives deleted. An unknown row is inserted. A known
  /// row is overwritten, deleted_at included, only when the remote updated_at
  /// is later.
  Future<void> mergeRemoteSubtasks(
    List<Map<String, dynamic>> remoteSubtasks,
  ) async {
    for (final r in remoteSubtasks) {
      final id = r['id'];
      if (id is! String || await _hasQueuedItemsFor(id)) continue;
      final existing = await _db.subtasksDao.getSubtaskById(id);
      if (existing == null) {
        if (r['deleted_at'] != null) continue;
      } else {
        final remoteMs = _parseMs(r['updated_at']);
        if (remoteMs == null || remoteMs <= existing.updatedAt) continue;
      }
      await writeRemoteSubtask(r, existing: existing);
    }
  }

  /// Writes the server copy [r] of a sub-task over the local row, or inserts
  /// it. Nothing is written when [r] is malformed, when its task is not on
  /// this device, when the local row belongs to another task, or when the
  /// local row is as new as [r] or newer and [r] is not a deletion.
  Future<void> writeRemoteSubtask(
    Map<String, dynamic> r, {
    SubtaskRow? existing,
  }) async {
    final id = r['id'];
    final taskId = r['task_id'];
    final title = r['title'];
    final updatedAt = _parseMs(r['updated_at']);
    if (id is! String || taskId is! String || title is! String) return;
    if (updatedAt == null) return;

    // Read, compare and write together, so that no edit lands in between.
    await _db.transaction(() async {
      final local = existing ?? await _db.subtasksDao.getSubtaskById(id);
      if (local != null && local.taskId != taskId) return;
      // The same comparison as the pull in mergeRemoteSubtasks.
      if (r['deleted_at'] == null &&
          local != null &&
          updatedAt <= local.updatedAt) {
        return;
      }
      if (await _db.tasksDao.getTaskById(taskId) == null) return;

      await _db.subtasksDao.upsertSubtask(SubtasksTableCompanion(
        id: Value(id),
        taskId: Value(taskId),
        title: Value(title),
        isDone: Value(r['is_done'] as bool? ?? false),
        position: Value(r['position'] as int? ?? 0),
        createdAt: Value(
            _parseMs(r['created_at']) ?? local?.createdAt ?? updatedAt),
        updatedAt: Value(updatedAt),
        deletedAt: Value(_parseMs(r['deleted_at'])),
      ));
    });
  }

  /// Queues a create for every live sub-task of [userId]'s live tasks that
  /// has nothing queued, so sub-tasks made before sub-tasks were synced reach
  /// the server. Returns how many were queued.
  Future<int> queueSubtasksNeverQueued(String userId) async {
    var queued = 0;
    var order = DateTime.now().millisecondsSinceEpoch;
    for (final row in await _db.subtasksDao.getLiveSubtasksOwnedBy(userId)) {
      if (await _hasQueuedItemsFor(row.id)) continue;
      await _queueCreate(
          subtaskEntity, row.id, Subtask.fromRow(row).toJson(), order++);
      queued++;
    }
    return queued;
  }

  static int? _parseMs(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    return DateTime.tryParse(value.toString())?.millisecondsSinceEpoch;
  }

  Future<bool> _hasQueuedItemsFor(String entityId) async {
    final row = await (_db.select(_db.syncQueueTable)
          ..where((s) => s.entityId.equals(entityId))
          ..limit(1))
        .getSingleOrNull();
    return row != null;
  }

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

  /// Does nothing, and nothing calls it. SyncService keeps each account's pull
  /// marker in SharedPreferences.
  Future<void> updateLastSyncTime(int timestamp) async {}
}