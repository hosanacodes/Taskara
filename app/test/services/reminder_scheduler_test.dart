import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/models/task_form_values.dart';
import 'package:taskara/repositories/task_repository.dart';
import 'package:taskara/services/morning_summary_scheduler.dart';
import 'package:taskara/services/notification_service.dart';
import 'package:taskara/services/reminder_scheduler.dart';

/// Records what the scheduler asks of the notification service.
class FakeNotifications extends Fake implements NotificationService {
  /// The calls for reminders.
  final calls = <String>[];
  final scheduledTasks = <Task>[];

  /// The calls for overdue alerts, kept apart from those for reminders.
  final alertCalls = <String>[];

  /// A task id whose alert fails to schedule.
  String? alertFailFor;

  /// Whether cancelling every reminder fails.
  bool cancelAllFails = false;

  /// A task id that fails to schedule.
  String? failFor;

  /// How long cancelling every reminder takes, to give another call the chance
  /// to get in between.
  Duration cancelAllTakes = Duration.zero;

  @override
  Future<void> scheduleTaskReminder(Task task) async {
    if (task.id == failFor) throw StateError('no alarm');
    calls.add('schedule:${task.id}');
    scheduledTasks.add(task);
  }

  @override
  Future<void> cancelTaskReminders(String taskId) async {
    calls.add('cancel:$taskId');
  }

  @override
  Future<void> cancelAllTaskReminders() async {
    await Future<void>.delayed(cancelAllTakes);
    if (cancelAllFails) throw StateError('no plugin');
    calls.add('cancelAll');
  }

  @override
  Future<void> scheduleOverdueAlert(Task task) async {
    if (task.id == alertFailFor) throw StateError('no alarm');
    alertCalls.add('schedule:${task.id}');
  }

  @override
  Future<void> cancelOverdueAlert(String taskId) async {
    alertCalls.add('cancel:$taskId');
  }

  @override
  Future<void> cancelAllOverdueAlerts() async => alertCalls.add('cancelAll');
}

/// Counts what the reminder scheduler asks of the morning summaries, and how many
/// alert calls had been made by then.
class FakeSummaries extends Fake implements MorningSummaryScheduler {
  FakeSummaries(this.notifications);

  final FakeNotifications notifications;
  final calls = <String>[];
  final alertCallsBefore = <int>[];

  @override
  Future<void> reschedule() async => _log('reschedule');

  @override
  Future<void> cancel() async => _log('cancel');

  void _log(String call) {
    calls.add(call);
    alertCallsBefore.add(notifications.alertCalls.length);
  }
}

