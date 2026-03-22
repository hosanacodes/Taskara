import 'package:drift/drift.dart';

/// Maps to the [recurrence_rules] table in SQLite.
/// Field names mirror the backend SQLAlchemy RecurrenceRule model exactly.
///
/// Note: PostgreSQL uses a String[] array for days_of_week.
/// SQLite has no native array type so we store it as a JSON string
/// e.g. '["mon","wed"]' — same format the backend uses.
@DataClassName('RecurrenceRuleRow')
class RecurrenceRulesTable extends Table {
  @override
  String get tableName => 'recurrence_rules';

  // Primary key — UUID string
  TextColumn get id => text()();

  TextColumn get userId => text().named('user_id')();

  // 'daily' | 'weekly' | 'monthly' — mirrors backend frequency field
  TextColumn get frequency => text()();

  // Every N frequency units — mirrors backend interval field
  IntColumn get interval => integer().withDefault(const Constant(1))();

  // JSON-encoded list e.g. '["mon","wed"]' — weekly only
  // Mirrors backend days_of_week ARRAY(String)
  TextColumn get daysOfWeek => text().named('days_of_week').nullable()();

  // e.g. 15 — monthly only, mirrors backend day_of_month
  IntColumn get dayOfMonth => integer().named('day_of_month').nullable()();

  // e.g. -1 for last — monthly only, mirrors backend week_of_month
  IntColumn get weekOfMonth => integer().named('week_of_month').nullable()();

  // Unix timestamp — stop recurring after this date
  IntColumn get endDate => integer().named('end_date').nullable()();

  // Stop after N occurrences
  IntColumn get maxCount => integer().named('max_count').nullable()();

  IntColumn get createdAt => integer().named('created_at')();

  @override
  Set<Column> get primaryKey => {id};
}