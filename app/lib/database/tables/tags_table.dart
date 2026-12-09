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

  // Neither this table nor the backend enforces unique names per user. Code
  // matches a tag by its cleaned name (see cleanTagName).
  TextColumn get name => text()();

  @override
  Set<Column> get primaryKey => {id};
}