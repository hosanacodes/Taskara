import 'package:drift/drift.dart';
import 'tasks_table.dart';

/// Maps to the [subtasks] table in SQLite.
/// Field names mirror the backend SQLAlchemy Subtask model exactly.
@DataClassName('SubtaskRow')
class SubtasksTable extends Table {
  @override
  String get tableName => 'subtasks';

  // Primary key — UUID string
  TextColumn get id => text()();

  // FK → tasks.id — cascade delete handled in app_database.dart
  TextColumn get taskId =>
      text().named('task_id').references(TasksTable, #id)();

  TextColumn get title => text()();

  BoolColumn get isDone =>
      boolean().named('is_done').withDefault(const Constant(false))();

  // Display order — matches backend position field
  IntColumn get position => integer().withDefault(const Constant(0))();

  IntColumn get createdAt => integer().named('created_at')();
  IntColumn get updatedAt => integer().named('updated_at')();

  @override
  Set<Column> get primaryKey => {id};
}