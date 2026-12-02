import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/models/recurrence_rule.dart';

const _uuid = Uuid();

/// The repeat settings a user picks in the task form.
class RecurrenceSettings {
  const RecurrenceSettings({
    required this.frequency,
    this.interval = 1,
    this.daysOfWeek,
    this.dayOfMonth,
    this.endDate,
    this.maxCount,
  });

  /// 'daily' | 'weekly' | 'monthly'
  final String frequency;
  final int interval;

  /// Weekly only, e.g. ['mon', 'wed']. Null or empty: the due date's weekday.
  final List<String>? daysOfWeek;

  /// Monthly only.
  final int? dayOfMonth;

  final DateTime? endDate;
  final int? maxCount;

  /// Whether [rule] already holds these settings.
  bool matches(RecurrenceRule rule) {
    final days = daysOfWeek ?? const <String>[];
    final ruleDays = rule.daysOfWeek ?? const <String>[];
    return rule.frequency == frequency &&
        rule.interval == interval &&
        days.length == ruleDays.length &&
        days.toSet().containsAll(ruleDays) &&
        rule.dayOfMonth == dayOfMonth &&
        rule.weekOfMonth == null &&
        rule.endDate == endDate &&
        rule.maxCount == maxCount;
  }
}

/// Reads and writes recurrence rules. Callers run these inside their own
/// transaction when a rule changes together with a task.
class RecurrenceRepository {
  RecurrenceRepository(this._db);

  final AppDatabase _db;

  /// Saves a new rule for [userId] from [settings].
  Future<RecurrenceRule> createRule({
    required String userId,
    required RecurrenceSettings settings,
    required DateTime now,
  }) async {
    final id = _uuid.v4();
    await _db.recurrenceRulesDao.insertRule(RecurrenceRulesTableCompanion(
      id: Value(id),
      userId: Value(userId),
      createdAt: Value(now.millisecondsSinceEpoch),
      frequency: Value(settings.frequency),
      interval: Value(settings.interval),
      daysOfWeek: Value(_encodeDays(settings.daysOfWeek)),
      dayOfMonth: Value(settings.dayOfMonth),
      weekOfMonth: const Value(null),
      endDate: Value(settings.endDate?.millisecondsSinceEpoch),
      maxCount: Value(settings.maxCount),
    ));
    final rule = (await getRule(id))!;
    await _enqueue(rule, 'create');
    return rule;
  }

  /// Replaces the settings of rule [id]. Tasks already created keep their
  /// dates; only the tasks created from now on follow the new settings.
  Future<RecurrenceRule?> updateRule(
    String id,
    RecurrenceSettings settings,
  ) async {
    await _db.recurrenceRulesDao.updateRule(RecurrenceRulesTableCompanion(
      id: Value(id),
      frequency: Value(settings.frequency),
      interval: Value(settings.interval),
      daysOfWeek: Value(_encodeDays(settings.daysOfWeek)),
      dayOfMonth: Value(settings.dayOfMonth),
      weekOfMonth: const Value(null),
      endDate: Value(settings.endDate?.millisecondsSinceEpoch),
      maxCount: Value(settings.maxCount),
    ));
    final rule = await getRule(id);
    if (rule != null) await _enqueue(rule, 'update');
    return rule;
  }

  Future<RecurrenceRule?> getRule(String id) async {
    final row = await _db.recurrenceRulesDao.getRuleById(id);
    return row == null ? null : RecurrenceRule.fromRow(row);
  }

  /// Non-deleted tasks of the rule; they count towards its number of times.
  Future<int> countLiveTasks(String ruleId) =>
      _db.recurrenceRulesDao.countLiveTasksForRule(ruleId);

  /// A non-deleted task of the rule that is not done yet, if any.
  Future<TaskRow?> findOpenTask(String ruleId) =>
      _db.recurrenceRulesDao.findOpenTaskForRule(ruleId);

  static String? _encodeDays(List<String>? days) =>
      days == null || days.isEmpty ? null : jsonEncode(days);

  /// Queues the whole [rule] for upload. Runs inside the caller's transaction,
  /// so the rule, its task and both queue items are written together.
  Future<void> _enqueue(RecurrenceRule rule, String operation) async {
    await _db.into(_db.syncQueueTable).insert(SyncQueueTableCompanion(
          id: Value(_uuid.v4()),
          entityType: const Value(recurrenceRuleEntity),
          entityId: Value(rule.id),
          operation: Value(operation),
          payload: Value(jsonEncode(rule.toJson())),
          createdAt: Value(DateTime.now().millisecondsSinceEpoch),
          attempts: const Value(0),
        ));
  }
}

/// The sync queue's entity type for recurrence rules.
const String recurrenceRuleEntity = 'recurrence_rule';
