import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz_data;

import '../models/task.dart';
import '../models/task_reminder.dart';
import '../providers/notification_providers.dart'; // sharedPreferencesProvider

// ── Notification ID ranges ────────────────────────────────────────────────────
//   0              — morning digest (daily repeating)
//   1              — rollover alarm
//   2              — rollover result ("N tasks have rolled over")
//   1_000_000+     — task reminders   (derived from task UUID)
//   2_000_000+     — overdue alerts
//   3_000_000+     — 7-day prompts

abstract class _NotifIds {
  static const morningDigest = 0;
  static const rollover      = 1;

  /// The notification that says how many tasks rolled over. It has an id of its
  /// own because re-arming the alarm cancels [rollover], and that would remove
  /// this one with it. Every id derived from a task is 1_000_000 or more, so a
  /// small constant cannot meet one.
  static const rolloverResult = 2;

  static int forReminder(String taskId) => 1000000 + _hash(taskId);
  static int forOverdue(String taskId)  => 2000000 + _hash(taskId);
  static int forSevenDay(String taskId) => 3000000 + _hash(taskId);

  static int _hash(String id) {
    final clean = id.replaceAll('-', '');
    final hex   = clean.length >= 8 ? clean.substring(clean.length - 8) : clean;
    return int.parse(hex, radix: 16) & 0x0FFFFFFF;
  }
}

// ── Android notification channels ─────────────────────────────────────────────

abstract class _Channels {
  static const AndroidNotificationChannel reminders = AndroidNotificationChannel(
    'taskara_reminders', 'Task Reminders',
    description: 'Reminders before a task starts',
    importance:  Importance.high,
    enableVibration: true,
  );
  static const AndroidNotificationChannel digest = AndroidNotificationChannel(
    'taskara_digest', 'Morning Digest',
    description: 'Daily summary of today\'s tasks',
    importance:  Importance.defaultImportance,
  );
  static const AndroidNotificationChannel overdue = AndroidNotificationChannel(
    'taskara_overdue', 'Overdue Alerts',
    description: 'Alerts for overdue tasks',
    importance:  Importance.high,
    enableVibration: true,
  );
  static const AndroidNotificationChannel rollover = AndroidNotificationChannel(
    'taskara_rollover', 'Daily Rollover',
    description: 'Wake-up time rollover summary',
    importance:  Importance.defaultImportance,
  );
}

// ── NotificationService ───────────────────────────────────────────────────────

class NotificationService {
  NotificationService({required SharedPreferences prefs}) : _prefs = prefs;

  final SharedPreferences _prefs;
  final _plugin = FlutterLocalNotificationsPlugin();
  bool  _initialised = false;

  static const _digestHourKey    = 'digest_hour';
  static const _digestMinuteKey  = 'digest_minute';
  static const _digestEnabledKey = 'digest_enabled';
  static const _defaultDigestHour   = 7;
  static const _defaultDigestMinute = 0;

  // ── Initialisation ────────────────────────────────────────────────────────

