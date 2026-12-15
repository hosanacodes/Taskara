import 'package:flutter/foundation.dart' show debugPrint;

import '../models/morning_summary.dart';
import '../providers/notification_providers.dart';
import '../repositories/task_repository.dart';
import 'notification_service.dart';

/// Keeps the morning summaries of the next [mornings] mornings in step with the
/// tasks and the settings.
///
/// Each summary is worked out from the tasks as they are stored now, so call
/// [reschedule] after any change to them. Nothing here throws: a failure is
/// logged and the caller carries on.
///
/// Calls run one after another, so a cancel and the schedules after it are
/// never mixed with another call's.
class MorningSummaryScheduler {
  MorningSummaryScheduler({
    required NotificationService notifications,
    required TaskRepository tasks,
    required NotificationPreferences Function() preferences,
    required String? Function() ownerId,
    DateTime Function() now = DateTime.now,
  })  : _notifications = notifications,
        _tasks = tasks,
        _preferences = preferences,
        _ownerId = ownerId,
        _now = now;

  /// How many mornings ahead are prepared.
  static const int mornings = 7;

  final NotificationService _notifications;
  final TaskRepository _tasks;

  /// The settings as they are now: the start of the day, and whether the
  /// summary is on.
  final NotificationPreferences Function() _preferences;

  /// The id whose tasks are summed up: the account's, or 'guest'; null while
  /// nobody is signed in or the sign-in is still being read.
  final String? Function() _ownerId;

  final DateTime Function() _now;

  Future<void> _tail = Future<void>.value();

  /// Cancels the pending summaries, then, while the summary is on, schedules
  /// one for each of the next mornings that has something to say. Does nothing
  /// while the owner is not known.
  Future<void> reschedule() {
    return _enqueue('reschedule', () async {
      final owner = _ownerId();
      if (owner == null) return;

      await _attempt(
        'cancel the old day-start notifications',
        _notifications.cancelOldDayStartNotifications,
      );
      await _notifications.cancelPendingMorningSummaries();

      final preferences = _preferences();
      if (!preferences.digestEnabled) return;

      // The open tasks with a due date; one without is in no summary.
      final tasks = await _tasks.overdueAlertTasks(owner);
      for (final morning in _nextMornings(preferences)) {
        final summary = buildMorningSummary(tasks, morning);
        if (summary == null) continue;
        // One morning that fails does not leave the others unscheduled.
        await _attempt(
          'summary for $morning',
          () => _notifications.scheduleMorningSummary(
            at: morning,
            summary: summary,
          ),
        );
      }
    });
  }

  /// Cancels the pending summaries, for when the user signs out.
  Future<void> cancel() =>
      _enqueue('cancel', _notifications.cancelPendingMorningSummaries);

  /// The next [mornings] starts of the day after now, in local time.
  List<DateTime> _nextMornings(NotificationPreferences preferences) {
    final now = _now().toLocal();
    DateTime morning(int days) => DateTime(now.year, now.month, now.day + days,
        preferences.wakeUpHour, preferences.wakeUpMinute);

    final first = morning(0).isAfter(now) ? 0 : 1;
    return [for (var i = 0; i < mornings; i++) morning(first + i)];
  }

  Future<void> _enqueue(String what, Future<void> Function() job) {
    final run = _tail.then((_) => _attempt(what, job));
    _tail = run;
    return run;
  }

  /// Runs [job] and logs a failure instead of throwing it.
  Future<void> _attempt(String what, Future<void> Function() job) async {
    try {
      await job();
    } catch (error) {
      debugPrint('MorningSummaryScheduler: $what failed: $error');
    }
  }
}
