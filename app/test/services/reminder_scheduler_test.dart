import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/models/task_form_values.dart';
import 'package:taskara/repositories/task_repository.dart';
import 'package:taskara/services/notification_service.dart';
import 'package:taskara/services/reminder_scheduler.dart';

/// Records what the scheduler asks of the notification service.
class FakeNotifications extends Fake implements NotificationService {
  final calls = <String>[];
  final scheduledTasks = <Task>[];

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
    calls.add('cancelAll');
  }
}

void main() {
  late AppDatabase db;
  late TaskRepository repo;
  late FakeNotifications notifications;
  late ReminderScheduler scheduler;
  String? owner;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = TaskRepository(db);
    notifications = FakeNotifications();
    owner = 'u1';
    scheduler = ReminderScheduler(
      notifications: notifications,
      tasks: repo,
      ownerId: () => owner,
    );
  });

  tearDown(() => db.close());

  Future<Task> make({
    String userId = 'u1',
    int? reminderMins = 15,
    DateTime? date,
  }) {
    return repo.createTaskFromForm(
      userId: userId,
      values: TaskFormValues(
        title: 'A task',
        date: date ?? DateTime(2031, 5, 9),
        startMinutes: 10 * 60,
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
