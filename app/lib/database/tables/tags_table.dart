import 'package:drift/drift.dart';

/// Maps to the [tags] table in SQLite.
/// Field names mirror the backend SQLAlchemy Tag model exactly.
@DataClassName('TagRow')
class TagsTable extends Table {
  @override
  String get tableName => 'tags';

  // Primary key — UUID string
  TextColumn get id => text()();

  TextColumn get userId => text().named('user_id')();

  // Tag names are unique per user — enforced at the backend level
  TextColumn get name => text()();

  @override
  Set<Column> get primaryKey => {id};
}