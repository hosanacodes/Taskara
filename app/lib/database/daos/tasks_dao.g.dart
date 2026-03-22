// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'tasks_dao.dart';

// ignore_for_file: type=lint
mixin _$TasksDaoMixin on DatabaseAccessor<AppDatabase> {
  $TasksTableTable get tasksTable => attachedDatabase.tasksTable;
  $TaskTagsTableTable get taskTagsTable => attachedDatabase.taskTagsTable;
  TasksDaoManager get managers => TasksDaoManager(this);
}

class TasksDaoManager {
  final _$TasksDaoMixin _db;
  TasksDaoManager(this._db);
  $$TasksTableTableTableManager get tasksTable =>
      $$TasksTableTableTableManager(_db.attachedDatabase, _db.tasksTable);
  $$TaskTagsTableTableTableManager get taskTagsTable =>
      $$TaskTagsTableTableTableManager(_db.attachedDatabase, _db.taskTagsTable);
}
