// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'subtasks_dao.dart';

// ignore_for_file: type=lint
mixin _$SubtasksDaoMixin on DatabaseAccessor<AppDatabase> {
  $TasksTableTable get tasksTable => attachedDatabase.tasksTable;
  $SubtasksTableTable get subtasksTable => attachedDatabase.subtasksTable;
  SubtasksDaoManager get managers => SubtasksDaoManager(this);
}

class SubtasksDaoManager {
  final _$SubtasksDaoMixin _db;
  SubtasksDaoManager(this._db);
  $$TasksTableTableTableManager get tasksTable =>
      $$TasksTableTableTableManager(_db.attachedDatabase, _db.tasksTable);
  $$SubtasksTableTableTableManager get subtasksTable =>
      $$SubtasksTableTableTableManager(_db.attachedDatabase, _db.subtasksTable);
}
