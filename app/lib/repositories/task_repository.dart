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

  /// Stream of today's tasks — powers Dashboard Today card.
  Stream<List<Task>> watchTodayTasks() {
    final now = DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day)
        .millisecondsSinceEpoch;
    final endOfDay = DateTime(now.year, now.month, now.day, 23, 59, 59)
        .millisecondsSinceEpoch;

    return _db.tasksDao
        .watchTodayTasks(startOfDay, endOfDay)
        .asyncMap((rows) async => Future.wait(rows.map(_hydrate)));
  }

  /// Stream of overdue tasks — powers Dashboard Overdue card.
  Stream<List<Task>> watchOverdueTasks() {
    return _db.tasksDao
        .watchOverdueTasks(_now)
        .asyncMap((rows) async => Future.wait(rows.map(_hydrate)));
  }

  /// Stream of urgent + high priority tasks — powers Priority Flags card.
  Stream<List<Task>> watchPriorityFlagTasks() {
    return _db.tasksDao
        .watchPriorityFlagTasks()
        .asyncMap((rows) async => Future.wait(rows.map(_hydrate)));
  }

  /// Stream of tasks in the next 3 days — powers Upcoming card.
  Stream<List<Task>> watchUpcomingTasks() {
    final from = _now;
    final to = DateTime.now()
        .add(const Duration(days: 3))
        .millisecondsSinceEpoch;
    return _db.tasksDao
        .watchUpcomingTasks(from, to)
        .asyncMap((rows) async => Future.wait(rows.map(_hydrate)));
  }

  /// Stream of recurring tasks due in next 3 days — powers Recurring Due Soon card.
  Stream<List<Task>> watchRecurringDueSoon() {
    final from = _now;
    final to = DateTime.now()
        .add(const Duration(days: 3))
        .millisecondsSinceEpoch;
    return _db.tasksDao
        .watchRecurringDueSoon(from, to)
        .asyncMap((rows) async => Future.wait(rows.map(_hydrate)));
  }

  /// Stream of a single task — watched by Task Detail screen.
  Stream<Task?> watchTaskById(String id) {
    return _db.tasksDao.watchTaskById(id).asyncMap((row) async {
      if (row == null) return null;
      return _hydrate(row);
    });
  }

  /// Stream of tasks for a specific day — used by Calendar Day View.
  Stream<List<Task>> watchTasksForDay(DateTime day) {
    final startOfDay =
        DateTime(day.year, day.month, day.day).millisecondsSinceEpoch;
    final endOfDay =
        DateTime(day.year, day.month, day.day, 23, 59, 59).millisecondsSinceEpoch;
    return _db.tasksDao
        .watchTasksForDay(startOfDay, endOfDay)
        .asyncMap((rows) async => Future.wait(rows.map(_hydrate)));
  }

  // ── One-shot reads ────────────────────────────────────────────────────────

  /// Search tasks by title — used by Search screen.
  Future<List<Task>> searchTasks(String query) async {
    final rows = await _db.tasksDao.searchTasks(query);
    return Future.wait(rows.map(_hydrate));
  }

  /// Filter tasks by status, priority, category — used by Search screen.
  Future<List<Task>> filterTasks({
    String? status,
    String? priority,
    String? categoryId,
  }) async {
    final rows = await _db.tasksDao.filterTasks(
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
      completedAt: Value(task.completedAt?.millisecondsSinceEpoch),
      createdAt: Value(task.createdAt.millisecondsSinceEpoch),
      updatedAt: Value(now),
    );

    await _db.tasksDao.updateTask(companion);
    await _db.tasksDao.setTagsForTask(
        task.id, task.tags.map((t) => t.id).toList());

    final updated = task.copyWith(updatedAt: DateTime.fromMillisecondsSinceEpoch(now));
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