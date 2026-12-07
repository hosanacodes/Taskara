import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/app_database.dart';
import '../providers/auth_providers.dart';
import '../providers/task_providers.dart';
import '../providers/notification_providers.dart';
import 'notification_service.dart';

// ── RolloverService ───────────────────────────────────────────────────────────

/// Runs the daily rollover logic once per day at the user's wake-up time.
///
/// "Overdue" is a derived state in Taskara — there is no separate DB column.
/// A task is overdue when: status is pending/ongoing AND dueAt < now.
/// The screens work it out from the tasks they load, so display needs nothing
/// from here.
///
/// What this service does:
///   1. Queries Pending tasks with dueAt in the past for the current [userId]
///   2. Fires a rollover notification with the count
///   3. Checks which of those have been overdue for 7+ days → fires per-task prompt
///   4. Reschedules itself for tomorrow at wake-up time
class RolloverService {
  RolloverService({
    required AppDatabase        db,
    required NotificationService notificationService,
    required SharedPreferences  prefs,
    required String             userId,
  })  : _db                  = db,
        _notificationService = notificationService,
        _prefs               = prefs,
        _userId              = userId;

  final AppDatabase         _db;
  final NotificationService _notificationService;
  final SharedPreferences   _prefs;
  /// The userId whose tasks this rollover operates on.
  final String              _userId;

  static const _wakeUpHourKey     = 'wake_up_hour';
  static const _wakeUpMinuteKey   = 'wake_up_minute';
  static const _lastRolloverKey   = 'last_rollover_date';
  static const _defaultWakeHour   = 7;
  static const _defaultWakeMinute = 0;

  // ── Public API ────────────────────────────────────────────────────────────

  /// Call once on app launch (after auth is confirmed).
  /// Runs rollover if it hasn't already run today, then schedules tomorrow's.
  Future<void> initialise() async {
    if (!await _hasRanToday()) {
      await performRollover();
    }
    await _scheduleNextRollover();
  }

  /// Performs the full rollover right now.
  /// Also called directly when the scheduled notification fires.
  Future<void> performRollover() async {
    final now   = DateTime.now();
    final nowMs = now.millisecondsSinceEpoch;

    // Get all pending tasks for this user that are past their due date.
    final pendingRows = await _db.tasksDao.filterTasks(
      userId: _userId,
      status: 'pending',
    );

    // Split into overdue vs 7-day overdue in Dart — no extra DAO needed.
    final overdue = pendingRows.where((t) {
      if (t.dueAt == null) return false;
      return t.dueAt! < nowMs;
    }).toList();

    final sevenDayOverdue = overdue.where((t) {
      final due = t.dueAt!;
      return nowMs - due >= const Duration(days: 7).inMilliseconds;
    }).toList();

    // Rollover notification (total count)
    if (overdue.isNotEmpty) {
      await _notificationService.showRolloverNotification(
        overdueCount: overdue.length,
      );
    }

    // Per-task 7-day prompt
    for (final task in sevenDayOverdue) {
      await _notificationService.showSevenDayOverdueNotification(
        taskId:    task.id,
        taskTitle: task.title,
      );
    }

    await _markRanToday();
    await _scheduleNextRollover();
  }

  /// Update wake-up time and reschedule the rollover alarm.
  Future<void> setWakeUpTime(int hour, int minute) async {
    await _prefs.setInt(_wakeUpHourKey,   hour);
    await _prefs.setInt(_wakeUpMinuteKey, minute);
    await _scheduleNextRollover();
  }

  /// Returns the current wake-up time.
  ({int hour, int minute}) getWakeUpTime() => (
    hour:   _prefs.getInt(_wakeUpHourKey)   ?? _defaultWakeHour,
    minute: _prefs.getInt(_wakeUpMinuteKey) ?? _defaultWakeMinute,
  );

  // ── Scheduling ────────────────────────────────────────────────────────────

  Future<void> _scheduleNextRollover() async {
    final wakeUp = getWakeUpTime();
    final now    = DateTime.now();

    var trigger = DateTime(now.year, now.month, now.day, wakeUp.hour, wakeUp.minute);
    if (!trigger.isAfter(now)) {
      trigger = trigger.add(const Duration(days: 1));
    }

    await _notificationService.scheduleRolloverAlarm(triggerAt: trigger);
  }

  // ── Persistence ───────────────────────────────────────────────────────────

  Future<bool> _hasRanToday() async {
    final stored = _prefs.getString(_lastRolloverKey);
    if (stored == null) return false;
    final last  = DateTime.tryParse(stored);
    if (last == null) return false;
    final today = DateTime.now();
    return last.year == today.year &&
        last.month == today.month &&
        last.day == today.day;
  }

  Future<void> _markRanToday() async {
    await _prefs.setString(_lastRolloverKey, DateTime.now().toIso8601String());
  }
}

// ── Provider ──────────────────────────────────────────────────────────────────

final rolloverServiceProvider = Provider<RolloverService>((ref) {
  return RolloverService(
    db:                  ref.read(appDatabaseProvider),
    notificationService: ref.read(notificationServiceProvider),
    prefs:               ref.read(sharedPreferencesProvider),
    // Falls back to 'guest' so rollover works correctly in guest mode too.
    userId:              ref.read(currentUserIdProvider) ?? 'guest',
  );
});