import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

// Tables
import 'tables/tasks_table.dart';
import 'tables/categories_table.dart';
import 'tables/tags_table.dart';
import 'tables/subtasks_table.dart';
import 'tables/recurrence_rules_table.dart';
import 'tables/sync_queue_table.dart';

// DAOs
import 'daos/tasks_dao.dart';
import 'daos/categories_dao.dart';
import 'daos/tags_dao.dart';
import 'daos/subtasks_dao.dart';
import 'daos/recurrence_rules_dao.dart';

part 'app_database.g.dart';

/// Current schema version. Increment this whenever tables change
/// and add a migration step in [migration] below.
const int _kSchemaVersion = 5;

/// The single Drift database instance for the app.
///
/// All local reads and writes go through this class via the DAOs.
/// Riverpod providers hold a singleton reference to this instance.
///
/// Tables registered here:
///   TasksTable, TaskTagsTable, CategoriesTable, TagsTable,
///   SubtasksTable, RecurrenceRulesTable, SyncQueueTable
@DriftDatabase(
  tables: [
    TasksTable,
    TaskTagsTable,
    CategoriesTable,
    TagsTable,
    SubtasksTable,
    RecurrenceRulesTable,
    SyncQueueTable,
  ],
  daos: [
    TasksDao,
    CategoriesDao,
    TagsDao,
    SubtasksDao,
    RecurrenceRulesDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  /// Constructor used in tests — accepts an in-memory connection.
  AppDatabase.forTesting(super.connection);

  @override
  int get schemaVersion => _kSchemaVersion;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (m) async {
        // Create all tables on first install
        await m.createAll();
      },
      onUpgrade: (m, from, to) async {
        // One step for each version, so an install of any age catches up.
        if (from < 2) {
          // Categories gain an icon. Existing rows keep everything and have
          // none.
          await m.addColumn(categoriesTable, categoriesTable.icon);
        }
        if (from < 3) {
          // Sub-tasks gain a soft delete. Existing rows keep everything and
          // are not deleted.
          await m.addColumn(subtasksTable, subtasksTable.deletedAt);
        }
        if (from < 4) {
          // Tasks gain a reminder. Existing rows keep everything and have
          // none.
          await m.addColumn(tasksTable, tasksTable.reminderMins);
        }
        if (from < 5) {
          // Tasks gain what an event needs. Existing rows keep everything and
          // are plain tasks.
          await m.addColumn(tasksTable, tasksTable.kind);
          await m.addColumn(tasksTable, tasksTable.endAt);
          await m.addColumn(tasksTable, tasksTable.isAllDay);
          await m.addColumn(tasksTable, tasksTable.location);
        }
      },
      beforeOpen: (details) async {
        // Enable foreign key enforcement — SQLite disables this by default
        await customStatement('PRAGMA foreign_keys = ON');
      },
    );
  }
}

/// Opens (or creates) the SQLite database file on the device.
LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'taskara.db'));
    return NativeDatabase.createInBackground(file);
  });
}