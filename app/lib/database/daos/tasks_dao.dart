import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/tasks_table.dart';

part 'tasks_dao.g.dart';

/// Data Access Object for tasks and task_tags.
///
/// All task reads and writes in the app go through this DAO.
/// Providers call repository methods which call these DAO methods —
/// the UI never touches this layer directly.
///
/// Every read query now requires a [userId] parameter so that each
/// user (OAuth or guest) only sees their own tasks in the local DB.
@DriftAccessor(tables: [TasksTable, TaskTagsTable])
class TasksDao extends DatabaseAccessor<AppDatabase> with _$TasksDaoMixin {
  TasksDao(super.db);

  // ── Watches (streams — UI rebuilds automatically on change) ──────────────

  /// Stream of all non-deleted tasks for [userId], newest first.
  Stream<List<TaskRow>> watchAllTasks(String userId) {
    return (select(tasksTable)
          ..where((t) => t.deletedAt.isNull() & t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  /// Stream of tasks due or active today for [userId] (Dashboard Today card).
  /// Includes:
  ///   - Ongoing tasks (show every day from start to today)
  ///   - Pending tasks with due_at on today
  ///   - Pending tasks with no due_at (undated tasks roll over daily)
  Stream<List<TaskRow>> watchTodayTasks(
      int startOfDay, int endOfDay, String userId) {
    return (select(tasksTable)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.userId.equals(userId) &
              (
                // Ongoing tasks always appear
                t.status.equals('ongoing') |
                    // Pending with due date today
                    (t.status.equals('pending') &
                        t.dueAt.isBetweenValues(startOfDay, endOfDay)) |
                    // Pending with no due date — rolls over indefinitely
                    (t.status.equals('pending') & t.dueAt.isNull())
              )))
        .watch();
  }

  /// Stream of overdue tasks for [userId] — pending/ongoing with due_at in the past.
  Stream<List<TaskRow>> watchOverdueTasks(int now, String userId) {
    return (select(tasksTable)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.userId.equals(userId) &
              t.dueAt.isSmallerThanValue(now) &
              (t.status.equals('pending') | t.status.equals('ongoing'))))
        .watch();
  }

  /// Stream of urgent and high priority tasks for [userId] (Dashboard Priority Flags card).
  Stream<List<TaskRow>> watchPriorityFlagTasks(String userId) {
    return (select(tasksTable)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.userId.equals(userId) &
              (t.priority.equals('urgent') | t.priority.equals('high')) &
              t.status.isNotIn(['done'])))
        .watch();
  }

