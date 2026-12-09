import 'package:drift/drift.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/app_database.dart';

/// What belongs to a signed-in account on this phone, removed for good when
/// the account is deleted.
class AccountRepository {
  AccountRepository(this._db, this._prefs);

  final AppDatabase _db;
  final SharedPreferences _prefs;

  /// The sync service keeps one pull marker and one sub-task backfill flag for
  /// each account, under these keys.
  static String lastSyncKey(String userId) => 'last_sync_timestamp_$userId';
  static String subtaskBackfillKey(String userId) =>
      'subtask_backfill_done_$userId';

  /// Permanently removes everything that belongs to [userId]: the tag links and
  /// sub-tasks of its tasks, its tasks, recurrence rules, tags and categories
  /// (deleted ones too), and every sync-queue item that names one of those
  /// rows. All of it happens in one transaction, so a failure removes nothing.
  /// The account's two preference keys go last, once the rows are gone.
  ///
  /// Rows of 'guest' or of any other user id are not touched, and neither is a
  /// row with no owner: asking for 'guest' or '' throws an [ArgumentError].
  Future<void> removeLocalAccountData(String userId) async {
    if (userId.isEmpty || userId == 'guest') {
      throw ArgumentError.value(
        userId,
        'userId',
        'is not an account: its rows are not removed',
      );
    }

    await _db.transaction(() async {
      // First, while the rows the items name are still there to be found.
      await _removeQueueItemsOf(userId);
      await _db.tasksDao.deleteTaskTagsOwnedBy(userId);
      await _db.subtasksDao.deleteSubtasksOwnedBy(userId);
      await _db.tasksDao.deleteTasksOwnedBy(userId);
      await _db.recurrenceRulesDao.deleteRulesOwnedBy(userId);
      await _db.tagsDao.deleteTagsOwnedBy(userId);
      await _db.categoriesDao.deleteCategoriesOwnedBy(userId);
    });

    await _prefs.remove(lastSyncKey(userId));
    await _prefs.remove(subtaskBackfillKey(userId));
  }

  /// Removes the queue items whose entity is a row of [userId]'s, a sub-task
  /// counting as its task's.
  Future<void> _removeQueueItemsOf(String userId) {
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

    return (_db.delete(_db.syncQueueTable)
          ..where((item) =>
              item.entityId.isInQuery(taskIds) |
              item.entityId.isInQuery(subtaskIds) |
              item.entityId.isInQuery(ruleIds) |
              item.entityId.isInQuery(tagIds) |
              item.entityId.isInQuery(categoryIds)))
        .go();
  }
}
