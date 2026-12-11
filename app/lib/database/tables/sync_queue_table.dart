import 'package:drift/drift.dart';

/// Local sync queue — changes made on the device, online or offline, that the
/// FastAPI backend has not accepted yet.
///
/// Each row is one operation. SyncService pushes the signed-in user's rows:
/// recurrence rules first, then tasks and categories, then sub-tasks, each
/// group oldest first. A row the server accepts is removed; one it refuses
/// stays, with one more attempt. An accepted delete also removes what was
/// queued for the same record at or before it (for a task, its sub-tasks' rows
/// too); an accepted create or update removes the refused rows for the same
/// record at or before it. A row whose record is gone from the device is
/// dropped.
@DataClassName('SyncQueueRow')
class SyncQueueTable extends Table {
  @override
  String get tableName => 'sync_queue';

  // Primary key — UUID string
  TextColumn get id => text()();

  // 'task' | 'category' | 'tag' — mirrors batch sync payload entity_type
  TextColumn get entityType => text().named('entity_type')();

  // UUID of the entity being synced
  TextColumn get entityId => text().named('entity_id')();

  // 'create' | 'update' | 'delete' — mirrors batch sync payload operation
  TextColumn get operation => text()();

  // Full JSON blob of the entity at time of change
  // Sent as-is in the POST /sync payload field
  TextColumn get payload => text()();

  IntColumn get createdAt => integer().named('created_at')();

  // How many times the sync has been attempted and failed
  IntColumn get attempts =>
      integer().withDefault(const Constant(0))();

  // Last error message from the server or network — null if no error yet
  TextColumn get lastError => text().named('last_error').nullable()();

  @override
  Set<Column> get primaryKey => {id};
}