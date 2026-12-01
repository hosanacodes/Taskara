import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/database/tables/tasks_table.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/models/tag.dart';
import 'package:taskara/models/subtask.dart';
import 'package:taskara/models/recurrence_rule.dart';

const _uuid = Uuid();

/// Repository for all task-related data operations.
///
/// Responsibilities:
/// - Converts TaskRow → Task model (via fromRow)
/// - Generates UUIDs and timestamps before writing
/// - Queues every write to the sync_queue for backend sync
/// - Exposes streams that providers watch
///
/// Every read method now requires a [userId] so that queries are
/// scoped to the current user. Providers pass this in from
/// [currentUserIdProvider].
///
/// Providers call repository methods.
/// Repositories call DAOs.
/// DAOs talk to SQLite.
class TaskRepository {
  final AppDatabase _db;

  TaskRepository(this._db);

  // ── Private helpers ───────────────────────────────────────────────────────

  int get _now => DateTime.now().millisecondsSinceEpoch;

  /// Converts a TaskRow into a full Task model by loading its
  /// related tags, subtasks, and recurrence rule.
  Future<Task> _hydrate(TaskRow row) async {
    // Load tags
    final taskTagRows = await _db.tasksDao.getTagsForTask(row.id);
    final tagIds = taskTagRows.map((tt) => tt.tagId).toList();
    final tagRows = tagIds.isEmpty
        ? <Tag>[]
        : (await _db.tagsDao.getAllTags())
            .where((t) => tagIds.contains(t.id))
            .map(Tag.fromRow)
            .toList();

    // Load subtasks
    final subtaskRows = await _db.subtasksDao.getSubtasksForTask(row.id);
    final subtasks = subtaskRows.map(Subtask.fromRow).toList();

    // Load recurrence rule if present
    RecurrenceRule? recurrence;
    if (row.recurrenceId != null) {
      final ruleRow = await (_db.select(_db.recurrenceRulesTable)
            ..where((r) => r.id.equals(row.recurrenceId!)))
          .getSingleOrNull();
      if (ruleRow != null) recurrence = RecurrenceRule.fromRow(ruleRow);
    }

    return Task.fromRow(row, tags: tagRows, subtasks: subtasks, recurrence: recurrence);
  }

  /// Adds an entry to the sync queue so the SyncService
  /// can push this change to the backend when online.
  Future<void> _enqueue(String entityId, String operation, Map<String, dynamic> payload) async {
    await _db.into(_db.syncQueueTable).insert(
      SyncQueueTableCompanion(
        id: Value(_uuid.v4()),
        entityType: const Value('task'),
        entityId: Value(entityId),
        operation: Value(operation),
        payload: Value(jsonEncode(payload)),
        createdAt: Value(_now),
        attempts: const Value(0),
      ),
    );
  }

  // ── Streams — watched by providers ───────────────────────────────────────

  /// Stream of today's tasks for [userId] — powers Dashboard Today card.
  Stream<List<Task>> watchTodayTasks(String userId) {
    final now = DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day)
        .millisecondsSinceEpoch;
    final endOfDay = DateTime(now.year, now.month, now.day, 23, 59, 59)
        .millisecondsSinceEpoch;

