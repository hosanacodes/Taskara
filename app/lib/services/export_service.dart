import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../models/recurrence_rule.dart';
import '../models/subtask.dart';
import '../models/task.dart';
import '../providers/auth_providers.dart';
import '../providers/category_providers.dart';
import '../providers/task_providers.dart';
import '../repositories/category_repository.dart';
import '../repositories/task_repository.dart';

/// The layout version written to the file's "format" key. Raise it when a key
/// is renamed or removed, so that a reader can tell old files from new ones.
const int tasksExportFormat = 1;

/// The export of [userId]'s tasks as a map that encodes straight to JSON.
///
/// [userId] is the signed-in user's id, or 'guest'. Deleted tasks, categories
/// and sub-tasks are left out. Tasks come oldest first, and carry names and
/// values instead of ids; no id, user id or sync field is written.
///
/// Every time is ISO 8601 in UTC, as the sync sends them. A task with "all_day"
/// true is due at local midnight of its day, so its "due" reads as the previous
/// evening in a zone east of UTC.
///
/// [now] is the time written as "exported_at", the current one when not given.
Future<Map<String, dynamic>> buildTasksExport({
  required String userId,
  required TaskRepository tasks,
  required CategoryRepository categories,
  DateTime? now,
}) async {
  final liveCategories = await categories.getAllCategories(userId);
  final categoryNames = {for (final c in liveCategories) c.id: c.name};

  // Not deleted, with tags, sub-tasks and repeat rule loaded. No filter given.
  final liveTasks = [...await tasks.filterTasks(userId: userId)]..sort((a, b) {
      final byCreated = a.createdAt.compareTo(b.createdAt);
      return byCreated != 0 ? byCreated : a.id.compareTo(b.id);
    });

  return {
    'app': 'Taskara',
    'format': tasksExportFormat,
    'exported_at': _utc(now ?? DateTime.now()),
    'categories': [
      for (final c in liveCategories)
        {'name': c.name, 'colour': c.colour, 'icon': c.icon},
    ],
    'tasks': [
      for (final task in liveTasks) _taskEntry(task, categoryNames),
    ],
  };
}

/// Writes [export] as indented JSON to the temporary directory, or to
/// [directory] when given, as `taskara-tasks-YYYY-MM-DD.json` with the local
/// date of [now] (today when not given). A file of the same name is replaced.
/// Returns the file.
Future<File> writeTasksExport(
  Map<String, dynamic> export, {
  DateTime? now,
  Directory? directory,
}) async {
  final folder = directory ?? await getTemporaryDirectory();
  final file = File('${folder.path}/${tasksExportFileName(now)}');
  const encoder = JsonEncoder.withIndent('  ');
  await file.writeAsString(encoder.convert(export), flush: true);
  return file;
}

/// The name of the export file for the local day of [now], today when null.
String tasksExportFileName([DateTime? now]) {
  final day = (now ?? DateTime.now()).toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  // Built by hand: a locale's date format may use other digits.
  return 'taskara-tasks-${day.year.toString().padLeft(4, '0')}'
      '-${two(day.month)}-${two(day.day)}.json';
}

String _utc(DateTime time) => time.toUtc().toIso8601String();

String? _utcOrNull(DateTime? time) => time == null ? null : _utc(time);

Map<String, dynamic> _taskEntry(Task task, Map<String, String> categoryNames) {
  final rule = task.recurrence;
  return {
    'title': task.title,
    'description': task.description,
    'status': task.status,
    'priority': task.priority,
    'due': _utcOrNull(task.dueAt),
    'all_day': task.isAllDay,
    'duration_mins': task.durationMins,
    'reminder_mins': task.reminderMins,
    // A category that was deleted is not in the map, and reads as none.
    'category': task.categoryId == null ? null : categoryNames[task.categoryId],
    'tags': [for (final tag in task.tags) tag.name]..sort(),
    'subtasks': [for (final s in task.subtasks) _subtaskEntry(s)],
    // A task whose series was stopped keeps its rule, but no longer repeats.
    'repeat': task.isRecurring && rule != null ? _repeatEntry(rule) : null,
    'created_at': _utc(task.createdAt),
    'completed_at': _utcOrNull(task.completedAt),
  };
}

Map<String, dynamic> _subtaskEntry(Subtask subtask) {
  return {'title': subtask.title, 'done': subtask.isDone};
}

Map<String, dynamic> _repeatEntry(RecurrenceRule rule) {
  return {
    'frequency': rule.frequency,
    'interval': rule.interval,
    'days_of_week': rule.daysOfWeek,
    'day_of_month': rule.dayOfMonth,
    'week_of_month': rule.weekOfMonth,
    'end_date': _utcOrNull(rule.endDate),
    'end_count': rule.maxCount,
  };
}

/// Makes the file that the Settings row shares.
///
/// It reads through the repositories and writes the temporary directory; the
/// caller owns the share sheet.
class ExportService {
  ExportService({
    required TaskRepository tasks,
    required CategoryRepository categories,
    required String Function() ownerId,
  })  : _tasks = tasks,
        _categories = categories,
        _ownerId = ownerId;

  final TaskRepository _tasks;
  final CategoryRepository _categories;

  /// The id whose tasks are exported: the account's, or 'guest'.
  final String Function() _ownerId;

  /// Writes the current owner's tasks to a file and gives it, or gives null,
  /// writing nothing, when there is no task to export. Throws when the tasks
  /// cannot be read or the file cannot be written.
  Future<File?> exportTasks() async {
    final export = await buildTasksExport(
      userId: _ownerId(),
      tasks: _tasks,
      categories: _categories,
    );
    if ((export['tasks'] as List).isEmpty) return null;
    return writeTasksExport(export);
  }
}

/// The exporter of the app.
final exportServiceProvider = Provider<ExportService>((ref) {
  return ExportService(
    tasks: ref.read(taskRepositoryProvider),
    categories: ref.read(categoryRepositoryProvider),
    ownerId: () => ref.read(currentUserIdProvider) ?? 'guest',
  );
});
