import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/subtasks_table.dart';
import '../tables/tasks_table.dart';

part 'subtasks_dao.g.dart';

/// Data Access Object for subtasks.
///
/// Subtasks are checklist items that live inside a parent task.
/// They are ordered by [position] and toggled independently. A deleted
/// subtask keeps its row with deleted_at set, so the deletion can sync.
@DriftAccessor(tables: [SubtasksTable, TasksTable])
class SubtasksDao extends DatabaseAccessor<AppDatabase>
    with _$SubtasksDaoMixin {
  SubtasksDao(super.db);

  // ── Watches ───────────────────────────────────────────────────────────────

  /// Stream of the non-deleted subtasks for a task, ordered by position.
  Stream<List<SubtaskRow>> watchSubtasksForTask(String taskId) {
    return (select(subtasksTable)
          ..where((s) => s.taskId.equals(taskId) & s.deletedAt.isNull())
          ..orderBy([(s) => OrderingTerm.asc(s.position)]))
        .watch();
  }

  // ── One-shot reads ────────────────────────────────────────────────────────

  /// The non-deleted subtasks for a task, ordered by position.
  Future<List<SubtaskRow>> getSubtasksForTask(String taskId) {
    return (select(subtasksTable)
          ..where((s) => s.taskId.equals(taskId) & s.deletedAt.isNull())
          ..orderBy([(s) => OrderingTerm.asc(s.position)]))
        .get();
  }

  /// Every subtask row for a task, deleted or not.
  Future<List<SubtaskRow>> getSubtasksForTaskIncludingDeleted(String taskId) {
    return (select(subtasksTable)..where((s) => s.taskId.equals(taskId)))
        .get();
  }

  /// Get a single subtask by ID, deleted or not.
  Future<SubtaskRow?> getSubtaskById(String id) {
    return (select(subtasksTable)..where((s) => s.id.equals(id)))
        .getSingleOrNull();
  }

  /// The non-deleted subtasks of [userId]'s non-deleted tasks.
  Future<List<SubtaskRow>> getLiveSubtasksOwnedBy(String userId) async {
    final query = select(subtasksTable).join([
      innerJoin(tasksTable, tasksTable.id.equalsExp(subtasksTable.taskId)),
    ])
      ..where(tasksTable.userId.equals(userId) &
          tasksTable.deletedAt.isNull() &
          subtasksTable.deletedAt.isNull())
      ..orderBy([
        OrderingTerm.asc(subtasksTable.createdAt),
        OrderingTerm.asc(subtasksTable.position),
      ]);
    return [for (final row in await query.get()) row.readTable(subtasksTable)];
  }

  // ── Writes ────────────────────────────────────────────────────────────────

  /// Insert a new subtask.
  Future<void> insertSubtask(SubtasksTableCompanion subtask) {
    return into(subtasksTable).insert(subtask);
  }

  /// Inserts [subtask], or replaces the row with the same id.
  Future<void> upsertSubtask(SubtasksTableCompanion subtask) {
    return into(subtasksTable).insertOnConflictUpdate(subtask);
  }

  /// Toggle the done state of a subtask.
  /// Called when the user taps a checkbox in Task Detail.
  Future<void> toggleSubtaskDone(String id, bool isDone, int updatedAt) {
    return (update(subtasksTable)..where((s) => s.id.equals(id))).write(
      SubtasksTableCompanion(
        isDone: Value(isDone),
        updatedAt: Value(updatedAt),
      ),
    );
  }

  /// Update a subtask's title.
  Future<void> updateSubtaskTitle(String id, String title, int updatedAt) {
    return (update(subtasksTable)..where((s) => s.id.equals(id))).write(
      SubtasksTableCompanion(
        title: Value(title),
        updatedAt: Value(updatedAt),
      ),
    );
  }

  /// Update the position of a subtask — called after drag-to-reorder.
  Future<void> updateSubtaskPosition(String id, int position, int updatedAt) {
    return (update(subtasksTable)..where((s) => s.id.equals(id))).write(
      SubtasksTableCompanion(
        position: Value(position),
        updatedAt: Value(updatedAt),
      ),
    );
  }

  /// Soft-delete a single subtask by ID: the row stays, marked deleted.
  Future<void> deleteSubtask(String id, int deletedAt) {
    return (update(subtasksTable)..where((s) => s.id.equals(id))).write(
      SubtasksTableCompanion(
        deletedAt: Value(deletedAt),
        updatedAt: Value(deletedAt),
      ),
    );
  }

  /// Remove every subtask row for a task — called when hard-deleting the
  /// parent task.
  Future<void> deleteSubtasksForTask(String taskId) {
    return (delete(subtasksTable)..where((s) => s.taskId.equals(taskId))).go();
  }

  /// Removes every subtask row, deleted or not, of every task owned by
  /// [userId].
  Future<int> deleteSubtasksOwnedBy(String userId) {
    final owned = selectOnly(tasksTable)
      ..addColumns([tasksTable.id])
      ..where(tasksTable.userId.equals(userId));
    return (delete(subtasksTable)..where((s) => s.taskId.isInQuery(owned)))
        .go();
  }
}
