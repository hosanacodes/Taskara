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

  Stream<List<TaskRow>> watchOverdueTasks(int now, String userId) {
    return (select(tasksTable)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.userId.equals(userId) &
              t.dueAt.isSmallerThanValue(now) &
              (t.status.equals('pending') | t.status.equals('ongoing'))))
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
  /// after [startOfToday].
  Stream<List<TaskRow>> watchDashboardTasks(String userId, int startOfToday) {
    return (select(tasksTable)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.userId.equals(userId) &
              (t.status.isNotIn(['done']) |
                  t.completedAt.isBiggerOrEqualValue(startOfToday))))
        .watch();
  }

  /// Non-deleted recurring tasks of [userId] that follow a rule and are due
  /// at or after [fromTs] and before [toTs], whatever their status.
  Stream<List<TaskRow>> watchRecurringTasksDueBetween(
      String userId, int fromTs, int toTs) {
    return (select(tasksTable)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.userId.equals(userId) &
              t.isRecurring.equals(true) &
              t.recurrenceId.isNotNull() &
              t.dueAt.isBiggerOrEqualValue(fromTs) &
              t.dueAt.isSmallerThanValue(toTs)))
        .watch();
  }

  /// Whether [userId] has at least one non-deleted task of any status.
  Stream<bool> watchHasAnyTask(String userId) {
    return (select(tasksTable)
          ..where((t) => t.deletedAt.isNull() & t.userId.equals(userId))
          ..limit(1))
        .watch()
        .map((rows) => rows.isNotEmpty);
  }

  Stream<TaskRow?> watchTaskById(String id) {
    return (select(tasksTable)..where((t) => t.id.equals(id)))
        .watchSingleOrNull();
  }

  /// Stream of tasks that appear on a given calendar day for [userId].
  ///
  /// Rules (see Task.isRolledOver and Task.isOngoingPastDue for UI layer):
  ///
  ///   ONGOING   → every day, no restriction. UI shows warning if past dueAt.
  ///   PENDING   → from originDate (startAt ?? createdAt) onward, rolling.
  ///               UI shows rollover indicator if viewDay > originDate.
  ///   DONE      → only on completedAt day.
  Stream<List<TaskRow>> watchTasksForDay(
      int startOfDay, int endOfDay, String userId) {
    return (select(tasksTable)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.userId.equals(userId) &
              (
                // Ongoing — every day, no date restriction
                t.status.equals('ongoing') |

                // Done — only on the day it was completed
                (t.status.equals('done') &
                    t.completedAt.isBetweenValues(startOfDay, endOfDay)) |

                // Pending with startAt — rolling from startAt onward
                (t.status.equals('pending') &
                    t.startAt.isNotNull() &
                    t.startAt.isSmallerOrEqualValue(endOfDay)) |

                // Pending without startAt — rolling from createdAt onward
                (t.status.equals('pending') &
                    t.startAt.isNull() &
                    t.createdAt.isSmallerOrEqualValue(endOfDay))
              ))
          ..orderBy([(t) => OrderingTerm.asc(t.startAt)]))
        .watch();
  }

  /// Non-deleted tasks of [userId] due at or after [fromTs] and before [toTs],
  /// whatever their status, and the open repeating ones due earlier, whose
  /// later occurrences can fall in that span. A repeating task comes with its
  /// rule, and a change to either table re-runs the query.
  Stream<List<CalendarTaskRow>> watchCalendarTasks(
      String userId, int fromTs, int toTs) {
    final rules = attachedDatabase.recurrenceRulesTable;
    final dueInSpan = tasksTable.dueAt.isBiggerOrEqualValue(fromTs) &
        tasksTable.dueAt.isSmallerThanValue(toTs);
    final earlierOpenRepeating =
        tasksTable.dueAt.isSmallerThanValue(fromTs) &
            tasksTable.isRecurring.equals(true) &
            tasksTable.recurrenceId.isNotNull() &
            tasksTable.status.isNotIn(['done']);

    final query = select(tasksTable).join([
      leftOuterJoin(
        rules,
        rules.id.equalsExp(tasksTable.recurrenceId) &
            tasksTable.isRecurring.equals(true),
      ),
    ])
      ..where(tasksTable.deletedAt.isNull() &
          tasksTable.userId.equals(userId) &
          (dueInSpan | earlierOpenRepeating));

    return query.watch().map((rows) => [
          for (final row in rows)
            (task: row.readTable(tasksTable), rule: row.readTableOrNull(rules)),
        ]);
  }

  // ── One-shot reads ────────────────────────────────────────────────────────

  Future<TaskRow?> getTaskById(String id) {
    return (select(tasksTable)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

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