void main() {
  late AppDatabase db;
  late TaskRepository repo;
  late FakeNotifications notifications;
  late FakeSummaries summaries;
  late ReminderScheduler scheduler;
  String? owner;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = TaskRepository(db);
    notifications = FakeNotifications();
    summaries = FakeSummaries(notifications);
    owner = 'u1';
    scheduler = ReminderScheduler(
      notifications: notifications,
      tasks: repo,
      summaries: summaries,
      ownerId: () => owner,
    );
  });

  tearDown(() => db.close());

  Future<Task> make({
    String userId = 'u1',
    int? reminderMins = 15,
    DateTime? date,
    int? startMinutes = 10 * 60,
  }) {
    return repo.createTaskFromForm(
      userId: userId,
      values: TaskFormValues(
        title: 'A task',
        date: date ?? DateTime(2031, 5, 9),
        startMinutes: startMinutes,
        reminderMins: reminderMins,
      ),
    );
  }

  group('rescheduleTask', () {
    test('hands the stored task to the notification service', () async {
      final task = await make();

      await scheduler.rescheduleTask(task.id);

      expect(notifications.calls, ['schedule:${task.id}']);
      expect(notifications.scheduledTasks.single.reminderMins, 15);
    });

    test('reads the task fresh, so a change made since is what it sees',
        () async {
      final task = await make();
      await repo.updateTaskFromForm(
        taskId: task.id,
        values: TaskFormValues(
          title: 'A task',
          date: DateTime(2031, 5, 9),
          startMinutes: 11 * 60,
          reminderMins: 60,
        ),
      );

      await scheduler.rescheduleTask(task.id);

      expect(notifications.scheduledTasks.single.reminderMins, 60);
    });

    test('hands a deleted task over too, so it is cancelled there', () async {
      final task = await make();
      await repo.deleteTask(task.id);

      await scheduler.rescheduleTask(task.id);

      expect(notifications.calls, ['schedule:${task.id}']);
      expect(notifications.scheduledTasks.single.deletedAt, isNotNull);
    });

    test('cancels the reminder of a task that no longer exists', () async {
      await scheduler.rescheduleTask('gone');

      expect(notifications.calls, ['cancel:gone']);
    });

    test('catches a failure instead of throwing it', () async {
      final task = await make();
      notifications.failFor = task.id;

      await expectLater(scheduler.rescheduleTask(task.id), completes);
      expect(notifications.calls, isEmpty);
    });
  });

  group('rescheduleAll', () {
    test('cancels every reminder, then schedules the pending ones with one',
        () async {
      final withReminder = await make();
      await make(reminderMins: null);

      await scheduler.rescheduleAll();

      expect(notifications.calls, ['cancelAll', 'schedule:${withReminder.id}']);
    });

    test('leaves out done, deleted and other owners\' tasks', () async {
      final kept = await make();
      final done = await make();
      await repo.updateStatus(done.id, 'done');
      final ongoing = await make();
      await repo.updateStatus(ongoing.id, 'ongoing');
      final deleted = await make();
      await repo.deleteTask(deleted.id);
      await make(userId: 'someone-else');

      await scheduler.rescheduleAll();

      expect(notifications.calls, ['cancelAll', 'schedule:${kept.id}']);
    });

    test('leaves out a task with a reminder but no date', () async {
      final undated = await repo.createTaskFromForm(
        userId: 'u1',
        values: const TaskFormValues(title: 'No day', reminderMins: 15),
      );
      final dated = await make();

      await scheduler.rescheduleAll();

      expect(notifications.calls, ['cancelAll', 'schedule:${dated.id}']);
      expect(notifications.calls, isNot(contains('schedule:${undated.id}')));
    });

    test('does nothing while the owner is not known', () async {
      await make();
      owner = null;

      await scheduler.rescheduleAll();

      expect(notifications.calls, isEmpty);
    });

    test('a guest\'s tasks are scheduled for the guest', () async {
      final guestTask = await make(userId: 'guest');
      await make();
      owner = 'guest';

      await scheduler.rescheduleAll();

      expect(notifications.calls, ['cancelAll', 'schedule:${guestTask.id}']);
    });

    test('one task that fails does not stop the others', () async {
      final first = await make();
      final second = await make();
      notifications.failFor = first.id;

      await expectLater(scheduler.rescheduleAll(), completes);

      expect(notifications.calls,
          ['cancelAll', 'schedule:${second.id}']);
    });
  });

  group('cancelAll', () {
    test('cancels every task reminder', () async {
      await scheduler.cancelAll();

      expect(notifications.calls, ['cancelAll']);
    });
  });

  group('overdue alerts', () {
    final past = DateTime(2020, 5, 9);

    test('rescheduleTask schedules one for a task due ahead, reminder or not',
        () async {
      final task = await make(reminderMins: null);

      await scheduler.rescheduleTask(task.id);

      expect(notifications.alertCalls, ['schedule:${task.id}']);
    });

    test('rescheduleTask schedules one for an ongoing task', () async {
      final task = await make();
      await repo.updateStatus(task.id, 'ongoing');

      await scheduler.rescheduleTask(task.id);

      expect(notifications.alertCalls, ['schedule:${task.id}']);
    });

    test('rescheduleTask cancels the one of a task that does not qualify',
        () async {
      final overdue = await make(date: past);
      final allDay = await make(startMinutes: null);
      final done = await make();
      await repo.updateStatus(done.id, 'done');
      final deleted = await make();
      await repo.deleteTask(deleted.id);

      for (final task in [overdue, allDay, done, deleted]) {
        notifications.alertCalls.clear();
        await scheduler.rescheduleTask(task.id);
        expect(notifications.alertCalls, ['cancel:${task.id}']);
      }
    });

    test('rescheduleTask cancels the one of a task that no longer exists',
        () async {
      await scheduler.rescheduleTask('gone');

      expect(notifications.calls, ['cancel:gone']);
      expect(notifications.alertCalls, ['cancel:gone']);
    });

    test('a reminder that fails does not stop the alert', () async {
      final task = await make();
      notifications.failFor = task.id;

      await scheduler.rescheduleTask(task.id);

      expect(notifications.alertCalls, ['schedule:${task.id}']);
    });

    test('rescheduleAll cancels them, then schedules those that qualify',
        () async {
      final pending = await make(reminderMins: null);
      final ongoing = await make();
      await repo.updateStatus(ongoing.id, 'ongoing');
      await make(date: past);
      await make(startMinutes: null);
      await repo.createTaskFromForm(
        userId: 'u1',
        values: const TaskFormValues(title: 'No day'),
      );
      final done = await make();
      await repo.updateStatus(done.id, 'done');
      final deleted = await make();
      await repo.deleteTask(deleted.id);
      await make(userId: 'someone-else');

      await scheduler.rescheduleAll();

      expect(notifications.alertCalls.first, 'cancelAll');
      expect(
        notifications.alertCalls.skip(1),
        unorderedEquals(['schedule:${pending.id}', 'schedule:${ongoing.id}']),
      );
    });

    test('rescheduleAll does nothing while the owner is not known', () async {
      await make();
      owner = null;

      await scheduler.rescheduleAll();

      expect(notifications.alertCalls, isEmpty);
    });

    test('rescheduleAll schedules a guest\'s for the guest', () async {
      final guestTask = await make(userId: 'guest');
      await make();
      owner = 'guest';

      await scheduler.rescheduleAll();

      expect(
          notifications.alertCalls, ['cancelAll', 'schedule:${guestTask.id}']);
    });

    test('one alert that fails does not stop the others', () async {
      final first = await make();
      final second = await make();
      notifications.alertFailFor = first.id;

      await expectLater(scheduler.rescheduleAll(), completes);

      expect(notifications.alertCalls, ['cancelAll', 'schedule:${second.id}']);
    });

    test('cancelAll cancels them, even when the reminders fail', () async {
      notifications.cancelAllFails = true;

      await expectLater(scheduler.cancelAll(), completes);

      expect(notifications.alertCalls, ['cancelAll']);
    });

    test('cancelOverdueAlert cancels one and leaves the reminder', () async {
      await scheduler.cancelOverdueAlert('t1');

      expect(notifications.alertCalls, ['cancel:t1']);
      expect(notifications.calls, isEmpty);
    });
  });

  group('morning summaries', () {
    test('are worked out again after rescheduleTask', () async {
      final task = await make();

      await scheduler.rescheduleTask(task.id);

      expect(summaries.calls, ['reschedule']);
      expect(summaries.alertCallsBefore, [1]);
    });

    test('are worked out again after rescheduleAll', () async {
      await make();

      await scheduler.rescheduleAll();

      expect(summaries.calls, ['reschedule']);
      expect(summaries.alertCallsBefore, [2]);
    });

    test('are worked out again when the reminders fail', () async {
      notifications.cancelAllFails = true;

      await scheduler.rescheduleAll();

      expect(summaries.calls, ['reschedule']);
    });

    test('are cancelled by cancelAll', () async {
      await scheduler.cancelAll();

      expect(summaries.calls, ['cancel']);
    });

    test('are left alone by cancelOverdueAlert', () async {
      await scheduler.cancelOverdueAlert('t1');

      expect(summaries.calls, isEmpty);
    });

    test('a sign-out after a change ends with the cancel', () async {
      final task = await make();

      await Future.wait(
          [scheduler.rescheduleTask(task.id), scheduler.cancelAll()]);

      expect(summaries.calls, ['reschedule', 'cancel']);
    });
  });

  test('calls run one after another, never mixed', () async {
    final task = await make();
    notifications.cancelAllTakes = const Duration(milliseconds: 30);

    final all = scheduler.rescheduleAll();
    final one = scheduler.rescheduleTask(task.id);
    await Future.wait([all, one]);

    expect(notifications.calls, [
      'cancelAll',
      'schedule:${task.id}',
      'schedule:${task.id}',
    ]);
  });
}
