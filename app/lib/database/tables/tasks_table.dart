import 'package:drift/drift.dart';

/// Maps to the [tasks] table in SQLite.
/// Field names mirror the backend SQLAlchemy Task model exactly.
@DataClassName('TaskRow')
class TasksTable extends Table {
  @override
  String get tableName => 'tasks';

  // Primary key — UUID string generated on the client
  TextColumn get id => text()();

  // Owner — not enforced locally (single user app) but kept for sync parity
  TextColumn get userId => text().named('user_id')();

  TextColumn get title => text()();
  TextColumn get description => text().nullable()();

  // 'pending' | 'ongoing' | 'done'
  TextColumn get status => text().withDefault(const Constant('pending'))();

  // 'low' | 'medium' | 'high' | 'urgent'
  TextColumn get priority => text().withDefault(const Constant('medium'))();

  // 'task' | 'event'
  TextColumn get kind => text().withDefault(const Constant('task'))();

  // Unix timestamps (nullable for tasks with no specific time)
  IntColumn get startAt => integer().named('start_at').nullable()();
  IntColumn get dueAt => integer().named('due_at').nullable()();

  // When an event ends
  IntColumn get endAt => integer().named('end_at').nullable()();

  // An event that takes the whole day
  BoolColumn get isAllDay =>
      boolean().named('is_all_day').withDefault(const Constant(false))();

  TextColumn get location => text().nullable()();

  // Duration estimate in minutes
  IntColumn get durationMins => integer().named('duration_mins').nullable()();

  // Minutes before the start that the user is reminded; null = no reminder
  IntColumn get reminderMins => integer().named('reminder_mins').nullable()();

  // FK → categories.id
  TextColumn get categoryId => text().named('category_id').nullable()();

  // FK → recurrence_rules.id
  TextColumn get recurrenceId => text().named('recurrence_id').nullable()();

  BoolColumn get isRecurring =>
      boolean().named('is_recurring').withDefault(const Constant(false))();

  IntColumn get completedAt => integer().named('completed_at').nullable()();

  IntColumn get createdAt => integer().named('created_at')();
  IntColumn get updatedAt => integer().named('updated_at')();

  // Soft delete — matches backend deleted_at pattern
  IntColumn get deletedAt => integer().named('deleted_at').nullable()();

  // Last successful sync timestamp
  IntColumn get syncedAt => integer().named('synced_at').nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Junction table for the many-to-many Task ↔ Tag relationship.
/// Mirrors the backend task_tags table.
@DataClassName('TaskTagRow')
class TaskTagsTable extends Table {
  @override
  String get tableName => 'task_tags';

  TextColumn get taskId => text().named('task_id').references(TasksTable, #id)();
  TextColumn get tagId => text().named('tag_id')();

  @override
  Set<Column> get primaryKey => {taskId, tagId};
}