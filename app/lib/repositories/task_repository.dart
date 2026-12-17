import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/database/tables/tasks_table.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/models/task_form_values.dart';
import 'package:taskara/models/tag.dart';
import 'package:taskara/models/subtask.dart';
import 'package:taskara/models/recurrence_rule.dart';
import 'package:taskara/repositories/recurrence_repository.dart';
import 'package:taskara/services/recurrence_instance.dart';

/// The sync queue's entity type for sub-tasks.
const String subtaskEntity = 'subtask';

/// What a queued create or update of [task] sends: the task, and under
/// "tag_names" the cleaned names of the tags it is linked to now. The names
/// are read from the database, because [task] may not hold its tags. The
/// server takes the list as all of the task's tags, so an empty one means it
/// has none.
Future<Map<String, dynamic>> taskSyncPayload(AppDatabase db, Task task) async {
  final names = <String>{};
  for (final row in await db.tagsDao.getTagsForTask(task.id)) {
    final name = cleanTagName(row.name);
    if (name != null) names.add(name);
  }
  final sorted = names.toList()..sort();
  return {...task.toJson(), 'tag_names': sorted};
}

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

  /// Queues a create or update of [task], with the tags it is linked to now,
  /// so its links are written before this is called.
  Future<void> _enqueueTask(Task task, String operation) async {
    await _enqueue(task.id, operation, await taskSyncPayload(_db, task));
  }

  /// Queues the whole sub-task [row] for upload as [operation]. [queuedAt]
  /// is the item's place in the queue, now when not given.
  Future<void> _enqueueSubtask(
    SubtaskRow row,
    String operation, {
    int? queuedAt,
  }) async {
    await _db.into(_db.syncQueueTable).insert(
      SyncQueueTableCompanion(
        id: Value(_uuid.v4()),
        entityType: const Value(subtaskEntity),
        entityId: Value(row.id),
        operation: Value(operation),
        payload: Value(jsonEncode(Subtask.fromRow(row).toJson())),
        createdAt: Value(queuedAt ?? _now),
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

  /// Stream of the three tasks of [userId] finished last, latest first, without
  /// their tags, sub-tasks or repeat rules.
  Stream<List<Task>> watchLastDoneTasks(String userId) {
    return _db.tasksDao
        .watchLastDoneTasks(userId, 3)
        .map((rows) => [for (final row in rows) Task.fromRow(row)]);
  }

  /// Stream of the events of [userId] that may cover the day that starts at
  /// [startOfDay] (local midnight), one that ends at that midnight included,
  /// without their tags, sub-tasks or repeat rules.
  Stream<List<Task>> watchEventsOfDay(String userId, DateTime startOfDay) {
    final next =
        DateTime(startOfDay.year, startOfDay.month, startOfDay.day + 1);
    return _db.tasksDao
        .watchEventsBetween(
          userId,
          startOfDay.millisecondsSinceEpoch,
          next.millisecondsSinceEpoch,
        )
        .map((rows) => [for (final row in rows) Task.fromRow(row)]);
  }

  /// Stream of the events of [userId] with any part on the day that starts at
  /// [startOfDay] (local midnight) or later, without their tags, sub-tasks or
  /// repeat rules.
  Stream<List<Task>> watchEventsFrom(String userId, DateTime startOfDay) {
    // The latest moment a DateTime can hold, so nothing is too far off.
    const noEnd = 8640000000000000;
    return _db.tasksDao
        .watchEventsBetween(userId, startOfDay.millisecondsSinceEpoch, noEnd)
        .map((rows) => [for (final row in rows) Task.fromRow(row)]);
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

  /// Stream of every non-deleted task of [userId], any status, without their
  /// tags, sub-tasks or repeat rules, so they must not be saved back with
  /// [updateTask], which would clear their tags. Powers Search.
  Stream<List<Task>> watchAllTasks(String userId) {
    return _db.tasksDao
        .watchAllTasks(userId)
        .map((rows) => [for (final row in rows) Task.fromRow(row)]);
  }

  /// Stream of a single task by ID — watched by Task Detail screen. Emits
  /// again when the task, its sub-tasks or its tags change.
  Stream<Task?> watchTaskById(String id) {
    return _db.tasksDao.watchTaskById(id).asyncMap((row) async {
      if (row == null) return null;
      return _hydrate(row);
    });
  }

  /// Task [id] as it is stored now, deleted or not, without its tags,
  /// sub-tasks or repeat rule; null when there is no such task. For what only
  /// needs its own fields, such as its reminder.
  Future<Task?> findTask(String id) async {
    final row = await _db.tasksDao.getTaskById(id);
    return row == null ? null : Task.fromRow(row);
  }

  /// The pending tasks of [userId], not deleted, that have a reminder and a
  /// due date, without their tags, sub-tasks or repeat rules.
  Future<List<Task>> reminderTasks(String userId) async {
    final rows = await _db.tasksDao.getReminderTasks(userId);
    return [for (final row in rows) Task.fromRow(row)];
  }

  /// The tasks of [userId] that are not done, not deleted and have a due date,
  /// without their tags, sub-tasks or repeat rules.
  Future<List<Task>> overdueAlertTasks(String userId) async {
    final rows = await _db.tasksDao.getOverdueAlertTasks(userId);
    return [for (final row in rows) Task.fromRow(row)];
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
        kind: const Value('task'),
        startAt: Value(startAt?.millisecondsSinceEpoch),
        dueAt: Value(dueAt?.millisecondsSinceEpoch),
        endAt: const Value(null),
        isAllDay: const Value(false),
        location: const Value(null),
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
      await _enqueueTask(task, 'create');

      // A repeating task created already done starts its series at once.
      if (task.isDone) await _createNextInSeries(id, now);
      return task;
    });
  }

  // ── Task form ─────────────────────────────────────────────────────────────

  /// The user's tags named in [names], in order, each found or created. Names
  /// are cleaned first; empty ones and repeats are left out. Nothing is
  /// queued for tags.
  Future<List<Tag>> _tagsNamed(List<String> names, String userId) async {
    final tags = <Tag>[];
    final seen = <String>{};
    for (final raw in names) {
      final name = cleanTagName(raw);
      if (name == null || !seen.add(name)) continue;
      tags.add(Tag.fromRow(await _db.tagsDao.findOrCreateTag(name, userId)));
    }
    return tags;
  }

  /// Creates the task the form holds, pending and with no start, in one
  /// transaction with its recurrence rule, its tags and one sub-task for each
  /// title that is not blank. Queues the rule, the task and each sub-task for
  /// sync. A repeating task needs a date.
  ///
  /// An event is saved the same way, with its end and place, a medium priority,
  /// no duration and no sub-tasks.
  Future<Task> createTaskFromForm({
    required String userId,
    required TaskFormValues values,
  }) async {
    final dueAt = values.dueAt;
    final repeat = values.repeat;
    if (repeat != null && dueAt == null) {
      throw ArgumentError('A repeating task needs a due date.');
    }
    final location = values.location?.trim() ?? '';
    final id = _uuid.v4();
    final now = _now;

    return _db.transaction(() async {
      String? recurrenceId;
      if (repeat != null) {
        final rule = await _rules.createRule(
          userId: userId,
          settings: _withDueDay(repeat, dueAt!),
          now: DateTime.fromMillisecondsSinceEpoch(now),
        );
        recurrenceId = rule.id;
      }

      await _db.tasksDao.insertTask(TasksTableCompanion(
        id: Value(id),
        userId: Value(userId),
        title: Value(values.title),
        description: Value(values.description),
        status: const Value('pending'),
        priority: Value(values.isEvent ? 'medium' : values.priority),
        kind: Value(values.kind),
        startAt: const Value(null),
        dueAt: Value(dueAt?.millisecondsSinceEpoch),
        endAt: Value(values.endAt?.millisecondsSinceEpoch),
        isAllDay: Value(values.eventAllDay),
        location: Value(
          values.isEvent && location.isNotEmpty ? location : null,
        ),
        durationMins: Value(values.isEvent ? null : values.durationMins),
        reminderMins: Value(values.reminderMins),
        categoryId: Value(values.categoryId),
        isRecurring: Value(repeat != null),
        recurrenceId: Value(recurrenceId),
        createdAt: Value(now),
        updatedAt: Value(now),
      ));

      final tags = await _tagsNamed(values.tagNames, userId);
      if (tags.isNotEmpty) {
        await _db.tasksDao
            .setTagsForTask(id, tags.map((t) => t.id).toList());
      }

      var position = 0;
      for (final raw in values.isEvent ? const <String>[] : values.subtaskTitles) {
        final title = raw.trim();
        if (title.isEmpty) continue;
        await _db.subtasksDao.insertSubtask(SubtasksTableCompanion(
          id: Value(_uuid.v4()),
          taskId: Value(id),
          title: Value(title),
          isDone: const Value(false),
          position: Value(position++),
          createdAt: Value(now),
          updatedAt: Value(now),
        ));
      }

      // The task first, then its sub-tasks, so the server knows the task.
      final task = await _hydrate((await _db.tasksDao.getTaskById(id))!);
      await _enqueueTask(task, 'create');
      var queuedAt = _now;
      for (final row in await _db.subtasksDao.getSubtasksForTask(id)) {
        await _enqueueSubtask(row, 'create', queuedAt: ++queuedAt);
      }
      return task;
    });
  }

  /// Saves the form's values over task [taskId] exactly as given: a null
  /// value clears what was stored, and the tags become the ones named.
  ///
  /// Status, completion time and sub-tasks are left alone. The start is
  /// cleared only when the due date changed. A null repeat stops the series
  /// at this task, which keeps its rule; otherwise repeat is saved as
  /// [updateTask] does, except that a monthly rule on a day of the month is
  /// left alone when neither the date nor the repeat changed. Queues the task
  /// for sync.
  Future<Task> updateTaskFromForm({
    required String taskId,
    required TaskFormValues values,
  }) async {
    final dueAt = values.dueAt;
    final repeat = values.repeat;
    if (repeat != null && dueAt == null) {
      throw ArgumentError('A repeating task needs a due date.');
    }
    final now = _now;

    return _db.transaction(() async {
      final row = await _db.tasksDao.getTaskById(taskId);
      if (row == null) throw StateError('No task $taskId to update.');
      final before = await _hydrate(row);
      // Values that hold no event leave what makes a saved one an event.
      final isEvent = values.isEvent;
      if (isEvent && !before.isEvent) {
        throw ArgumentError('A task does not turn into an event.');
      }
      // An event saved as it is writes nothing.
      if (isEvent &&
          values.sameEventAs(
            TaskFormValues.fromTask(before, before.recurrence),
          )) {
        return before;
      }
      final location = values.location?.trim() ?? '';
      final dueChanged = before.dueAt?.millisecondsSinceEpoch !=
          dueAt?.millisecondsSinceEpoch;

      // Built with the constructor because copyWith cannot clear a value.
      final edited = Task(
        id: before.id,
        userId: before.userId,
        title: values.title,
        description: values.description,
        status: before.status,
        priority: isEvent ? 'medium' : values.priority,
        kind: before.kind,
        startAt: dueChanged ? null : before.startAt,
        dueAt: dueAt,
        endAt: isEvent ? values.endAt : before.endAt,
        eventAllDay: isEvent ? values.eventAllDay : before.eventAllDay,
        location: !isEvent
            ? before.location
            : location.isEmpty
                ? null
                : location,
        durationMins: isEvent ? null : values.durationMins,
        reminderMins: values.reminderMins,
        categoryId: values.categoryId,
        recurrenceId: before.recurrenceId,
        isRecurring: before.isRecurring,
        completedAt: before.completedAt,
        createdAt: before.createdAt,
        updatedAt: before.updatedAt,
        deletedAt: before.deletedAt,
        tags: await _tagsNamed(values.tagNames, before.userId),
        subtasks: before.subtasks,
        recurrence: before.recurrence,
      );

      // A series on day 31 has its February task on the 28th. Taking the day
      // from that date would move the whole series, so while the date and the
      // repeat stay as they were, so does the rule.
      final rule = before.recurrence;
      final wasDue = before.dueAt;
      final keepsRule = before.isRecurring &&
          rule != null &&
          rule.frequency == 'monthly' &&
          rule.weekOfMonth == null &&
          rule.dayOfMonth != null &&
          repeat != null &&
          repeat.frequency == 'monthly' &&
          repeat.weekOfMonth == null &&
          (repeat.dayOfMonth == null || repeat.dayOfMonth == rule.dayOfMonth) &&
          repeat.interval == rule.interval &&
          repeat.endDate == rule.endDate &&
          repeat.maxCount == rule.maxCount &&
          wasDue != null &&
          dueAt != null &&
          wasDue.year == dueAt.year &&
          wasDue.month == dueAt.month &&
          wasDue.day == dueAt.day;
      final saved = keepsRule
          ? edited
          : await _applyRepeat(edited, repeat != null, repeat, now);
      return _writeTask(saved, now);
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
      kind: Value(task.kind),
      startAt: Value(task.startAt?.millisecondsSinceEpoch),
      dueAt: Value(task.dueAt?.millisecondsSinceEpoch),
      endAt: Value(task.endAt?.millisecondsSinceEpoch),
      isAllDay: Value(task.eventAllDay),
      location: Value(task.location),
      durationMins: Value(task.durationMins),
      reminderMins: Value(task.reminderMins),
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
      kind: task.kind,
      startAt: task.startAt,
      dueAt: task.dueAt,
      endAt: task.endAt,
      eventAllDay: task.eventAllDay,
      location: task.location,
      durationMins: task.durationMins,
      reminderMins: task.reminderMins,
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
    await _enqueueTask(updated, 'update');
    return updated;
  }

  /// Change task status with proper side effects (start_at, completed_at).
  ///
  /// When the task becomes done, the next task of its series is created. When
  /// a done task is re-opened, that next task is removed again if nothing has
  /// been done to it: see [_removeUntouchedNext].
  ///
  /// Does nothing for an event, which is never ticked.
  Future<void> updateStatus(String id, String newStatus) async {
    final now = _now;
    int? completedAt;

    if (newStatus == 'done') completedAt = now;
    if (newStatus == 'pending') completedAt = null;

    await _db.transaction(() async {
      final before = await _db.tasksDao.getTaskById(id);
      if (before != null && before.kind == 'event') return;
      // Before the write below, which clears the completion time this reads.
      if (before != null && before.status == 'done' && newStatus != 'done') {
        await _removeUntouchedNext(before, now);
      }
      await _db.tasksDao.updateTaskStatus(id, newStatus, now, completedAt);

      final row = await _db.tasksDao.getTaskById(id);
      if (row != null) {
        final task = await _hydrate(row);
        await _enqueueTask(task, 'update');
      }

      if (before != null && before.status != 'done' && newStatus == 'done') {
        await _createNextInSeries(id, now);
      }
    });
  }

  // ── Recurring series ──────────────────────────────────────────────────────

  /// The settings as saved: weekdays for weekly only, and a monthly rule
  /// repeats on the day of the task's due date, or with a week of the month
  /// on that date's weekday in that week.
  static RecurrenceSettings _withDueDay(
    RecurrenceSettings settings,
    DateTime dueAt,
  ) {
    const weekdays = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
    final monthly = settings.frequency == 'monthly';
    // A relative day, such as the last Friday: the due date's weekday in the
    // given week of the month, and no day of the month.
    final relative = monthly && settings.weekOfMonth != null;
    return RecurrenceSettings(
      frequency: settings.frequency,
      interval: settings.interval,
      daysOfWeek: settings.frequency == 'weekly'
          ? settings.daysOfWeek
          : relative
              ? [weekdays[dueAt.weekday - 1]]
              : null,
      dayOfMonth: monthly && !relative ? dueAt.day : null,
      weekOfMonth: relative ? settings.weekOfMonth : null,
      endDate: settings.endDate,
      maxCount: settings.maxCount,
    );
  }

  /// Creates the task after [taskId] in its series, unless the task no
  /// longer repeats, an open task of the series already exists, or the series
  /// has ended. For an event, see [_createNextEvent]. Runs inside the caller's
  /// transaction.
  Future<void> _createNextInSeries(String taskId, int nowMs) async {
    final row = await _db.tasksDao.getTaskById(taskId);
    final ruleId = row?.recurrenceId;
    if (row == null || !row.isRecurring || ruleId == null) return;
    if (row.kind == 'event') {
      final now = DateTime.fromMillisecondsSinceEpoch(nowMs);
      if (await _rules.hasOpenEvent(ruleId, now)) return;
      await _createNextEvent(row, now);
      return;
    }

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
    await _insertNext(next);
  }

  /// Creates the next event of every series of [userId] whose latest event,
  /// deleted ones aside, still repeats and is over: see [nextRecurringEvent].
  /// The event that is over stays as it is. At most one is created for each
  /// series, and none whose id is already there, deleted or not. Each is queued
  /// for sync in one transaction with its row.
  ///
  /// Returns whether anything was created. [now] is the device's time unless
  /// given.
  Future<bool> createNextEvents(String userId, {DateTime? now}) async {
    final at = now ?? DateTime.now();
    var created = false;
    for (final latest in await _db.tasksDao.getLatestRepeatingEvents(userId)) {
      if (!Task.fromRow(latest).hasEnded(at)) continue;
      final made = await _db.transaction(() async {
        // Read again: it may have been changed or deleted since.
        final row = await _db.tasksDao.getTaskById(latest.id);
        if (row == null ||
            row.deletedAt != null ||
            !row.isRecurring ||
            !Task.fromRow(row).hasEnded(at)) {
          return false;
        }
        return _createNextEvent(row, at);
      });
      created = created || made;
    }
    return created;
  }

  /// Creates the event after [row] in its series, unless the series has ended
  /// or a row with that event's id exists, deleted or not. Returns whether it
  /// did. Runs inside the caller's transaction.
  Future<bool> _createNextEvent(TaskRow row, DateTime now) async {
    final ruleId = row.recurrenceId;
    final rule = ruleId == null ? null : await _rules.getRule(ruleId);
    if (rule == null) return false;

    final next = nextRecurringEvent(
      latest: await _hydrate(row),
      rule: rule,
      existingCount: await _rules.countLiveTasks(rule.id),
      now: now,
    );
    if (next == null) return false;
    if (await _db.tasksDao.getTaskById(next.id) != null) return false;
    await _insertNext(next);
    return true;
  }

  /// Saves [next], the new task or event of a series, with its tags and
  /// sub-tasks, and queues them. Runs inside the caller's transaction.
  Future<void> _insertNext(Task next) async {
    final createdMs = next.createdAt.millisecondsSinceEpoch;
    final updatedMs = next.updatedAt.millisecondsSinceEpoch;

    // A category deleted here, or not on this device, is not carried on: the
    // server refuses a new task that points at a category it does not have.
    var categoryId = next.categoryId;
    if (categoryId != null &&
        await _db.categoriesDao.getCategoryById(categoryId) == null) {
      categoryId = null;
    }

    await _db.tasksDao.insertTask(TasksTableCompanion(
      id: Value(next.id),
      userId: Value(next.userId),
      title: Value(next.title),
      description: Value(next.description),
      status: Value(next.status),
      priority: Value(next.priority),
      kind: Value(next.kind),
      startAt: Value(next.startAt?.millisecondsSinceEpoch),
      dueAt: Value(next.dueAt?.millisecondsSinceEpoch),
      endAt: Value(next.endAt?.millisecondsSinceEpoch),
      isAllDay: Value(next.eventAllDay),
      location: Value(next.location),
      durationMins: Value(next.durationMins),
      reminderMins: Value(next.reminderMins),
      categoryId: Value(categoryId),
      isRecurring: Value(next.isRecurring),
      recurrenceId: Value(next.recurrenceId),
      createdAt: Value(createdMs),
      updatedAt: Value(updatedMs),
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
        createdAt: Value(createdMs),
        updatedAt: Value(updatedMs),
      ));
    }

    // The task first, then its sub-tasks, so the server knows the task.
    final created = await _hydrate((await _db.tasksDao.getTaskById(next.id))!);
    await _enqueueTask(created, 'create');
    var queuedAt = _now;
    for (final row in await _db.subtasksDao.getSubtasksForTask(next.id)) {
      await _enqueueSubtask(row, 'create', queuedAt: ++queuedAt);
    }
  }

  /// Removes the task that completing [reopened] created, so its series does
  /// not hold two open tasks. Only when that task is the one other open task
  /// of the series and is untouched: still pending, created at or after
  /// [reopened] was completed, never updated, and with no sub-task ticked.
  /// Otherwise both tasks stay. Runs inside the caller's transaction.
  Future<void> _removeUntouchedNext(TaskRow reopened, int nowMs) async {
    final ruleId = reopened.recurrenceId;
    final completedAt = reopened.completedAt;
    if (ruleId == null || completedAt == null) return;

    final others = await (_db.select(_db.tasksTable)
          ..where((t) =>
              t.recurrenceId.equals(ruleId) &
              t.deletedAt.isNull() &
              t.status.isNotValue('done') &
              t.id.isNotValue(reopened.id)))
        .get();
    if (others.length != 1) return;

    final next = others.single;
    if (next.status != 'pending' ||
        next.createdAt < completedAt ||
        next.updatedAt != next.createdAt) {
      return;
    }
    final subtasks = await _db.subtasksDao.getSubtasksForTask(next.id);
    if (subtasks.any((s) => s.isDone)) return;

    // As deleteTask does.
    await _db.tasksDao.softDeleteTask(next.id, nowMs);
    await _enqueue(next.id, 'delete', {'id': next.id});
  }

  // ── Sub-tasks ─────────────────────────────────────────────────────────────
  // Each write queues the sub-task itself for sync, in one transaction with
  // the write. The parent task's updatedAt is never changed.

  /// Adds a sub-task named [title], trimmed, after the last one of [taskId].
  /// Returns null and adds nothing when the trimmed title is empty.
  Future<Subtask?> addSubtask(String taskId, String title) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return null;
    final id = _uuid.v4();
    final now = _now;

    return _db.transaction(() async {
      final existing = await _db.subtasksDao.getSubtasksForTask(taskId);
      // Ordered by position, so the last one is the highest.
      final position = existing.isEmpty ? 0 : existing.last.position + 1;
      await _db.subtasksDao.insertSubtask(SubtasksTableCompanion(
        id: Value(id),
        taskId: Value(taskId),
        title: Value(trimmed),
        isDone: const Value(false),
        position: Value(position),
        createdAt: Value(now),
        updatedAt: Value(now),
      ));
      final row = (await _db.subtasksDao.getSubtaskById(id))!;
      await _enqueueSubtask(row, 'create');
      return Subtask.fromRow(row);
    });
  }

  /// Marks a sub-task done or not done, as given. Does nothing for a
  /// sub-task that does not exist or was deleted.
  Future<void> setSubtaskDone(String subtaskId, bool isDone) {
    final now = _now;
    return _db.transaction(() async {
      final before = await _db.subtasksDao.getSubtaskById(subtaskId);
      if (before == null || before.deletedAt != null) return;
      await _db.subtasksDao.toggleSubtaskDone(subtaskId, isDone, now);
      final row = (await _db.subtasksDao.getSubtaskById(subtaskId))!;
      await _enqueueSubtask(row, 'update');
    });
  }

  /// Renames a sub-task to [title], trimmed. Does nothing when the trimmed
  /// title is empty, or for a sub-task that does not exist or was deleted.
  Future<void> renameSubtask(String subtaskId, String title) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return;
    final now = _now;
    await _db.transaction(() async {
      final before = await _db.subtasksDao.getSubtaskById(subtaskId);
      if (before == null || before.deletedAt != null) return;
      await _db.subtasksDao.updateSubtaskTitle(subtaskId, trimmed, now);
      final row = (await _db.subtasksDao.getSubtaskById(subtaskId))!;
      await _enqueueSubtask(row, 'update');
    });
  }

  /// Removes a sub-task: its row stays, marked deleted, until the deletion
  /// has synced. Does nothing for a sub-task that does not exist or was
  /// already deleted.
  Future<void> deleteSubtask(String subtaskId) {
    final now = _now;
    return _db.transaction(() async {
      final before = await _db.subtasksDao.getSubtaskById(subtaskId);
      if (before == null || before.deletedAt != null) return;
      await _db.subtasksDao.deleteSubtask(subtaskId, now);
      final row = (await _db.subtasksDao.getSubtaskById(subtaskId))!;
      await _enqueueSubtask(row, 'delete');
    });
  }

  /// Soft-delete a task and enqueue deletion for sync.
  ///
  /// An event of a series that is not over and no longer repeats takes the
  /// repeat with it, as [deleteEventAndFuture] does: the ones already over would
  /// start the series again.
  Future<void> deleteTask(String id) async {
    final now = _now;
    await _db.transaction(() async {
      final before = await _db.tasksDao.getTaskById(id);
      await _softDelete(id, now);
      if (before != null &&
          before.kind == 'event' &&
          !before.isRecurring &&
          !Task.fromRow(before)
              .hasEnded(DateTime.fromMillisecondsSinceEpoch(now))) {
        await _stopEventSeries(before, now);
      }
    });
  }

  /// Deletes this event and ends its series: no other event of it repeats any
  /// more, so none is created after them. Those events stay, each queued for
  /// sync.
  Future<void> deleteEventAndFuture(String id) {
    final now = _now;
    return _db.transaction(() async {
      final before = await _db.tasksDao.getTaskById(id);
      await _softDelete(id, now);
      if (before != null) await _stopEventSeries(before, now);
    });
  }

  /// Deletes one task's row and queues it. Runs inside the caller's
  /// transaction.
  Future<void> _softDelete(String id, int now) async {
    await _db.tasksDao.softDeleteTask(id, now);
    await _enqueue(id, 'delete', {'id': id});
  }

  /// Turns the repeat off on every event of [event]'s series that is not
  /// deleted. Runs inside the caller's transaction.
  Future<void> _stopEventSeries(TaskRow event, int now) async {
    final ruleId = event.recurrenceId;
    if (event.kind != 'event' || ruleId == null) return;
    for (final row in await _rules.liveEvents(ruleId)) {
      if (!row.isRecurring) continue;
      await _db.tasksDao.stopRepeating(row.id, now);
      final stopped = await _hydrate((await _db.tasksDao.getTaskById(row.id))!);
      await _enqueueTask(stopped, 'update');
    }
  }

  /// Deletes this task alone, as [deleteTask] does, and keeps its series
  /// going: when it repeats and is not done, the next task of the series is
  /// created as completing it would, in the same transaction. The deleted task
  /// is not one of the rule's number of times, so the next one takes its place.
  /// An event that is over goes alone, and nothing else changes.
  Future<void> deleteTaskOnly(String taskId) {
    final now = _now;
    return _db.transaction(() async {
      final before = await _db.tasksDao.getTaskById(taskId);
      await _softDelete(taskId, now);
      // A done task has had its next one already, and a deleted one its turn.
      if (before == null ||
          before.status == 'done' ||
          before.deletedAt != null ||
          Task.fromRow(before)
              .hasEnded(DateTime.fromMillisecondsSinceEpoch(now))) {
        return;
      }
      await _createNextInSeries(taskId, now);
    });
  }
}