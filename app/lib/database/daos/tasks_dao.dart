import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/tasks_table.dart';

part 'tasks_dao.g.dart';

/// A task for the calendar with its repeat rule, which is null unless the task
/// is repeating.
typedef CalendarTaskRow = ({TaskRow task, RecurrenceRuleRow? rule});

@DriftAccessor(tables: [TasksTable, TaskTagsTable])
class TasksDao extends DatabaseAccessor<AppDatabase> with _$TasksDaoMixin {
  TasksDao(super.db);

  // ── Watches ───────────────────────────────────────────────────────────────

  Stream<List<TaskRow>> watchAllTasks(String userId) {
    return (select(tasksTable)
          ..where((t) => t.deletedAt.isNull() & t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  Stream<List<TaskRow>> watchTodayTasks(
      int startOfDay, int endOfDay, String userId) {
    return (select(tasksTable)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.userId.equals(userId) &
              (
                t.status.equals('ongoing') |
                (t.status.equals('pending') &
                    t.dueAt.isBetweenValues(startOfDay, endOfDay)) |
                (t.status.equals('pending') & t.dueAt.isNull())
              )))
        .watch();
  }

  Stream<List<TaskRow>> watchPriorityFlagTasks(String userId) {
    return (select(tasksTable)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.userId.equals(userId) &
              (t.priority.equals('urgent') | t.priority.equals('high')) &
              t.status.isNotIn(['done'])))
        .watch();
  }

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

  /// Non-deleted tasks of [userId] that are not done, or were completed at or
  /// after [startOfToday]. No events.
  Stream<List<TaskRow>> watchDashboardTasks(String userId, int startOfToday) {
    return (select(tasksTable)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.userId.equals(userId) &
              t.kind.equals('task') &
              (t.status.isNotIn(['done']) |
                  t.completedAt.isBiggerOrEqualValue(startOfToday))))
        .watch();
  }