  Future<void> initialise() async {
    if (_initialised) return;
    tz_data.initializeTimeZones();

    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS:     DarwinInitializationSettings(
          requestAlertPermission: true,
          requestBadgePermission: true,
          requestSoundPermission: true,
        ),
      ),
      onDidReceiveNotificationResponse:           _onTap,
      onDidReceiveBackgroundNotificationResponse: _onBackgroundTap,
    );

    final android = _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      await android.createNotificationChannel(_Channels.reminders);
      await android.createNotificationChannel(_Channels.digest);
      await android.createNotificationChannel(_Channels.overdue);
      await android.createNotificationChannel(_Channels.rollover);
    }

    _initialised = true;
  }

  Future<bool> requestPermission() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    return true;
  }

  bool _reminderPermissionsAsked = false;

  /// Asks for what reminders need, for when the user sets one by hand: the
  /// notification permission if it is not granted, then exact-alarm access if
  /// the plugin says it is not allowed. A refusal is ignored; scheduling falls
  /// back to an inexact alarm. Asks at most once per run of the app.
  Future<void> ensureReminderPermissions() async {
    if (_reminderPermissionsAsked) return;
    _reminderPermissionsAsked = true;
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (android == null) return;
      if (await android.areNotificationsEnabled() != true) {
        await android.requestNotificationsPermission();
      }
      if (await android.canScheduleExactNotifications() != true) {
        await android.requestExactAlarmsPermission();
      }
    } catch (_) {
      // Refused or unavailable: reminders still go out, though less exactly.
    }
  }

  /// The payload of the notification that started the app, or null when it was
  /// started some other way.
  Future<String?> launchPayload() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) return null;
    return details.notificationResponse?.payload;
  }

  // ── Task Reminders ────────────────────────────────────────────────────────

  /// Puts [task]'s reminder in step with the task: the notification already
  /// pending for it is cancelled, then, when the task has a reminder time that
  /// is still ahead, one is scheduled for that instant.
  Future<void> scheduleTaskReminder(Task task) async {
    await cancelTaskReminders(task.id);

    final fireAt = reminderFireTime(task);
    if (fireAt == null || !fireAt.isAfter(DateTime.now())) return;

    await _scheduleExact(
      id:      _NotifIds.forReminder(task.id),
      title:   task.title,
      body:    reminderBody(task, fireAt),
      at:      fireAt,
      channel: _Channels.reminders,
      payload: 'task:${task.id}',
    );
  }

  Future<void> cancelTaskReminders(String taskId) async {
    await _plugin.cancel(_NotifIds.forReminder(taskId));
  }

  /// Cancels every pending task reminder: the ones whose payload is
  /// "task:<id>" and whose id is that task's reminder id. The digest, rollover,
  /// overdue and 7-day notifications are left alone.
  Future<void> cancelAllTaskReminders() =>
      _cancelAllPending('task:', _NotifIds.forReminder);

  /// Cancels every pending notification whose payload is [prefix] and a task's
  /// id, and whose own id is the one [idFor] gives that task.
  Future<void> _cancelAllPending(
    String prefix,
    int Function(String taskId) idFor,
  ) async {
    for (final pending in await _plugin.pendingNotificationRequests()) {
      final payload = pending.payload;
      if (payload == null || !payload.startsWith(prefix)) continue;
      if (pending.id == idFor(payload.substring(prefix.length))) {
        await _plugin.cancel(pending.id);
      }
    }
  }

  // ── Overdue alerts ────────────────────────────────────────────────────────

  /// Schedules [task]'s overdue alert for its due time, in place of the one it
  /// had. Does nothing when [overdueAlertTime] gives no time: a due time that
  /// has passed is not posted late.
  Future<void> scheduleOverdueAlert(Task task) async {
    final fireAt = overdueAlertTime(task, DateTime.now());
    if (fireAt == null) return;

    // One already showing is for an earlier due time.
    await cancelOverdueAlert(task.id);
    await _scheduleExact(
      id:      _NotifIds.forOverdue(task.id),
      title:   'Task overdue',
      body:    task.title,
      at:      fireAt,
      channel: _Channels.overdue,
      payload: 'overdue:${task.id}',
    );
  }

  /// Cancels [taskId]'s overdue alert, pending or already showing.
  Future<void> cancelOverdueAlert(String taskId) async {
    await _plugin.cancel(_NotifIds.forOverdue(taskId));
  }

  /// Cancels every pending overdue alert: the ones whose payload is
  /// "overdue:<id>" and whose id is that task's alert id. One already showing
  /// stays, as does every other notification.
  Future<void> cancelAllOverdueAlerts() =>
      _cancelAllPending('overdue:', _NotifIds.forOverdue);

  // ── 7-day overdue prompt ──────────────────────────────────────────────────

  Future<void> showSevenDayOverdueNotification({
    required String taskId,
    required String taskTitle,
  }) async {
    await _show(
      id:      _NotifIds.forSevenDay(taskId),
      title:   'Still waiting on this one',
      body:    '"$taskTitle" has been overdue for 7 days — tap to action it.',
      channel: _Channels.overdue,
      payload: 'seven_day:$taskId',
    );
  }

  // ── Morning Digest ────────────────────────────────────────────────────────

  Future<void> scheduleMorningDigest({int? hour, int? minute}) async {
    final h = hour   ?? _prefs.getInt(_digestHourKey)   ?? _defaultDigestHour;
    final m = minute ?? _prefs.getInt(_digestMinuteKey) ?? _defaultDigestMinute;

    if (hour   != null) await _prefs.setInt(_digestHourKey,   h);
    if (minute != null) await _prefs.setInt(_digestMinuteKey, m);

    await _plugin.cancel(_NotifIds.morningDigest);
    if (!(_prefs.getBool(_digestEnabledKey) ?? true)) return;

    final now = DateTime.now();
    var trigger = DateTime(now.year, now.month, now.day, h, m);
    if (!trigger.isAfter(now)) trigger = trigger.add(const Duration(days: 1));

    await _scheduleDailyRepeating(
      id:      _NotifIds.morningDigest,
      title:   'Good morning ☀️',
      body:    'Here\'s what\'s on for today',
      at:      trigger,
      channel: _Channels.digest,
      payload: 'digest',
    );
  }

  Future<void> setDigestEnabled(bool enabled) async {
    await _prefs.setBool(_digestEnabledKey, enabled);
    if (enabled) {
      await scheduleMorningDigest();
    } else {
      await _plugin.cancel(_NotifIds.morningDigest);
    }
  }

  // ── Rollover alarm ────────────────────────────────────────────────────────

  /// Schedule the one-shot rollover alarm for a specific DateTime.
  /// Called by RolloverService after each rollover completes.
  Future<void> scheduleRolloverAlarm({required DateTime triggerAt}) async {
    await _plugin.cancel(_NotifIds.rollover);
    await _scheduleExact(
      id:      _NotifIds.rollover,
      title:   'Good morning',
      body:    'Checking on your tasks for today…',
      at:      triggerAt,
      channel: _Channels.rollover,
      payload: 'rollover',
    );
  }

  /// Show the rollover result (called by RolloverService after it runs).
  Future<void> showRolloverNotification({required int overdueCount}) async {
    await _show(
      id:    _NotifIds.rolloverResult,
      title: 'Daily rollover',
      body:  overdueCount == 1
          ? '1 task has rolled over to today'
          : '$overdueCount tasks have rolled over to today',
      channel: _Channels.rollover,
      payload: 'rollover',
    );
  }

  // ── Cancel helpers ────────────────────────────────────────────────────────

  Future<void> cancelAllForTask(String taskId) async {
    await cancelTaskReminders(taskId);
    await cancelOverdueAlert(taskId);
    await _plugin.cancel(_NotifIds.forSevenDay(taskId));
  }

  Future<void> cancelAll() async {
    await _plugin.cancelAll();
  }

  // ── Platform wrappers ─────────────────────────────────────────────────────

  Future<void> _show({
    required int id,
    required String title,
    required String body,
    required AndroidNotificationChannel channel,
    String? payload,
  }) async {
    await _plugin.show(
      id, title, body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          channel.id, channel.name,
          channelDescription: channel.description,
          importance:         channel.importance,
          enableVibration:    channel.enableVibration,
          icon:               '@mipmap/ic_launcher',
        ),
      ),
      payload: payload,
    );
  }

  Future<void> _scheduleExact({
    required int id,
    required String title,
    required String body,
    required DateTime at,
    required AndroidNotificationChannel channel,
    String? payload,
  }) async {
    final tzAt = tz.TZDateTime.from(at, tz.local);
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channel.id, channel.name,
        channelDescription: channel.description,
        importance:         channel.importance,
        enableVibration:    channel.enableVibration,
        icon:               '@mipmap/ic_launcher',
      ),
    );
    try {
      await _plugin.zonedSchedule(
        id, title, body, tzAt, details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: payload,
      );
    } on PlatformException catch (e) {
      if (e.code == 'exact_alarms_not_permitted') {
        // Android 12+ device has not granted SCHEDULE_EXACT_ALARM permission.
        // Fall back to inexact — fires within a few minutes of the scheduled time.
        await _plugin.zonedSchedule(
          id, title, body, tzAt, details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          payload: payload,
        );
      } else {
        rethrow;
      }
    }
  }

  Future<void> _scheduleDailyRepeating({
    required int id,
    required String title,
    required String body,
    required DateTime at,
    required AndroidNotificationChannel channel,
    String? payload,
  }) async {
    final tzAt = tz.TZDateTime.from(at, tz.local);
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channel.id, channel.name,
        channelDescription: channel.description,
        importance:         channel.importance,
        icon:               '@mipmap/ic_launcher',
      ),
    );
    try {
      await _plugin.zonedSchedule(
        id, title, body, tzAt, details,
        matchDateTimeComponents: DateTimeComponents.time,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: payload,
      );
    } on PlatformException catch (e) {
      if (e.code == 'exact_alarms_not_permitted') {
        await _plugin.zonedSchedule(
          id, title, body, tzAt, details,
          matchDateTimeComponents: DateTimeComponents.time,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          payload: payload,
        );
      } else {
        rethrow;
      }
    }
  }

  // ── Notification tap stream ───────────────────────────────────────────────
  //
  // The router can listen to this to deep-link into the right screen.
  // Payload format:
  //   'task:<taskId>'      → open Task Detail
  //   'overdue:<taskId>'   → open Task Detail
  //   'seven_day:<taskId>' → open Task Detail
  //   'digest'             → open Dashboard
  //   'rollover'           → open Dashboard

  static final _tapController = StreamController<String>.broadcast();
  static Stream<String> get onTap => _tapController.stream;

  static void _onTap(NotificationResponse r) {
    _tapController.add(r.payload ?? '');
  }

  @pragma('vm:entry-point')
  static void _onBackgroundTap(NotificationResponse r) {
    _tapController.add(r.payload ?? '');
  }
}

// ── Provider ──────────────────────────────────────────────────────────────────

final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService(prefs: ref.read(sharedPreferencesProvider));
});