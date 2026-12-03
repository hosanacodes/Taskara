import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/database/tables/tasks_table.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/models/tag.dart';
import 'package:taskara/models/subtask.dart';
import 'package:taskara/models/recurrence_rule.dart';
import 'package:taskara/repositories/recurrence_repository.dart';
import 'package:taskara/services/recurrence_instance.dart';

const _uuid = Uuid();

/// A week's recurring tasks, and the dates the open ones' rules produce later
/// in that week.
typedef RecurringWeekTasks = ({List<Task> tasks, List<DateTime> projected});

/// What a span of calendar days is built from: see
/// [TaskRepository.watchCalendarTasks].
typedef CalendarTasks = ({
  List<Task> tasks,
  Map<String, RecurrenceRule> rules,
  Map<String, int> seriesCounts,
});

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
  final RecurrenceRepository _rules;

  TaskRepository(this._db) : _rules = RecurrenceRepository(_db);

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

  /// Stream of the recurring tasks of [userId] due in the week that starts at
  /// [weekStart] (local midnight), any status, each with its rule. Also gives
  /// the dates the rules of the open ones produce later in that week.
  Stream<RecurringWeekTasks> watchRecurringWeek(
    String userId,
    DateTime weekStart,
  ) {
    final weekEnd =
        DateTime(weekStart.year, weekStart.month, weekStart.day + 7);
    return _db.tasksDao
        .watchRecurringTasksDueBetween(
          userId,
          weekStart.millisecondsSinceEpoch,
          weekEnd.millisecondsSinceEpoch,
        )
        .asyncMap((rows) async {
      final tasks = await Future.wait(rows.map(_hydrate));
      final projected = <DateTime>[];
      for (final task in tasks) {
        final rule = task.recurrence;
        final due = task.dueAt;
        if (task.isDone || rule == null || due == null) continue;
        projected.addAll(await _rules.occurrencesBetween(
          rule,
          after: due.toLocal(),
          before: weekEnd,
        ));
      }
      return (tasks: tasks, projected: projected);
    });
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

  /// Stream of what the calendar needs for the days [first] to [last], both
  /// included: the tasks of [userId] due on them, any status, plus the open
  /// repeating ones due earlier; the rules of the repeating ones; and, for
  /// each rule with a number of times, how many tasks it already has.
  ///
  /// The tasks carry no tags or subtasks, so they must not be saved back with
  /// [updateTask], which would clear their tags.
  Stream<CalendarTasks> watchCalendarTasks(
    String userId,
    DateTime first,
    DateTime last,
  ) {
    final from = DateTime(first.year, first.month, first.day);
    final to = DateTime(last.year, last.month, last.day + 1);

    return _db.tasksDao
        .watchCalendarTasks(
          userId,
          from.millisecondsSinceEpoch,
          to.millisecondsSinceEpoch,
        )
        .asyncMap((rows) async {
      final tasks = <Task>[];
      final rules = <String, RecurrenceRule>{};
      for (final row in rows) {
        final ruleRow = row.rule;
        final rule =
            ruleRow == null ? null : RecurrenceRule.fromRow(ruleRow);
        if (rule != null) rules[rule.id] = rule;
        tasks.add(Task.fromRow(row.task, recurrence: rule));
      }

      final seriesCounts = <String, int>{};
      for (final rule in rules.values) {
        if (rule.maxCount == null) continue;
        seriesCounts[rule.id] = await _rules.countLiveTasks(rule.id);
      }
      return (tasks: tasks, rules: rules, seriesCounts: seriesCounts);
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
  ///
  /// With [repeat], a recurrence rule is saved first and the task joins it.
  /// A repeating task needs a [dueAt].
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
    RecurrenceSettings? repeat,
  }) async {
    if (repeat != null && dueAt == null) {
      throw ArgumentError('A repeating task needs a due date.');
    }
    final id = _uuid.v4();
    final now = _now;

    return _db.transaction(() async {
      if (repeat != null) {
        final rule = await _rules.createRule(
          userId: userId,
          settings: _withDueDay(repeat, dueAt!),
          now: DateTime.fromMillisecondsSinceEpoch(now),
        );
        isRecurring = true;
        recurrenceId = rule.id;
      }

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

      // A repeating task created already done starts its series at once.
      if (task.isDone) await _createNextInSeries(id, now);
      return task;
    });
  }

  /// Update an existing task and enqueue for sync.
  ///
  /// [repeatOn] null leaves the repeat settings as they are on [task]. False
  /// stops the series at this task; it keeps its rule, so history stays
  /// linked. True saves [repeat] to the task's rule, or to a new rule when it
  /// has none; a changed rule only affects the tasks created from then on.
  ///
  /// When the task becomes done, the next task of its series is created.
  Future<Task> updateTask(
    Task task, {
    bool? repeatOn,
    RecurrenceSettings? repeat,
  }) async {
    if (repeatOn == true && (repeat == null || task.dueAt == null)) {
      throw ArgumentError('A repeating task needs settings and a due date.');
    }
    final now = _now;

    return _db.transaction(() async {
      final before = await _db.tasksDao.getTaskById(task.id);
      final saved = await _applyRepeat(task, repeatOn, repeat, now);
      final updated = await _writeTask(saved, now);
      if (before != null && before.status != 'done' && updated.isDone) {
        await _createNextInSeries(updated.id, now);
      }
      return updated;
    });
  }

  /// [task] with its repeat settings applied as [updateTask] describes.
  Future<Task> _applyRepeat(
    Task task,
    bool? repeatOn,
    RecurrenceSettings? repeat,
    int now,
  ) async {
    if (repeatOn == null) return task;
    if (!repeatOn) return task.copyWith(isRecurring: false);

    final settings = _withDueDay(repeat!, task.dueAt!);
    final current = task.recurrenceId == null
        ? null
        : await _rules.getRule(task.recurrenceId!);
    final RecurrenceRule? rule;
    if (current == null) {
      rule = await _rules.createRule(
        userId: task.userId,
        settings: settings,
        now: DateTime.fromMillisecondsSinceEpoch(now),
      );
    } else if (!settings.matches(current)) {
      rule = await _rules.updateRule(current.id, settings);
    } else {
      rule = current;
    }
    return task.copyWith(
      isRecurring: true,
      recurrenceId: rule!.id,
      recurrence: rule,
    );
  }

  /// Writes [task] over its row and enqueues the update.
  Future<Task> _writeTask(Task task, int now) async {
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
  ///
  /// When the task becomes done, the next task of its series is created.
  Future<void> updateStatus(String id, String newStatus) async {
    final now = _now;
    int? completedAt;

    if (newStatus == 'done') completedAt = now;
    if (newStatus == 'pending') completedAt = null;

    await _db.transaction(() async {
      final before = await _db.tasksDao.getTaskById(id);
      await _db.tasksDao.updateTaskStatus(id, newStatus, now, completedAt);

      final row = await _db.tasksDao.getTaskById(id);
      if (row != null) {
        final task = await _hydrate(row);
        await _enqueue(id, 'update', task.toJson());
      }

      if (before != null && before.status != 'done' && newStatus == 'done') {
        await _createNextInSeries(id, now);
      }
    });
  }

  // ── Recurring series ──────────────────────────────────────────────────────

  /// The settings as saved: weekdays for weekly only, and a monthly rule
  /// repeats on the day of the task's due date.
  static RecurrenceSettings _withDueDay(
    RecurrenceSettings settings,
    DateTime dueAt,
  ) {
    return RecurrenceSettings(
      frequency: settings.frequency,
      interval: settings.interval,
      daysOfWeek: settings.frequency == 'weekly' ? settings.daysOfWeek : null,
      dayOfMonth: settings.frequency == 'monthly' ? dueAt.day : null,
      endDate: settings.endDate,
      maxCount: settings.maxCount,
    );
  }

  /// Creates the task after [completedId] in its series, unless the task no
  /// longer repeats, an open task of the series already exists, or the series
  /// has ended. Runs inside the caller's transaction.
  Future<void> _createNextInSeries(String completedId, int nowMs) async {
    final row = await _db.tasksDao.getTaskById(completedId);
    final ruleId = row?.recurrenceId;
    if (row == null || !row.isRecurring || ruleId == null) return;

    final rule = await _rules.getRule(ruleId);
    if (rule == null) return;
    if (await _rules.findOpenTask(ruleId) != null) return;

    final next = nextRecurringTask(
      completed: await _hydrate(row),
      rule: rule,
      existingCount: await _rules.countLiveTasks(ruleId),
      now: DateTime.fromMillisecondsSinceEpoch(nowMs),
      newId: _uuid.v4,
    );
    if (next == null) return;

    await _db.tasksDao.insertTask(TasksTableCompanion(
      id: Value(next.id),
      userId: Value(next.userId),
      title: Value(next.title),
      description: Value(next.description),
      status: Value(next.status),
      priority: Value(next.priority),
      startAt: Value(next.startAt?.millisecondsSinceEpoch),
      dueAt: Value(next.dueAt?.millisecondsSinceEpoch),
      durationMins: Value(next.durationMins),
      categoryId: Value(next.categoryId),
      isRecurring: Value(next.isRecurring),
      recurrenceId: Value(next.recurrenceId),
      createdAt: Value(nowMs),
      updatedAt: Value(nowMs),
    ));
    await _db.tasksDao
        .setTagsForTask(next.id, next.tags.map((t) => t.id).toList());
    for (final subtask in next.subtasks) {
      await _db.subtasksDao.insertSubtask(SubtasksTableCompanion(
        id: Value(subtask.id),
        taskId: Value(next.id),
        title: Value(subtask.title),
        isDone: const Value(false),
        position: Value(subtask.position),
        createdAt: Value(nowMs),
        updatedAt: Value(nowMs),
      ));
    }

    final created = await _hydrate((await _db.tasksDao.getTaskById(next.id))!);
    await _enqueue(next.id, 'create', created.toJson());
  }

  /// Soft-delete a task and enqueue deletion for sync.
  Future<void> deleteTask(String id) async {
    final now = _now;
    await _db.tasksDao.softDeleteTask(id, now);
    await _enqueue(id, 'delete', {'id': id});
  }
}