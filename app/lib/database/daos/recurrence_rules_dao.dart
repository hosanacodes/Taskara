import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/recurrence_rules_table.dart';
import '../tables/tasks_table.dart';

part 'recurrence_rules_dao.g.dart';

/// Data Access Object for recurrence rules and the tasks that follow them.
@DriftAccessor(tables: [RecurrenceRulesTable, TasksTable])
class RecurrenceRulesDao extends DatabaseAccessor<AppDatabase>
    with _$RecurrenceRulesDaoMixin {
  RecurrenceRulesDao(super.db);

  Future<void> insertRule(RecurrenceRulesTableCompanion rule) {
    return into(recurrenceRulesTable).insert(rule);
  }

  Future<void> updateRule(RecurrenceRulesTableCompanion rule) {
    return (update(recurrenceRulesTable)
          ..where((r) => r.id.equals(rule.id.value)))
        .write(rule);
  }

  Future<RecurrenceRuleRow?> getRuleById(String id) {
    return (select(recurrenceRulesTable)..where((r) => r.id.equals(id)))
        .getSingleOrNull();
  }

  /// Every rule owned by [userId].
  Future<List<RecurrenceRuleRow>> getRulesOwnedBy(String userId) {
    return (select(recurrenceRulesTable)
          ..where((r) => r.userId.equals(userId)))
        .get();
  }

  /// Removes every rule owned by [userId]. The tasks that follow them must be
  /// removed by then.
  Future<int> deleteRulesOwnedBy(String userId) {
    return (delete(recurrenceRulesTable)
          ..where((r) => r.userId.equals(userId)))
        .go();
  }

  /// Inserts [rule], or replaces the row with the same id.
  Future<void> upsertRule(RecurrenceRulesTableCompanion rule) {
    return into(recurrenceRulesTable).insertOnConflictUpdate(rule);
  }

  /// Non-deleted tasks that follow the rule, whatever their status.
  Future<int> countLiveTasksForRule(String ruleId) async {
    final count = tasksTable.id.count();
    final query = selectOnly(tasksTable)
      ..addColumns([count])
      ..where(tasksTable.recurrenceId.equals(ruleId) &
          tasksTable.deletedAt.isNull());
    return (await query.getSingle()).read(count) ?? 0;
  }

  /// A non-deleted task of the rule that is not done, if any.
  Future<TaskRow?> findOpenTaskForRule(String ruleId) {
    return (select(tasksTable)
          ..where((t) =>
              t.recurrenceId.equals(ruleId) &
              t.deletedAt.isNull() &
              t.status.equals('done').not())
          ..limit(1))
        .getSingleOrNull();
  }

  /// The non-deleted events of the rule, over or not.
  Future<List<TaskRow>> getLiveEventsForRule(String ruleId) {
    return (select(tasksTable)
          ..where((t) =>
              t.recurrenceId.equals(ruleId) &
              t.kind.equals('event') &
              t.deletedAt.isNull()))
        .get();
  }
}
