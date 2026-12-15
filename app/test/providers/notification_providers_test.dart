import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/models/morning_summary.dart';
import 'package:taskara/models/task_form_values.dart';
import 'package:taskara/providers/auth_providers.dart';
import 'package:taskara/providers/notification_providers.dart';
import 'package:taskara/providers/task_providers.dart';
import 'package:taskara/screens/settings/settings_pickers.dart'
    show defaultReminderLabel;
import 'package:taskara/services/notification_service.dart';
import 'package:taskara/services/reminder_scheduler.dart';

/// Records when the summaries are scheduled for.
class _Notifications extends Fake implements NotificationService {
  final mornings = <DateTime>[];

  @override
  Future<void> cancelOldDayStartNotifications() async {}

  @override
  Future<void> cancelPendingMorningSummaries() async => mornings.clear();

  @override
  Future<void> scheduleMorningSummary({
    required DateTime at,
    required MorningSummary summary,
  }) async =>
      mornings.add(at);
}

class _Guest extends AuthNotifier {
  @override
  AuthState build() => const AuthState(status: AuthStatus.guest);
}

void main() {
  late SharedPreferences prefs;

  /// Opens the preferences with [stored] already in them.
  Future<void> store(Map<String, Object> stored) async {
    SharedPreferences.setMockInitialValues(stored);
    prefs = await SharedPreferences.getInstance();
  }

  /// A fresh app run over the same stored values.
  ProviderContainer launch() {
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    return container;
  }

  NotificationPreferences read(ProviderContainer container) =>
      container.read(notificationPreferencesProvider);

  NotificationPreferencesNotifier notifier(ProviderContainer container) =>
      container.read(notificationPreferencesProvider.notifier);

  group('start of my day', () {
    test('is 07:00 on a fresh install, and nothing is stored for it', () async {
      await store({});
      final loaded = read(launch());

      expect(loaded.wakeUpHour, 7);
      expect(loaded.wakeUpMinute, 0);
      expect(prefs.containsKey('wake_up_hour'), isFalse);
      expect(prefs.containsKey('wake_up_minute'), isFalse);
    });

    test('copies the old wake-up keys across once', () async {
      await store({'wakeup_hour': 8, 'wakeup_minute': 30});
      final loaded = read(launch());

      expect(loaded.wakeUpHour, 8);
      expect(loaded.wakeUpMinute, 30);
      // Now stored under the new keys.
      expect(prefs.getInt('wake_up_hour'), 8);
      expect(prefs.getInt('wake_up_minute'), 30);
      // The old keys are left as they were.
      expect(prefs.getInt('wakeup_hour'), 8);
      expect(prefs.getInt('wakeup_minute'), 30);

      // Once: a later change to the old keys is not copied again.
      await prefs.setInt('wakeup_hour', 11);
      await prefs.setInt('wakeup_minute', 45);
      final again = read(launch());
      expect(again.wakeUpHour, 8);
      expect(again.wakeUpMinute, 30);
      expect(prefs.getInt('wake_up_hour'), 8);
    });

    test('does not copy when the new keys are stored', () async {
      await store({
        'wakeup_hour': 8,
        'wakeup_minute': 30,
        'wake_up_hour': 6,
        'wake_up_minute': 15,
      });
      final loaded = read(launch());

      expect(loaded.wakeUpHour, 6);
      expect(loaded.wakeUpMinute, 15);
      expect(prefs.getInt('wake_up_hour'), 6);
      expect(prefs.getInt('wake_up_minute'), 15);
    });

    test('saving writes wake_up_hour and wake_up_minute only', () async {
      await store({});
      final container = launch();
      await notifier(container).setWakeUpTime(9, 45);

      expect(read(container).wakeUpHour, 9);
      expect(read(container).wakeUpMinute, 45);
      expect(prefs.getInt('wake_up_hour'), 9);
      expect(prefs.getInt('wake_up_minute'), 45);
      expect(prefs.containsKey('wakeup_hour'), isFalse);
      expect(prefs.containsKey('wakeup_minute'), isFalse);

      // The next run reads it back.
      final next = read(launch());
      expect(next.wakeUpHour, 9);
      expect(next.wakeUpMinute, 45);
    });

    test('is the time the morning summaries arrive, while they are on',
        () async {
      await store({});
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final notifications = _Notifications();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
          notificationServiceProvider.overrideWithValue(notifications),
          authProvider.overrideWith(_Guest.new),
        ],
      );
      addTearDown(container.dispose);
      await container.read(taskRepositoryProvider).createTaskFromForm(
            userId: 'guest',
            values: TaskFormValues(title: 'Late', date: DateTime(2020, 5, 9)),
          );
      final summaries = container.read(morningSummarySchedulerProvider);

      await notifier(container).setWakeUpTime(8, 15);
      await summaries.reschedule();
      expect(notifications.mornings, hasLength(7));
      expect(
        notifications.mornings.every((m) => m.hour == 8 && m.minute == 15),
        isTrue,
      );

      await notifier(container).setDigestEnabled(false);
      await summaries.reschedule();
      expect(notifications.mornings, isEmpty);
    });
  });

  group('default reminder', () {
    test('is 1 hour on a fresh install', () async {
      await store({});
      expect(read(launch()).defaultReminderMins, 60);
      expect(defaultReminderLabel(60), '1 hour before');
    });

    test('None is stored as 0 under default_reminder_mins', () async {
      await store({});
      final container = launch();
      await notifier(container).setDefaultReminderMins(0);

      expect(read(container).defaultReminderMins, 0);
      expect(prefs.getInt('default_reminder_mins'), 0);
      // A stored 0 is kept: it does not fall back to the 60 of a new install.
      expect(read(launch()).defaultReminderMins, 0);
    });

    test('is named None for 0 and by its lead otherwise', () {
      expect(defaultReminderLabel(0), 'None');
      expect(defaultReminderLabel(15), '15 min before');
      expect(defaultReminderLabel(30), '30 min before');
      expect(defaultReminderLabel(60), '1 hour before');
      expect(defaultReminderLabel(120), '2 hours before');
      expect(defaultReminderLabel(1440), '1 day before');
    });

    test('a later choice replaces None', () async {
      await store({'default_reminder_mins': 0});
      final container = launch();
      expect(read(container).defaultReminderMins, 0);

      await notifier(container).setDefaultReminderMins(120);
      expect(prefs.getInt('default_reminder_mins'), 120);
      expect(read(launch()).defaultReminderMins, 120);
    });
  });
}
