import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/subtasks_table.dart';

part 'subtasks_dao.g.dart';

/// Data Access Object for subtasks.
///
/// Subtasks are checklist items that live inside a parent task.
/// They are ordered by [position] and toggled independently.
/// The Task Detail screen is the only consumer of this DAO.
@DriftAccessor(tables: [SubtasksTable])
class SubtasksDao extends DatabaseAccessor<AppDatabase>
    with _$SubtasksDaoMixin {
  SubtasksDao(super.db);

  // ── Watches ───────────────────────────────────────────────────────────────

  /// Stream of all subtasks for a task, ordered by position.
  /// Task Detail screen watches this to rebuild the checklist live.
  Stream<List<SubtaskRow>> watchSubtasksForTask(String taskId) {
    return (select(subtasksTable)
          ..where((s) => s.taskId.equals(taskId))
          ..orderBy([(s) => OrderingTerm.asc(s.position)]))
        .watch();
  }

  // ── One-shot reads ────────────────────────────────────────────────────────

  /// Get all subtasks for a task — used when loading Task Detail.
  Future<List<SubtaskRow>> getSubtasksForTask(String taskId) {
    return (select(subtasksTable)
          ..where((s) => s.taskId.equals(taskId))
          ..orderBy([(s) => OrderingTerm.asc(s.position)]))
        .get();
  }

  /// Get a single subtask by ID.
  Future<SubtaskRow?> getSubtaskById(String id) {
    return (select(subtasksTable)..where((s) => s.id.equals(id)))
        .getSingleOrNull();
  }

  // ── Writes ────────────────────────────────────────────────────────────────

  /// Insert a new subtask.
  Future<void> insertSubtask(SubtasksTableCompanion subtask) {
    return into(subtasksTable).insert(subtask);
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

  /// Delete a single subtask by ID.
  Future<void> deleteSubtask(String id) {
    return (delete(subtasksTable)..where((s) => s.id.equals(id))).go();
  }

  /// Delete all subtasks for a task — called when hard-deleting the parent task.
  Future<void> deleteSubtasksForTask(String taskId) {
    return (delete(subtasksTable)..where((s) => s.taskId.equals(taskId))).go();
  }
}