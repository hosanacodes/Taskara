import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz_data;

import '../models/morning_summary.dart';
import '../models/task.dart';
import '../models/task_reminder.dart';
import '../theme/taskara_tokens.dart';

// ── Notification ID ranges ────────────────────────────────────────────────────
//   0 to 2         — used by earlier builds, cancelled only
//   11 to 24       — morning summaries (a 14-day cycle of the date)
//   1_000_000+     — task reminders   (derived from task UUID)
//   2_000_000+     — overdue alerts
//   3_000_000+     — 7-day prompts of earlier builds, cancelled only

abstract class _NotifIds {
  /// The morning digest, the day-start alarm and the rollover result of earlier
  /// builds. Nothing is posted under them now.
  static const oldDayStart = [0, 1, 2];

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
}

// ── NotificationService ───────────────────────────────────────────────────────

class NotificationService {
  /// The white outline every notification shows in the status bar.
  ///
  /// Earlier builds used @mipmap/ic_notification. Those files stay: a
  /// notification scheduled by one carries that name until the app is opened.
  static const _smallIcon = '@drawable/ic_notification';

  final _plugin = FlutterLocalNotificationsPlugin();
  bool  _initialised = false;

  // ── Initialisation ────────────────────────────────────────────────────────

  Future<void> initialise() async {
    if (_initialised) return;
    tz_data.initializeTimeZones();

    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings(_smallIcon),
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

  /// Whether the phone shows the app's notifications. Read only, and true when
  /// it cannot be read.
  Future<bool> areNotificationsEnabled() =>
      _readState((android) => android.areNotificationsEnabled());

  /// Whether the phone lets the app set exact alarms. Read only, and true when
  /// it cannot be read.
  Future<bool> canScheduleExactNotifications() =>
      _readState((android) => android.canScheduleExactNotifications());

  Future<bool> _readState(
    Future<bool?> Function(AndroidFlutterLocalNotificationsPlugin android) read,
  ) async {
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (android == null) return true;
      return await read(android) ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Opens the phone's exact-alarm page for the app, if it is not allowed yet.
  /// Returns whether it is allowed once the user is back, as far as is known.
  Future<bool> requestExactAlarms() =>
      _readState((android) => android.requestExactAlarmsPermission());

  static const _settingsChannel = MethodChannel('com.taskara.app/settings');

  /// Opens the phone's notification settings for the app. Returns whether a
  /// page was opened.
  Future<bool> openNotificationSettings() async {
    try {
      return await _settingsChannel
              .invokeMethod<bool>('openNotificationSettings') ??
          false;
    } catch (_) {
      return false;
    }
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
  /// "task:<id>" and whose id is that task's reminder id. The morning summaries
  /// and overdue alerts are left alone.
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

  // ── Morning summary ───────────────────────────────────────────────────────

  static const _summaryPayload = 'digest';

  /// The notification id of the summary for [morning]: 11 to 24, by the whole
  /// calendar days since 1 January 2026.
  ///
  /// Cancelling an id also removes the notification showing under it, so this
  /// morning's summary must not share its id with any of the next seven.
  static int morningSummaryId(DateTime morning) {
    final day = morning.toLocal();
    // Counted on UTC dates, so a 23 or 25 hour day still counts as one day.
    final days = DateTime.utc(day.year, day.month, day.day)
        .difference(DateTime.utc(2026, 1, 1))
        .inDays;
    return 11 + days % 14;
  }

  /// Schedules [summary] for the moment [at], in place of one already pending
  /// for that morning.
  Future<void> scheduleMorningSummary({
    required DateTime at,
    required MorningSummary summary,
  }) async {
    final weekLine = summary.weekLine;
    final body = weekLine == null
        ? summary.countsLine
        : '${summary.countsLine}\n$weekLine';
    await _scheduleExact(
      id:      morningSummaryId(at),
      title:   'Good morning',
      body:    body,
      at:      at,
      channel: _Channels.digest,
      payload: _summaryPayload,
      style:   BigTextStyleInformation(body),
    );
  }

  /// Cancels every pending morning summary. One already showing stays.
  Future<void> cancelPendingMorningSummaries() async {
    for (final pending in await _plugin.pendingNotificationRequests()) {
      if (pending.payload == _summaryPayload) await _plugin.cancel(pending.id);
    }
  }

  /// Cancels what earlier builds may have left pending or showing.
  Future<void> cancelOldDayStartNotifications() =>
      Future.wait(_NotifIds.oldDayStart.map(_plugin.cancel));

  // ── Showing notifications ─────────────────────────────────────────────────

  static final String reminderChannelId = _Channels.reminders.id;
  static final String overdueChannelId = _Channels.overdue.id;

  /// The notification id of task [taskId]'s reminder.
  static int reminderId(String taskId) => _NotifIds.forReminder(taskId);

  /// The notification id of task [taskId]'s overdue alert.
  static int overdueAlertId(String taskId) => _NotifIds.forOverdue(taskId);

  /// The app's notifications that are on screen now, by id and channel. The
  /// plugin gives no payload for them on Android, and no channel below Android
  /// 8. Empty when they cannot be read.
  Future<List<({int id, String? channelId})>> showingNotifications() async {
    try {
      return [
        for (final showing in await _plugin.getActiveNotifications())
          if (showing.id case final id?) (id: id, channelId: showing.channelId),
      ];
    } catch (_) {
      return const [];
    }
  }

  // ── Cancel helpers ────────────────────────────────────────────────────────

  /// Cancels the notification with [id], pending or showing.
  Future<void> cancel(int id) => _plugin.cancel(id);

  Future<void> cancelAllForTask(String taskId) async {
    await cancelTaskReminders(taskId);
    await cancelOverdueAlert(taskId);
    await _plugin.cancel(_NotifIds.forSevenDay(taskId));
  }

  /// Cancels every notification of the app, pending and showing.
  Future<void> cancelAll() async {
    await _plugin.cancelAll();
  }

  // ── Platform wrappers ─────────────────────────────────────────────────────

  Future<void> _scheduleExact({
    required int id,
    required String title,
    required String body,
    required DateTime at,
    required AndroidNotificationChannel channel,
    String? payload,
    StyleInformation? style,
  }) async {
    final tzAt = tz.TZDateTime.from(at, tz.local);
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channel.id, channel.name,
        channelDescription: channel.description,
        importance:         channel.importance,
        enableVibration:    channel.enableVibration,
        icon:               _smallIcon,
        color:              TaskaraTokens.light.indt,
        styleInformation:   style,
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

  // ── Notification tap stream ───────────────────────────────────────────────
  //
  // main.dart listens to this to open the right screen.
  // Payload format:
  //   'task:<taskId>'      → open Task Detail
  //   'overdue:<taskId>'   → open Task Detail
  //   'digest'             → open Dashboard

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
  return NotificationService();
});