  /// The [limit] non-deleted tasks of [userId] finished last, latest first. No
  /// events.
  Stream<List<TaskRow>> watchLastDoneTasks(String userId, int limit) {
    return (select(tasksTable)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.userId.equals(userId) &
              t.kind.equals('task') &
              t.status.equals('done') &
              t.completedAt.isNotNull())
          ..orderBy([(t) => OrderingTerm.desc(t.completedAt)])
          ..limit(limit))
        .watch();
  }

  /// Non-deleted events of [userId] with any part at or after [fromTs] and
  /// before [toTs].
  Stream<List<TaskRow>> watchEventsBetween(
      String userId, int fromTs, int toTs) {
    return (select(tasksTable)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.userId.equals(userId) &
              _eventOverlaps(fromTs, toTs)))
        .watch();
  }

  /// An event with any part at or after [fromTs] and before [toTs]: from its
  /// due time to its end, or to its due time when it has none.
  Expression<bool> _eventOverlaps(int fromTs, int toTs) =>
      tasksTable.kind.equals('event') &
      tasksTable.dueAt.isSmallerThanValue(toTs) &
      coalesce([tasksTable.endAt, tasksTable.dueAt])
          .isBiggerOrEqualValue(fromTs);

  /// Non-deleted recurring tasks of [userId] that follow a rule and are due
  /// at or after [fromTs] and before [toTs], whatever their status. No events.
  Stream<List<TaskRow>> watchRecurringTasksDueBetween(
      String userId, int fromTs, int toTs) {
    return (select(tasksTable)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.userId.equals(userId) &
              t.kind.equals('task') &
              t.isRecurring.equals(true) &
              t.recurrenceId.isNotNull() &
              t.dueAt.isBiggerOrEqualValue(fromTs) &
              t.dueAt.isSmallerThanValue(toTs)))
        .watch();
  }

  /// Whether [userId] has at least one non-deleted task of any status. No
  /// events.
  Stream<bool> watchHasAnyTask(String userId) {
    return (select(tasksTable)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.userId.equals(userId) &
              t.kind.equals('task'))
          ..limit(1))
        .watch()
        .map((rows) => rows.isNotEmpty);
  }

  /// The task row, emitted again on every write to tasks, subtasks or
  /// task_tags, so a watcher that loads the task's sub-tasks and tags stays
  /// current. The row itself may be unchanged between two emissions.
  Stream<TaskRow?> watchTaskById(String id) {
    return customSelect(
      'SELECT * FROM ${tasksTable.actualTableName} WHERE id = ?',
      variables: [Variable.withString(id)],
      readsFrom: {tasksTable, taskTagsTable, attachedDatabase.subtasksTable},
    )
        .watchSingleOrNull()
        .map((row) => row == null ? null : tasksTable.map(row.data));
  }

  /// Non-deleted tasks of [userId] due at or after [fromTs] and before [toTs],
  /// whatever their status, and the open repeating ones due earlier, whose
  /// later occurrences can fall in that span. An event comes when any of it
  /// falls in the span: from its due time to its end, or to its due time when
  /// it has none. So does a repeating event due earlier, over or not, when it is
  /// the latest of its series. A repeating task comes with its rule, an event
  /// only when it is the latest, and a change to either table re-runs the query.
  Stream<List<CalendarTaskRow>> watchCalendarTasks(
      String userId, int fromTs, int toTs) {
    final rules = attachedDatabase.recurrenceRulesTable;
    final dueInSpan = tasksTable.dueAt.isBiggerOrEqualValue(fromTs) &
        tasksTable.dueAt.isSmallerThanValue(toTs);
    final latestEvent = _isLatestEventOfSeries();
    final earlierOpenRepeating =
        (tasksTable.kind.equals('task') | latestEvent) &
            tasksTable.dueAt.isSmallerThanValue(fromTs) &
            tasksTable.isRecurring.equals(true) &
            tasksTable.recurrenceId.isNotNull() &
            tasksTable.status.isNotIn(['done']);

    final query = select(tasksTable).join([
      leftOuterJoin(
        rules,
        rules.id.equalsExp(tasksTable.recurrenceId) &
            tasksTable.isRecurring.equals(true) &
            (tasksTable.kind.equals('task') | latestEvent),
      ),
    ])
      ..where(tasksTable.deletedAt.isNull() &
          tasksTable.userId.equals(userId) &
          (dueInSpan |
              earlierOpenRepeating |
              _eventOverlaps(fromTs, toTs)));

    return query.watch().map((rows) => [
          for (final row in rows)
            (task: row.readTable(tasksTable), rule: row.readTableOrNull(rules)),
        ]);
  }

  /// An event that starts last of the non-deleted events of its rule, the one
  /// with the highest id when several start then.
  Expression<bool> _isLatestEventOfSeries() {
    final later = alias(tasksTable, 'later');
    return tasksTable.kind.equals('event') &
        tasksTable.recurrenceId.isNotNull() &
        tasksTable.dueAt.isNotNull() &
        notExistsQuery(select(later)
          ..where((t) =>
              t.recurrenceId.equalsExp(tasksTable.recurrenceId) &
              t.userId.equalsExp(tasksTable.userId) &
              t.kind.equals('event') &
              t.deletedAt.isNull() &
              (t.dueAt.isBiggerThan(tasksTable.dueAt) |
                  (t.dueAt.equalsExp(tasksTable.dueAt) &
                      t.id.isBiggerThan(tasksTable.id)))));
  }

  // ── One-shot reads ────────────────────────────────────────────────────────

  /// The latest non-deleted event of each series of [userId], when it still
  /// repeats.
  Future<List<TaskRow>> getLatestRepeatingEvents(String userId) {
    return (select(tasksTable)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.userId.equals(userId) &
              t.isRecurring.equals(true) &
              _isLatestEventOfSeries()))
        .get();
  }

  Future<TaskRow?> getTaskById(String id) {
    return (select(tasksTable)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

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

  Future<void> insertTask(TasksTableCompanion task) {
    return into(tasksTable).insert(task);
  }

  Future<bool> updateTask(TasksTableCompanion task) {
    return update(tasksTable).replace(task);
  }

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

  /// Marks a task as no longer repeating. It keeps its rule.
  Future<void> stopRepeating(String id, int updatedAt) {
    return (update(tasksTable)..where((t) => t.id.equals(id))).write(
      TasksTableCompanion(
        isRecurring: const Value(false),
        updatedAt: Value(updatedAt),
      ),
    );
  }

  Future<void> softDeleteTask(String id, int deletedAt) {
    return (update(tasksTable)..where((t) => t.id.equals(id))).write(
      TasksTableCompanion(
        deletedAt: Value(deletedAt),
        updatedAt: Value(deletedAt),
      ),
    );
  }

  Future<void> hardDeleteTask(String id) {
    return (delete(tasksTable)..where((t) => t.id.equals(id))).go();
  }

  /// Removes every task row owned by [userId], deleted or not. The tag links
  /// and sub-tasks of those tasks must be removed first.
  Future<int> deleteTasksOwnedBy(String userId) {
    return (delete(tasksTable)..where((t) => t.userId.equals(userId))).go();
  }

  /// Removes the tag links of every task owned by [userId].
  Future<int> deleteTaskTagsOwnedBy(String userId) {
    final owned = selectOnly(tasksTable)
      ..addColumns([tasksTable.id])
      ..where(tasksTable.userId.equals(userId));
    return (delete(taskTagsTable)..where((tt) => tt.taskId.isInQuery(owned)))
        .go();
  }

  /// Gives [userId] to every task row with an empty user_id.
  Future<int> assignOwnerToUnowned(String userId) {
    return (update(tasksTable)..where((t) => t.userId.equals(''))).write(
      TasksTableCompanion(userId: Value(userId)),
    );
  }

  /// Every task row owned by [userId], deleted or not.
  Future<List<TaskRow>> getTasksOwnedBy(String userId) {
    return (select(tasksTable)..where((t) => t.userId.equals(userId))).get();
  }

  /// The pending tasks of [userId], not deleted, that have a reminder and a
  /// due date: the ones that can have a reminder notification.
  Future<List<TaskRow>> getReminderTasks(String userId) {
    return (select(tasksTable)
          ..where((t) =>
              t.userId.equals(userId) &
              t.deletedAt.isNull() &
              t.status.equals('pending') &
              t.reminderMins.isNotNull() &
              t.dueAt.isNotNull()))
        .get();
  }

  /// The tasks of [userId] that are not done, not deleted and have a due date:
  /// the ones that can have an overdue alert. No events.
  Future<List<TaskRow>> getOverdueAlertTasks(String userId) {
    return (select(tasksTable)
          ..where((t) =>
              t.userId.equals(userId) &
              t.deletedAt.isNull() &
              t.kind.equals('task') &
              t.status.isNotIn(['done']) &
              t.dueAt.isNotNull()))
        .get();
  }

  /// Moves every task row owned by [fromUserId] to [toUserId].
  Future<int> transferOwner(String fromUserId, String toUserId) {
    return (update(tasksTable)..where((t) => t.userId.equals(fromUserId)))
        .write(TasksTableCompanion(userId: Value(toUserId)));
  }

  /// Points [userId]'s tasks in [fromCategoryId] at [toCategoryId].
  Future<int> moveTasksToCategory({
    required String userId,
    required String fromCategoryId,
    required String toCategoryId,
  }) {
    return (update(tasksTable)
          ..where((t) =>
              t.userId.equals(userId) & t.categoryId.equals(fromCategoryId)))
        .write(TasksTableCompanion(categoryId: Value(toCategoryId)));
  }

  /// Clears the category of one task.
  Future<int> clearTaskCategory(String id) {
    return (update(tasksTable)..where((t) => t.id.equals(id)))
        .write(const TasksTableCompanion(categoryId: Value(null)));
  }

  /// Moves every recurrence rule owned by [fromUserId] to [toUserId].
  Future<int> transferRecurrenceRulesOwner(String fromUserId, String toUserId) {
    final rules = attachedDatabase.recurrenceRulesTable;
    return (attachedDatabase.update(rules)
          ..where((r) => r.userId.equals(fromUserId)))
        .write(RecurrenceRulesTableCompanion(userId: Value(toUserId)));
  }

  Future<void> markTaskSynced(String id, int syncedAt) {
    return (update(tasksTable)..where((t) => t.id.equals(id))).write(
      TasksTableCompanion(syncedAt: Value(syncedAt)),
    );
  }

  // ── Task Tags ─────────────────────────────────────────────────────────────

  Future<List<TaskTagRow>> getTagsForTask(String taskId) {
    return (select(taskTagsTable)
          ..where((t) => t.taskId.equals(taskId)))
        .get();
  }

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