  /// Stream of tasks in the next [days] days for [userId] (Dashboard Upcoming card).
  Stream<List<TaskRow>> watchUpcomingTasks(
      int fromTs, int toTs, String userId) {
    return (select(tasksTable)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.userId.equals(userId) &
              t.dueAt.isBetweenValues(fromTs, toTs) &
              t.status.isNotIn(['done']))
          ..orderBy([(t) => OrderingTerm.asc(t.dueAt)]))
        .watch();
  }

  /// Stream of recurring tasks due within the next 3 days for [userId].
  Stream<List<TaskRow>> watchRecurringDueSoon(
      int fromTs, int toTs, String userId) {
    return (select(tasksTable)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.userId.equals(userId) &
              t.isRecurring.equals(true) &
              t.dueAt.isBetweenValues(fromTs, toTs)))
        .watch();
  }

  /// Stream of a single task by ID — used by Task Detail screen.
  /// No userId filter here: if you have the ID you own the task.
  Stream<TaskRow?> watchTaskById(String id) {
    return (select(tasksTable)..where((t) => t.id.equals(id)))
        .watchSingleOrNull();
  }

  /// Stream of all tasks for a given day for [userId] (Calendar Day/Week/Month view).
  ///
  /// Returns tasks where:
  ///   - startAt falls in the day range, OR
  ///   - dueAt falls in the day range, OR
  ///   - status is 'ongoing' (ongoing tasks appear on every calendar day)
  Stream<List<TaskRow>> watchTasksForDay(
      int startOfDay, int endOfDay, String userId) {
    return (select(tasksTable)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.userId.equals(userId) &
              (t.startAt.isBetweenValues(startOfDay, endOfDay) |
                  t.dueAt.isBetweenValues(startOfDay, endOfDay) |
                  t.status.equals('ongoing')))
          ..orderBy([(t) => OrderingTerm.asc(t.startAt)]))
        .watch();
  }

  // ── One-shot reads (Future) ───────────────────────────────────────────────

  /// Get a single task by ID — used when navigating to Task Detail.
  Future<TaskRow?> getTaskById(String id) {
    return (select(tasksTable)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  /// Full-text search across title for [userId] — used by Search screen.
  Future<List<TaskRow>> searchTasks(String query, String userId) {
    final pattern = '%$query%';
    return (select(tasksTable)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.userId.equals(userId) &
              t.title.like(pattern))
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
        .get();
  }

  /// Get tasks filtered by status, priority, and/or category for [userId].
  Future<List<TaskRow>> filterTasks({
    required String userId,
    String? status,
    String? priority,
    String? categoryId,
  }) {
    return (select(tasksTable)
          ..where((t) {
            var expr = t.deletedAt.isNull() & t.userId.equals(userId);
            if (status != null) expr = expr & t.status.equals(status);
            if (priority != null) expr = expr & t.priority.equals(priority);
            if (categoryId != null) {
              expr = expr & t.categoryId.equals(categoryId);
            }
            return expr;
          })
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
        .get();
  }

  // ── Writes ────────────────────────────────────────────────────────────────

  /// Insert a new task row.
  Future<void> insertTask(TasksTableCompanion task) {
    return into(tasksTable).insert(task);
  }

  /// Update an existing task row by ID.
  Future<bool> updateTask(TasksTableCompanion task) {
    return update(tasksTable).replace(task);
  }

  /// Update only the status (and related timestamps) for a task.
  Future<void> updateTaskStatus(
      String id, String newStatus, int updatedAt, int? completedAt) {
    return (update(tasksTable)..where((t) => t.id.equals(id))).write(
      TasksTableCompanion(
        status: Value(newStatus),
        completedAt: Value(completedAt),
        updatedAt: Value(updatedAt),
      ),
    );
  }

  /// Soft-delete a task — sets deleted_at, never removes the row.
  Future<void> softDeleteTask(String id, int deletedAt) {
    return (update(tasksTable)..where((t) => t.id.equals(id))).write(
      TasksTableCompanion(
        deletedAt: Value(deletedAt),
        updatedAt: Value(deletedAt),
      ),
    );
  }

  /// Hard-delete a task (used when purging trash after 30 days).
  Future<void> hardDeleteTask(String id) {
    return (delete(tasksTable)..where((t) => t.id.equals(id))).go();
  }

  /// Update synced_at after a successful backend sync.
  Future<void> markTaskSynced(String id, int syncedAt) {
    return (update(tasksTable)..where((t) => t.id.equals(id))).write(
      TasksTableCompanion(syncedAt: Value(syncedAt)),
    );
  }

  // ── Task Tags ─────────────────────────────────────────────────────────────

  /// Get all tag IDs for a given task.
  Future<List<TaskTagRow>> getTagsForTask(String taskId) {
    return (select(taskTagsTable)
          ..where((t) => t.taskId.equals(taskId)))
        .get();
  }

  /// Replace all tags for a task — delete old, insert new.
  Future<void> setTagsForTask(String taskId, List<String> tagIds) async {
    await (delete(taskTagsTable)
          ..where((t) => t.taskId.equals(taskId)))
        .go();
    for (final tagId in tagIds) {
      await into(taskTagsTable).insert(
        TaskTagsTableCompanion(
          taskId: Value(taskId),
          tagId: Value(tagId),
        ),
      );
    }
  }
}