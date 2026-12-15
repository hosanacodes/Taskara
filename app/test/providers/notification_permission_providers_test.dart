import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:taskara/providers/notification_permission_providers.dart';
import 'package:taskara/providers/notification_providers.dart';
import 'package:taskara/services/notification_service.dart';
import 'package:taskara/services/reminder_scheduler.dart';

/// A phone with the two settings on or off, and what the user answers.
class _Notifications extends Fake implements NotificationService {
  bool on = true;
  bool exact = true;

  /// What the dialog and the exact-alarm page leave the settings at.
  bool answer = false;
  bool exactAnswer = false;

  bool requestFails = false;

  /// The asks and the pages opened, in order.
  final calls = <String>[];

  @override
  Future<bool> areNotificationsEnabled() async => on;

  @override
  Future<bool> canScheduleExactNotifications() async => exact;

  @override
  Future<bool> requestPermission() async {
    calls.add('ask');
    if (requestFails) throw PlatformException(code: 'in progress');
    return on = answer;
  }

  @override
  Future<bool> requestExactAlarms() async {
    calls.add('exact page');
    return exact = exactAnswer;
  }

  @override
  Future<bool> openNotificationSettings() async {
    calls.add('settings page');
    return true;
  }
}

class _Scheduler extends Fake implements ReminderScheduler {
  int rescheduled = 0;

  @override
  Future<void> rescheduleAll() async => rescheduled++;
}

void main() {
  late _Notifications phone;
  late _Scheduler scheduler;
  late SharedPreferences prefs;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    phone = _Notifications();
    scheduler = _Scheduler();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  /// A fresh run of the app on the same phone.
  ProviderContainer launch() {
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        notificationServiceProvider.overrideWithValue(phone),
        reminderSchedulerProvider.overrideWithValue(scheduler),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  NotificationPermissionNotifier notifier(ProviderContainer container) =>
      container.read(notificationPermissionProvider.notifier);

  NotificationPermissions read(ProviderContainer container) =>
      container.read(notificationPermissionProvider);

  group('asking by itself', () {
    test('happens once, and not again in a later run', () async {
      phone.on = false;
      final first = launch();
      await notifier(first).askOnce();
      await notifier(first).askOnce();
      await notifier(launch()).askOnce();

      expect(phone.calls, ['ask']);
      expect(prefs.getBool('notification_permission_asked'), isTrue);
      expect(read(first).notificationsOn, isFalse);
    });

    test('happens once when called twice together', () async {
      phone.on = false;
      final container = launch();
      await Future.wait([
        notifier(container).askOnce(),
        notifier(container).askOnce(),
      ]);

      expect(phone.calls, ['ask']);
    });

    test('never happens while notifications are on', () async {
      await notifier(launch()).askOnce();

      expect(phone.calls, isEmpty);
      expect(prefs.containsKey('notification_permission_asked'), isFalse);
    });

    test('reschedules everything when the user allows it', () async {
      phone
        ..on = false
        ..answer = true;
      final container = launch();
      await notifier(container).askOnce();

      expect(read(container).notificationsOn, isTrue);
      expect(scheduler.rescheduled, 1);
    });
  });

  group('reading the phone', () {
    test('both already on reschedules nothing', () async {
      final container = launch();
      await notifier(container).refresh();

      expect(read(container), const NotificationPermissions());
      expect(scheduler.rescheduled, 0);
    });

    testWidgets('happens again when the app returns to the foreground',
        (tester) async {
      Future<void> comeBack() async {
        tester.binding
            .handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding
            .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
      }

      final container = launch();
      read(container);
      await tester.pump();
      expect(read(container), const NotificationPermissions());

      // Turned off on the phone: shown, and nothing to reschedule.
      phone
        ..on = false
        ..exact = false;
      await comeBack();
      expect(
        read(container),
        const NotificationPermissions(
          notificationsOn: false,
          exactAlarmsOn: false,
        ),
      );
      expect(scheduler.rescheduled, 0);

      phone.on = true;
      await comeBack();
      expect(read(container).notificationsOn, isTrue);
      expect(scheduler.rescheduled, 1);

      phone.exact = true;
      await comeBack();
      expect(read(container).exactAlarmsOn, isTrue);
      expect(scheduler.rescheduled, 2);

      // Nothing changed since.
      await comeBack();
      expect(scheduler.rescheduled, 2);
    });
  });

  group('the "Notifications are off" row', () {
    test('asks, and opens no page when the user allows it', () async {
      phone
        ..on = false
        ..answer = true;
      final container = launch();
      await notifier(container).refresh();
      await notifier(container).turnOnNotifications();

      expect(phone.calls, ['ask']);
      expect(read(container).notificationsOn, isTrue);
      expect(scheduler.rescheduled, 1);
    });

    test('opens the settings page when they are still off', () async {
      phone.on = false;
      final container = launch();
      await notifier(container).refresh();
      await notifier(container).turnOnNotifications();

      expect(phone.calls, ['ask', 'settings page']);
    });

    test('opens the settings page when asking fails', () async {
      phone
        ..on = false
        ..requestFails = true;
      final container = launch();
      await notifier(container).refresh();
      await notifier(container).turnOnNotifications();

      expect(phone.calls, ['ask', 'settings page']);
    });

    test('takes a second tap only once the first is done', () async {
      phone.on = false;
      final container = launch();
      await notifier(container).refresh();
      await Future.wait([
        notifier(container).turnOnNotifications(),
        notifier(container).turnOnNotifications(),
      ]);
      expect(phone.calls, ['ask', 'settings page']);

      await notifier(container).turnOnNotifications();
      expect(phone.calls, hasLength(4));
    });
  });

  group('the "Reminders may arrive late" row', () {
    test('opens the exact-alarm page and reschedules once allowed', () async {
      phone
        ..exact = false
        ..exactAnswer = true;
      final container = launch();
      await notifier(container).refresh();
      await notifier(container).allowExactAlarms();

      expect(phone.calls, ['exact page']);
      expect(read(container).exactAlarmsOn, isTrue);
      expect(scheduler.rescheduled, 1);
    });

    test('changes nothing when it is not allowed there', () async {
      phone.exact = false;
      final container = launch();
      await notifier(container).refresh();
      await notifier(container).allowExactAlarms();

      expect(phone.calls, ['exact page']);
      expect(read(container).exactAlarmsOn, isFalse);
      expect(scheduler.rescheduled, 0);
    });
  });

  group('the notification service', () {
    const channel = MethodChannel('com.taskara.app/settings');

    void answer(Future<Object?> Function(MethodCall call) handler) {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, handler);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }

    test('reads both as on, and opens nothing, with no plugin', () async {
      final service = NotificationService();

      expect(await service.areNotificationsEnabled(), isTrue);
      expect(await service.canScheduleExactNotifications(), isTrue);
      expect(await service.openNotificationSettings(), isFalse);
    });

    test('opens the settings page through the channel', () async {
      final methods = <String>[];
      answer((call) async {
        methods.add(call.method);
        return true;
      });

      expect(await NotificationService().openNotificationSettings(), isTrue);
      expect(methods, ['openNotificationSettings']);
    });

    test('says no page opened when the channel fails', () async {
      answer((call) async => throw PlatformException(code: 'error'));

      expect(await NotificationService().openNotificationSettings(), isFalse);
    });
  });
}
