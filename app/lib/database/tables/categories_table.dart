import 'package:drift/drift.dart';

/// Maps to the [categories] table in SQLite.
/// Field names mirror the backend SQLAlchemy Category model exactly.
@DataClassName('CategoryRow')
class CategoriesTable extends Table {
  @override
  String get tableName => 'categories';

  // Primary key — UUID string
  TextColumn get id => text()();

  TextColumn get userId => text().named('user_id')();

  TextColumn get name => text()();

  // Hex colour string e.g. '#FF6B6B' — mirrors backend colour field
  TextColumn get colour => text()();

  // The id of the category's art, e.g. 'checklist'. Null when none was chosen.
  TextColumn get icon => text().nullable()();

  IntColumn get createdAt => integer().named('created_at')();
  IntColumn get updatedAt => integer().named('updated_at')();

  // Soft delete — mirrors backend deleted_at pattern
  IntColumn get deletedAt => integer().named('deleted_at').nullable()();

  @override
  Set<Column> get primaryKey => {id};
}