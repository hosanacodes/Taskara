// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'recurrence_rules_dao.dart';

// ignore_for_file: type=lint
mixin _$RecurrenceRulesDaoMixin on DatabaseAccessor<AppDatabase> {
  $RecurrenceRulesTableTable get recurrenceRulesTable =>
      attachedDatabase.recurrenceRulesTable;
  $TasksTableTable get tasksTable => attachedDatabase.tasksTable;
  RecurrenceRulesDaoManager get managers => RecurrenceRulesDaoManager(this);
}

class RecurrenceRulesDaoManager {
  final _$RecurrenceRulesDaoMixin _db;
  RecurrenceRulesDaoManager(this._db);
  $$RecurrenceRulesTableTableTableManager get recurrenceRulesTable =>
      $$RecurrenceRulesTableTableTableManager(
          _db.attachedDatabase, _db.recurrenceRulesTable);
  $$TasksTableTableTableManager get tasksTable =>
      $$TasksTableTableTableManager(_db.attachedDatabase, _db.tasksTable);
}
