import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/task_reminder.dart';
import '../providers/auth_providers.dart';
import '../providers/notification_providers.dart';
import '../providers/task_providers.dart';
import '../repositories/task_repository.dart';
import 'morning_summary_scheduler.dart';
import 'notification_service.dart';

/// Keeps the pending reminders and overdue alerts in step with the tasks, and
/// has the morning summaries worked out again after them.
///
/// It reads tasks from the database and hands them to [NotificationService],
/// so call it once a write has finished, never inside a transaction. Nothing
/// here throws: a failure is logged and the caller carries on, since a task
/// that saved is not undone by a reminder that did not schedule.
///
/// Calls run one after another, so a cancel-all and the schedules after it are
/// never mixed with another call's.
class ReminderScheduler {
  ReminderScheduler({
    required NotificationService notifications,
    required TaskRepository tasks,
    required MorningSummaryScheduler summaries,
    required String? Function() ownerId,
  })  : _notifications = notifications,
        _tasks = tasks,
        _summaries = summaries,
        _ownerId = ownerId;

  final NotificationService _notifications;
  final TaskRepository _tasks;
  final MorningSummaryScheduler _summaries;

  /// The id whose tasks get reminders: the account's, or 'guest'; null while
  /// nobody is signed in or the sign-in is still being read.
  final String? Function() _ownerId;

  Future<void> _tail = Future<void>.value();

  /// Puts task [taskId]'s notifications in step with the task as it is stored
  /// now. Its reminder is scheduled for its reminder time, or cancelled when the
  /// task is gone, deleted, not pending, or has no reminder time ahead. Its
  /// overdue alert is scheduled for its due time, or cancelled when it is an
  /// event or [overdueAlertTime] gives none.
  Future<void> rescheduleTask(String taskId) {
    _enqueue('reschedule task $taskId', () async {
      final task = await _tasks.findTask(taskId);
      // A reminder that fails does not leave the alert as it was.
      await _attempt('reminder of task $taskId', () async {
        if (task == null) {
          await _notifications.cancelTaskReminders(taskId);
        } else {
          await _notifications.scheduleTaskReminder(task);
        }
      });
      if (task == null ||
          task.isEvent ||
          overdueAlertTime(task, DateTime.now()) == null) {
        await _notifications.cancelOverdueAlert(taskId);
      } else {
        await _notifications.scheduleOverdueAlert(task);
      }
    });
    return _enqueue('morning summaries', _summaries.reschedule);
  }

  /// Cancels task [taskId]'s overdue alert, pending or already showing, and
  /// leaves its reminder alone.
  Future<void> cancelOverdueAlert(String taskId) {
    return _enqueue(
      'cancel overdue alert of task $taskId',
      () => _notifications.cancelOverdueAlert(taskId),
    );
  }

  /// Cancels every pending reminder and overdue alert, then schedules a
  /// reminder for each pending task of the current owner that has a reminder
  /// time ahead, and an alert for each open one with a due time ahead. Then
  /// removes what is still showing for tasks it no longer applies to. Does
  /// nothing while the owner is not known.
  Future<void> rescheduleAll() {
    _enqueue('reschedule all', () async {
      final owner = _ownerId();
      if (owner == null) return;

      // One task that fails does not leave the others unscheduled, and the
      // reminders failing does not leave the alerts as they were.
      await _attempt('reschedule reminders', () async {
        await _notifications.cancelAllTaskReminders();
        for (final task in await _tasks.reminderTasks(owner)) {
          await _attempt(
            'reminder of task ${task.id}',
            () => _notifications.scheduleTaskReminder(task),
          );
        }
      });
      await _notifications.cancelAllOverdueAlerts();
      for (final task in await _tasks.overdueAlertTasks(owner)) {
        if (overdueAlertTime(task, DateTime.now()) == null) continue;
        await _attempt(
          'overdue alert of task ${task.id}',
          () => _notifications.scheduleOverdueAlert(task),
        );
      }
    });
    // A job of its own, so it runs whatever failed above, and its failing stops
    // nothing.
    _enqueue('remove leftover notifications', _removeLeftovers);
    return _enqueue('morning summaries', _summaries.reschedule);
  }

  /// Removes each showing reminder and overdue alert that is not for one of the
  /// owner's open tasks with a due date: its task was finished, deleted or left
  /// without a date on another device, or is another account's. A reminder of an
  /// event that still has one stays too; an event has no alert. Told apart by
  /// channel, since a reminder and an alert can share an id; anything on
  /// another channel, or on none, stays.
  Future<void> _removeLeftovers() async {
    final owner = _ownerId();
    if (owner == null) return;

    final showing = await _notifications.showingNotifications();
    if (showing.isEmpty) return;

    final tasks = await _tasks.overdueAlertTasks(owner);
    final current = {
      NotificationService.reminderChannelId: {
        for (final task in tasks) NotificationService.reminderId(task.id),
        // Events are only among these.
        for (final task in await _tasks.reminderTasks(owner))
          NotificationService.reminderId(task.id),
      },
      NotificationService.overdueChannelId: {
        for (final task in tasks) NotificationService.overdueAlertId(task.id),
      },
    };
    for (final (:id, :channelId) in showing) {
      final ids = current[channelId];
      if (ids == null || ids.contains(id)) continue;
      await _attempt(
        'remove leftover notification $id',
        () => _notifications.cancel(id),
      );
    }
  }

  /// Cancels every notification, pending and showing, for when the user signs
  /// out or deletes the account.
  Future<void> cancelAll() {
    _enqueue('cancel all', _notifications.cancelAll);
    return _enqueue('cancel morning summaries', _summaries.cancel);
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
      debugPrint('ReminderScheduler: $what failed: $error');
    }
  }
}

/// The id whose tasks get notifications, as both schedulers below read it.
String? _ownerId(Ref ref) {
  final auth = ref.read(authProvider);
  if (auth.isAuthenticated || auth.isGuest) return auth.userId ?? 'guest';
  return null;
}

/// The morning summary scheduler of the app.
final morningSummarySchedulerProvider =
    Provider<MorningSummaryScheduler>((ref) {
  return MorningSummaryScheduler(
    notifications: ref.read(notificationServiceProvider),
    tasks: ref.read(taskRepositoryProvider),
    preferences: () => ref.read(notificationPreferencesProvider),
    ownerId: () => _ownerId(ref),
  );
});

/// The scheduler of the app.
final reminderSchedulerProvider = Provider<ReminderScheduler>((ref) {
  return ReminderScheduler(
    notifications: ref.read(notificationServiceProvider),
    tasks: ref.read(taskRepositoryProvider),
    summaries: ref.read(morningSummarySchedulerProvider),
    ownerId: () => _ownerId(ref),
  );
});
