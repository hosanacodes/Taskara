import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/notification_service.dart' show notificationServiceProvider;
import '../services/reminder_scheduler.dart' show reminderSchedulerProvider;
import 'notification_providers.dart' show sharedPreferencesProvider;

/// Set once the app has asked for the notification permission by itself.
const _kAsked = 'notification_permission_asked';

/// What the phone allows. Both count as on until they have been read.
class NotificationPermissions {
  const NotificationPermissions({
    this.notificationsOn = true,
    this.exactAlarmsOn = true,
  });

  final bool notificationsOn;
  final bool exactAlarmsOn;

  @override
  bool operator ==(Object other) =>
      other is NotificationPermissions &&
      other.notificationsOn == notificationsOn &&
      other.exactAlarmsOn == exactAlarmsOn;

  @override
  int get hashCode => Object.hash(notificationsOn, exactAlarmsOn);
}

/// Whether the phone lets notifications through and lets them be on time, read
/// at start and each time the app returns to the foreground.
class NotificationPermissionNotifier extends Notifier<NotificationPermissions> {
  Future<void> _tail = Future<void>.value();

  /// True while a tapped row asks, so a second tap does not ask over it.
  bool _asking = false;

  @override
  NotificationPermissions build() {
    final lifecycle =
        AppLifecycleListener(onResume: () => unawaited(refresh()));
    ref.onDispose(lifecycle.dispose);
    unawaited(refresh());
    return const NotificationPermissions();
  }

  /// Reads both again. When either has been turned on, everything is scheduled
  /// again. Reads run one after another, so an older one never overwrites a
  /// newer one.
  Future<void> refresh() => _tail = _tail.then((_) => _read());

  Future<void> _read() async {
    if (!ref.mounted) return;
    final service = ref.read(notificationServiceProvider);
    final next = NotificationPermissions(
      notificationsOn: await service.areNotificationsEnabled(),
      exactAlarmsOn: await service.canScheduleExactNotifications(),
    );
    if (!ref.mounted) return;

    final before = state;
    state = next;
    if ((!before.notificationsOn && next.notificationsOn) ||
        (!before.exactAlarmsOn && next.exactAlarmsOn)) {
      unawaited(ref.read(reminderSchedulerProvider).rescheduleAll());
    }
  }

  /// Asks for the notification permission if it is off and the app has never
  /// asked by itself on this phone.
  Future<void> askOnce() async {
    await refresh();
    if (!ref.mounted || state.notificationsOn) return;
    final prefs = ref.read(sharedPreferencesProvider);
    if (prefs.getBool(_kAsked) ?? false) return;
    // Stored first: an app closed over the dialog does not ask again.
    await prefs.setBool(_kAsked, true);
    if (!ref.mounted) return;
    await _requestNotifications();
  }

  /// The "Notifications are off" row: asks, and if they are still off opens the
  /// phone's notification settings for the app.
  Future<void> turnOnNotifications() => _once(() async {
        await _requestNotifications();
        if (!ref.mounted || state.notificationsOn) return;
        await ref.read(notificationServiceProvider).openNotificationSettings();
      });

  /// The "Reminders may arrive late" row: opens the phone's exact-alarm page.
  Future<void> allowExactAlarms() => _once(() async {
        await ref.read(notificationServiceProvider).requestExactAlarms();
        await refresh();
      });

  Future<void> _requestNotifications() async {
    try {
      await ref.read(notificationServiceProvider).requestPermission();
    } catch (_) {
      // Not asked; what is read next says where things stand.
    }
    await refresh();
  }

  Future<void> _once(Future<void> Function() ask) async {
    if (_asking) return;
    _asking = true;
    try {
      await ask();
    } finally {
      _asking = false;
    }
  }
}

final notificationPermissionProvider =
    NotifierProvider<NotificationPermissionNotifier, NotificationPermissions>(
  NotificationPermissionNotifier.new,
);
