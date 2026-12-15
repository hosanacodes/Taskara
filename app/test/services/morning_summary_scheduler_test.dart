import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/models/morning_summary.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/models/task_form_values.dart';
import 'package:taskara/providers/notification_providers.dart';
import 'package:taskara/repositories/task_repository.dart';
import 'package:taskara/services/morning_summary_scheduler.dart';
import 'package:taskara/services/notification_service.dart';

/// Records what the scheduler asks of the notification service.
class FakeNotifications extends Fake implements NotificationService {
  /// The cancels, and a 'schedule' for each summary, in order.
  final calls = <String>[];
  final scheduled = <DateTime, MorningSummary>{};

  /// A morning whose summary fails to schedule.
  DateTime? failFor;

  bool cancelOldFails = false;

  /// How long cancelling takes, to give another call the chance to get in
  /// between.
  Duration cancelTakes = Duration.zero;

  @override
  Future<void> cancelOldDayStartNotifications() async {
    if (cancelOldFails) throw StateError('no plugin');
    calls.add('cancelOld');
  }

  @override
  Future<void> cancelPendingMorningSummaries() async {
    await Future<void>.delayed(cancelTakes);
    calls.add('cancel');
  }

  @override
  Future<void> scheduleMorningSummary({
    required DateTime at,
    required MorningSummary summary,
  }) async {
    if (at == failFor) throw StateError('no alarm');
    calls.add('schedule');
    scheduled[at] = summary;
  }
}

void main() {
  late AppDatabase db;
  late TaskRepository repo;
  late FakeNotifications notifications;
  late MorningSummaryScheduler scheduler;
  late NotificationPreferences preferences;
  late DateTime now;
  String? owner;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = TaskRepository(db);
    notifications = FakeNotifications();
    preferences = const NotificationPreferences(wakeUpHour: 6, wakeUpMinute: 30);
    now = DateTime(2031, 5, 9, 12);
    owner = 'u1';
    scheduler = MorningSummaryScheduler(
      notifications: notifications,
      tasks: repo,
      preferences: () => preferences,
      ownerId: () => owner,
      now: () => now,
    );
  });

  tearDown(() => db.close());

  Future<Task> make(DateTime date, {String userId = 'u1', int? startMinutes}) {
    return repo.createTaskFromForm(
      userId: userId,
      values: TaskFormValues(
        title: 'A task',
        date: date,
        startMinutes: startMinutes,
      ),
    );
  }

  DateTime morning(int day) => DateTime(2031, 5, day, 6, 30);

  test('schedules the next 7 mornings at the start of the day', () async {
    await make(DateTime(2031, 5, 1));

    await scheduler.reschedule();

    expect(notifications.calls.take(2), ['cancelOld', 'cancel']);
    expect(notifications.scheduled.keys,
        [for (var day = 10; day <= 16; day++) morning(day)]);
  });

  test('starts with today while its start of the day is ahead', () async {
    await make(DateTime(2031, 5, 1));
    now = DateTime(2031, 5, 9, 6, 29);

    await scheduler.reschedule();

    expect(notifications.scheduled.keys,
        [for (var day = 9; day <= 15; day++) morning(day)]);
  });

  test('starts tomorrow at the very start of the day', () async {
    await make(DateTime(2031, 5, 1));
    now = morning(9);

    await scheduler.reschedule();

    expect(notifications.scheduled.keys.first, morning(10));
    expect(notifications.scheduled, hasLength(7));
  });

  test('works each morning out for itself', () async {
    await make(DateTime(2031, 5, 12), startMinutes: 9 * 60);

    await scheduler.reschedule();

    // Nothing on the 10th and 11th, due on the 12th, overdue after it.
    expect(notifications.scheduled.keys,
        [for (var day = 12; day <= 16; day++) morning(day)]);
    expect(notifications.scheduled[morning(12)]!.countsLine, '1 task today');
    expect(notifications.scheduled[morning(13)]!.countsLine, '1 task overdue');
  });

  test('leaves out done, deleted and other owners\' tasks', () async {
    final done = await make(DateTime(2031, 5, 1));
    await repo.updateStatus(done.id, 'done');
    final deleted = await make(DateTime(2031, 5, 1));
    await repo.deleteTask(deleted.id);
    await make(DateTime(2031, 5, 1), userId: 'someone-else');

    await scheduler.reschedule();

    expect(notifications.calls, ['cancelOld', 'cancel']);
  });

  test('only cancels while the summary is switched off', () async {
    await make(DateTime(2031, 5, 1));
    preferences = preferences.copyWith(digestEnabled: false);

    await scheduler.reschedule();

    expect(notifications.calls, ['cancelOld', 'cancel']);
  });

  test('does nothing while the owner is not known', () async {
    await make(DateTime(2031, 5, 1));
    owner = null;

    await scheduler.reschedule();

    expect(notifications.calls, isEmpty);
  });

  test('a guest\'s tasks are summed up for the guest', () async {
    await make(DateTime(2031, 5, 1), userId: 'guest');
    await make(DateTime(2031, 5, 1));
    await make(DateTime(2031, 5, 1));
    owner = 'guest';

    await scheduler.reschedule();

    expect(notifications.scheduled, hasLength(7));
    expect(notifications.scheduled[morning(10)]!.overdueCount, 1);
  });

  test('cancel cancels the pending ones, with or without an owner', () async {
    owner = null;

    await scheduler.cancel();

    expect(notifications.calls, ['cancel']);
  });

  test('a failure is caught and does not stop the rest', () async {
    await make(DateTime(2031, 5, 1));
    notifications
      ..cancelOldFails = true
      ..failFor = morning(11);

    await expectLater(scheduler.reschedule(), completes);

    expect(notifications.scheduled, hasLength(6));
    expect(notifications.scheduled.keys, isNot(contains(morning(11))));
  });

  test('calls run one after another, never mixed', () async {
    await make(DateTime(2031, 5, 1));
    notifications.cancelTakes = const Duration(milliseconds: 20);

    await Future.wait([scheduler.reschedule(), scheduler.cancel()]);

    expect(notifications.calls,
        ['cancelOld', 'cancel', for (var i = 0; i < 7; i++) 'schedule', 'cancel']);
  });

  group('notification ids', () {
    int idOf(int day) =>
        NotificationService.morningSummaryId(DateTime(2026, 1, 1 + day, 7));

    test('run from 11 to 24, counted from 1 January 2026', () {
      expect([for (var day = 0; day < 15; day++) idOf(day)],
          [for (var id = 11; id <= 24; id++) id, 11]);
    });

    test('of any 8 mornings in a row are all different', () {
      // Over two years, so across every month end, a year end and a leap day.
      for (var start = 0; start < 900; start++) {
        final ids = {for (var i = 0; i < 8; i++) idOf(start + i)};
        expect(ids, hasLength(8), reason: 'from day $start');
        expect(ids.every((id) => id >= 11 && id <= 24), isTrue);
      }
    });
  });
}