    return _db.tasksDao
        .watchTodayTasks(startOfDay, endOfDay, userId)
        .asyncMap((rows) async => Future.wait(rows.map(_hydrate)));
  }

  /// Stream of overdue tasks for [userId] — powers Dashboard Overdue card.
  Stream<List<Task>> watchOverdueTasks(String userId) {
    return _db.tasksDao
        .watchOverdueTasks(_now, userId)
        .asyncMap((rows) async => Future.wait(rows.map(_hydrate)));
  }

  /// Stream of urgent + high priority tasks for [userId] — powers Priority Flags card.
  Stream<List<Task>> watchPriorityFlagTasks(String userId) {
    return _db.tasksDao
        .watchPriorityFlagTasks(userId)
        .asyncMap((rows) async => Future.wait(rows.map(_hydrate)));
  }

  /// Stream of tasks in the next 3 days for [userId] — powers Upcoming card.
  Stream<List<Task>> watchUpcomingTasks(String userId) {
    final from = _now;
    final to = DateTime.now()
        .add(const Duration(days: 3))
        .millisecondsSinceEpoch;
    return _db.tasksDao
        .watchUpcomingTasks(from, to, userId)
        .asyncMap((rows) async => Future.wait(rows.map(_hydrate)));
  }

  /// Stream of recurring tasks due in next 3 days for [userId] — powers Recurring Due Soon card.
  Stream<List<Task>> watchRecurringDueSoon(String userId) {
    final from = _now;
    final to = DateTime.now()
        .add(const Duration(days: 3))
        .millisecondsSinceEpoch;
    return _db.tasksDao
        .watchRecurringDueSoon(from, to, userId)
        .asyncMap((rows) async => Future.wait(rows.map(_hydrate)));
  }

  /// Stream of the open tasks of [userId], plus those completed since
  /// [startOfToday] — the input to the dashboard rules.
  Stream<List<Task>> watchDashboardTasks(String userId, DateTime startOfToday) {
    return _db.tasksDao
        .watchDashboardTasks(userId, startOfToday.millisecondsSinceEpoch)
        .asyncMap((rows) async => Future.wait(rows.map(_hydrate)));
  }

  /// Stream of whether [userId] has any task at all.
  Stream<bool> watchHasAnyTask(String userId) {
    return _db.tasksDao.watchHasAnyTask(userId);
  }

  /// Stream of a single task by ID — watched by Task Detail screen.
  Stream<Task?> watchTaskById(String id) {
    return _db.tasksDao.watchTaskById(id).asyncMap((row) async {
      if (row == null) return null;
      return _hydrate(row);
    });
  }

  /// Stream of tasks for a specific day for [userId] — used by all Calendar views.
  ///
  /// Rolling rules:
  ///   - Ongoing: appear every day, no restriction.
  ///   - Done: only on their completedAt day.
  ///   - Pending explicitly scheduled for a future day (startAt = that day):
  ///     shown on that future day as planned.
  ///   - Pending rolling tasks (no startAt, or startAt in the past):
  ///     appear only up to TODAY. They roll forward one day at a time as
  ///     each day actually arrives — never shown on days that haven't happened yet.
  ///
  /// The [day] is normalised to midnight so the same calendar date always maps
  /// to the same query regardless of the time component passed in.
  Stream<List<Task>> watchTasksForDay(DateTime day, String userId) {
    final normalised  = DateTime(day.year, day.month, day.day);
    final today       = DateTime.now();
    final todayNorm   = DateTime(today.year, today.month, today.day);
    final isFutureDay = normalised.isAfter(todayNorm);

    final startOfDay = normalised.millisecondsSinceEpoch;
    final endOfDay   =
        DateTime(day.year, day.month, day.day, 23, 59, 59)
            .millisecondsSinceEpoch;

    return _db.tasksDao
        .watchTasksForDay(startOfDay, endOfDay, userId)
        .asyncMap((rows) async {
          final tasks = await Future.wait(rows.map(_hydrate));

          if (!isFutureDay) return tasks;

          // For future calendar days: strip out any pending task that is only
          // there because of rolling. Keep only:
          //   - ongoing (always shown)
          //   - done (pinned to completedAt — already gated by the DAO)
          //   - pending with startAt explicitly on this future day
          return tasks.where((t) {
            if (t.isOngoing) return true;
            if (t.isDone)    return true;
            if (!t.isPending) return false;
            if (t.startAt == null) return false;
            final startDay = DateTime(
                t.startAt!.year, t.startAt!.month, t.startAt!.day);
            return startDay == normalised;
          }).toList();
        });
  }

  // ── One-shot reads ────────────────────────────────────────────────────────

  /// Search tasks by title for [userId] — used by Search screen.
  Future<List<Task>> searchTasks(String query, String userId) async {
    final rows = await _db.tasksDao.searchTasks(query, userId);
    return Future.wait(rows.map(_hydrate));
  }

  /// Filter tasks by status, priority, category for [userId] — used by Search screen.
  Future<List<Task>> filterTasks({
    required String userId,
    String? status,
    String? priority,
    String? categoryId,
  }) async {
    final rows = await _db.tasksDao.filterTasks(
      userId: userId,
      status: status,
      priority: priority,
      categoryId: categoryId,
    );
    return Future.wait(rows.map(_hydrate));
  }

  // ── Writes ────────────────────────────────────────────────────────────────

  /// Create a new task and enqueue it for sync.
  Future<Task> createTask({
    required String userId,
    required String title,
    String? description,
    String status = 'pending',
    String priority = 'medium',
    DateTime? startAt,
    DateTime? dueAt,
    int? durationMins,
    String? categoryId,
    bool isRecurring = false,
    String? recurrenceId,
    List<String> tagIds = const [],
  }) async {
    final id = _uuid.v4();
    final now = _now;

    final companion = TasksTableCompanion(
      id: Value(id),
      userId: Value(userId),
      title: Value(title),
      description: Value(description),
      status: Value(status),
      priority: Value(priority),
      startAt: Value(startAt?.millisecondsSinceEpoch),
      dueAt: Value(dueAt?.millisecondsSinceEpoch),
      durationMins: Value(durationMins),
      categoryId: Value(categoryId),
      isRecurring: Value(isRecurring),
      recurrenceId: Value(recurrenceId),
      completedAt: Value(status == 'done' ? now : null),
      createdAt: Value(now),
      updatedAt: Value(now),
    );

    await _db.tasksDao.insertTask(companion);
    if (tagIds.isNotEmpty) {
      await _db.tasksDao.setTagsForTask(id, tagIds);
    }

    final row = await _db.tasksDao.getTaskById(id);
    final task = await _hydrate(row!);
    await _enqueue(id, 'create', task.toJson());
    return task;
  }

  /// Update an existing task and enqueue for sync.
  Future<Task> updateTask(Task task) async {
    final now = _now;
    // A done task keeps its completion time or gets one now; others have none.
    final completedAt = task.isDone
        ? task.completedAt ?? DateTime.fromMillisecondsSinceEpoch(now)
        : null;
    final companion = TasksTableCompanion(
      id: Value(task.id),
      userId: Value(task.userId),
      title: Value(task.title),
      description: Value(task.description),
      status: Value(task.status),
      priority: Value(task.priority),
      startAt: Value(task.startAt?.millisecondsSinceEpoch),
      dueAt: Value(task.dueAt?.millisecondsSinceEpoch),
      durationMins: Value(task.durationMins),
      categoryId: Value(task.categoryId),
      isRecurring: Value(task.isRecurring),
      recurrenceId: Value(task.recurrenceId),
      completedAt: Value(completedAt?.millisecondsSinceEpoch),
      createdAt: Value(task.createdAt.millisecondsSinceEpoch),
      updatedAt: Value(now),
    );

    await _db.tasksDao.updateTask(companion);
    await _db.tasksDao.setTagsForTask(
        task.id, task.tags.map((t) => t.id).toList());

    // Built with the constructor because copyWith cannot clear completedAt.
    final updated = Task(
      id: task.id,
      userId: task.userId,
      title: task.title,
      description: task.description,
      status: task.status,
      priority: task.priority,
      startAt: task.startAt,
      dueAt: task.dueAt,
      durationMins: task.durationMins,
      categoryId: task.categoryId,
      recurrenceId: task.recurrenceId,
      isRecurring: task.isRecurring,
      completedAt: completedAt,
      createdAt: task.createdAt,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(now),
      deletedAt: task.deletedAt,
      tags: task.tags,
      subtasks: task.subtasks,
      recurrence: task.recurrence,
    );
    await _enqueue(task.id, 'update', updated.toJson());
    return updated;
  }

  /// Change task status with proper side effects (start_at, completed_at).
  Future<void> updateStatus(String id, String newStatus) async {
    final now = _now;
    int? completedAt;

    if (newStatus == 'done') completedAt = now;
    if (newStatus == 'pending') completedAt = null;

    await _db.tasksDao.updateTaskStatus(id, newStatus, now, completedAt);

    final row = await _db.tasksDao.getTaskById(id);
    if (row != null) {
      final task = await _hydrate(row);
      await _enqueue(id, 'update', task.toJson());
    }
  }

  /// Soft-delete a task and enqueue deletion for sync.
  Future<void> deleteTask(String id) async {
    final now = _now;
    await _db.tasksDao.softDeleteTask(id, now);
    await _enqueue(id, 'delete', {'id': id});
  }
}