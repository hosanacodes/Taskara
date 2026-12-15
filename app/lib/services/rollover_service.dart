import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/app_database.dart';
import '../models/task.dart';
import '../providers/auth_providers.dart';
import '../providers/task_providers.dart';
import '../providers/notification_providers.dart';
import 'notification_service.dart';

// ── RolloverService ───────────────────────────────────────────────────────────

/// Runs the daily rollover logic once per day at the user's wake-up time.
///
/// "Overdue" is a derived state in Taskara — there is no separate DB column.
/// A task is overdue by [Task.isOverdue]: a timed task once its due time has
/// passed, an all-day task from the day after its due day.
/// The screens work it out from the tasks they load, so display needs nothing
/// from here.
///
/// What this service does:
///   1. Queries Pending tasks of the signed-in account that are overdue
///   2. Fires a rollover notification with the count
///   3. Checks which of those have been overdue for 7+ days → fires per-task prompt
///   4. Reschedules itself for tomorrow at wake-up time
///
/// A service belongs to one account; the provider builds a new one when the
/// signed-in account changes. With no account, or a guest, it does nothing.
class RolloverService {
  RolloverService({
    required AppDatabase        db,
    required NotificationService notificationService,
    required SharedPreferences  prefs,
    required String?            userId,
  })  : _db                  = db,
        _notificationService = notificationService,
        _prefs               = prefs,
        _userId              = userId;

  final AppDatabase         _db;
  final NotificationService _notificationService;
  final SharedPreferences   _prefs;
  /// The id of the signed-in user when this service was made: an account's, or
  /// 'guest', or null while nobody is signed in.
  final String?             _userId;

  static const _wakeUpHourKey     = 'wake_up_hour';
  static const _wakeUpMinuteKey   = 'wake_up_minute';
  static const _guestId           = 'guest';
  static const _defaultWakeHour   = 7;
  static const _defaultWakeMinute = 0;

  /// The account this service checks for, or null when there is none: nobody is
  /// signed in, or the user is a guest, whose tasks get no check.
  String? get _account {
    final id = _userId;
    return id == null || id.isEmpty || id == _guestId ? null : id;
  }

  /// Where [userId]'s "already ran today" marker is kept. The one value kept
  /// for every account under 'last_rollover_date' is no longer read.
  static String _lastRolloverKeyFor(String userId) =>
      'last_rollover_date_$userId';

  // ── Public API ────────────────────────────────────────────────────────────

  /// Call once on app launch (after auth is confirmed).
  /// Runs rollover if it hasn't already run today, then schedules tomorrow's.
  Future<void> initialise() async {
    final userId = _account;
    if (userId == null) return;

    if (!await _hasRanToday(userId)) {
      await performRollover();
    }
    await _scheduleNextRollover();
  }

  /// Performs the full rollover right now.
  /// Also called directly when the scheduled notification fires.
  Future<void> performRollover() async {
    final userId = _account;
    if (userId == null) return;

    final now   = DateTime.now();
    final nowMs = now.millisecondsSinceEpoch;

    // Get all pending tasks for this user.
    final pendingRows = await _db.tasksDao.filterTasks(
      userId: userId,
      status: 'pending',
    );

    // Keep the overdue ones by the rule the rest of the app uses, then split
    // off the 7-day overdue in Dart — no extra DAO needed.
    final overdue = pendingRows
        .where((t) => Task.fromRow(t).isOverdue)
        .toList();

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

    await _markRanToday(userId);
    await _scheduleNextRollover();
  }

  /// Update wake-up time and re-arm the rollover alarm for it. With no account
  /// the time is kept and no alarm is armed, as no check runs for a guest.
  Future<void> setWakeUpTime(int hour, int minute) async {
    await _prefs.setInt(_wakeUpHourKey,   hour);
    await _prefs.setInt(_wakeUpMinuteKey, minute);
    if (_account == null) return;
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

  Future<bool> _hasRanToday(String userId) async {
    final stored = _prefs.getString(_lastRolloverKeyFor(userId));
    if (stored == null) return false;
    final last  = DateTime.tryParse(stored);
    if (last == null) return false;
    final today = DateTime.now();
    return last.year == today.year &&
        last.month == today.month &&
        last.day == today.day;
  }

  Future<void> _markRanToday(String userId) async {
    await _prefs.setString(
      _lastRolloverKeyFor(userId),
      DateTime.now().toIso8601String(),
    );
  }
}

// ── Provider ──────────────────────────────────────────────────────────────────

final rolloverServiceProvider = Provider<RolloverService>((ref) {
  return RolloverService(
    db:                  ref.read(appDatabaseProvider),
    notificationService: ref.read(notificationServiceProvider),
    prefs:               ref.read(sharedPreferencesProvider),
    // Watched, so a new account gets a service of its own and the one made for
    // the account before is dropped. Null or 'guest' means no check.
    userId:              ref.watch(currentUserIdProvider),
  );
});