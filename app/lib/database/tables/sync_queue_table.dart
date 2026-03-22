import 'package:drift/drift.dart';

/// Local sync queue — holds changes made offline that need to be
/// pushed to the FastAPI backend when the device comes back online.
///
/// Each row represents one pending operation. The SyncService processes
/// this table in order and removes rows after the server confirms them.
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