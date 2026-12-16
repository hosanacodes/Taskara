import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/models/recurrence_rule.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/services/recurrence_service.dart';

const _uuid = Uuid();

/// The repeat settings a user picks in the task form.
class RecurrenceSettings {
  const RecurrenceSettings({
    required this.frequency,
    this.interval = 1,
    this.daysOfWeek,
    this.dayOfMonth,
    this.weekOfMonth,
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

  /// Monthly only: repeat on a relative day, the weekday of the task's due
  /// date in this week of the month (1 to 4, or -1 for the last). Null: on
  /// the due date's day of the month.
  final int? weekOfMonth;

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
        rule.weekOfMonth == weekOfMonth &&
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
      weekOfMonth: Value(settings.weekOfMonth),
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
      weekOfMonth: Value(settings.weekOfMonth),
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

  /// Whether the rule has an open event: one not deleted and not over at [now].
  Future<bool> hasOpenEvent(String ruleId, DateTime now) async {
    final rows = await _db.recurrenceRulesDao.getLiveEventsForRule(ruleId);
    return rows.any((row) => !Task.fromRow(row).hasEnded(now));
  }

  /// The non-deleted events of the rule, over or not.
  Future<List<TaskRow>> liveEvents(String ruleId) =>
      _db.recurrenceRulesDao.getLiveEventsForRule(ruleId);

  /// The occurrences of [rule] after [after] and before [before], in order,
  /// within what is left of its number of times.
  Future<List<DateTime>> occurrencesBetween(
    RecurrenceRule rule, {
    required DateTime after,
    required DateTime before,
  }) async {
    final existing = await countLiveTasks(rule.id);
    // A day apart at most, so this many always reach past [before].
    final count = before.difference(after).inDays + 2;
    if (count <= 0) return const [];
    return const RecurrenceService()
        .nextOccurrences(
          rule,
          after: after,
          count: count,
          existingCount: existing,
        )
        .where((date) => date.isBefore(before))
        .toList();
  }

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
