import 'package:flutter_test/flutter_test.dart';
import 'package:taskara/models/dashboard_data.dart';
import 'package:taskara/models/task.dart';

/// Monday 15 June 2026, 14:30 local.
final now = DateTime(2026, 6, 15, 14, 30);

/// Local time [days] from today; midnight (all-day) unless a time is given.
DateTime day(int days, [int hour = 0, int minute = 0]) =>
    DateTime(now.year, now.month, now.day + days, hour, minute);

Task task(
  String id, {
  String status = 'pending',
  String priority = 'medium',
  DateTime? dueAt,
  DateTime? completedAt,
  bool isRecurring = false,
  String? recurrenceId,
  DateTime? deletedAt,
  String kind = 'task',
  DateTime? endAt,
  bool eventAllDay = false,
}) {
  return Task(
    id: id,
    userId: 'user',
    title: id,
    status: status,
    priority: priority,
    kind: kind,
    dueAt: dueAt,
    endAt: endAt,
    eventAllDay: eventAllDay,
    completedAt: completedAt,
    isRecurring: isRecurring,
    recurrenceId: recurrenceId,
    deletedAt: deletedAt,
    createdAt: day(-30),
    updatedAt: day(-30),
  );
}

DashboardData build(List<Task> tasks, {DateTime? at, bool hasAnyTask = true}) =>
    buildDashboardData(tasks, at ?? now, hasAnyTask);

List<String> ids(Iterable<Task> tasks) => tasks.map((t) => t.id).toList();

List<String> overdueIds(DashboardData data) =>
    ids(data.overdue.map((o) => o.task));

void main() {
  group('R1 all-day and overdue', () {
    test('only exactly local 00:00 is all-day', () {
      expect(task('a', dueAt: day(0)).isAllDay, isTrue);
      expect(task('b', dueAt: day(0).toUtc()).isAllDay, isTrue);
      expect(task('c', dueAt: day(0, 0, 1)).isAllDay, isFalse);
      expect(
        task('d', dueAt: day(0).add(const Duration(seconds: 1))).isAllDay,
        isFalse,
      );
      expect(task('e').isAllDay, isFalse);
    });

    test('all-day task due today is in Today and not Overdue', () {
      final data = build([task('a', dueAt: day(0))]);

      expect(ids(data.today), ['a']);
      expect(data.overdue, isEmpty);
    });

    test('all-day task stays in Today until its day ends', () {
      final tasks = [task('a', dueAt: day(0))];

      expect(overdueIds(build(tasks, at: day(0, 23, 59))), isEmpty);
      expect(overdueIds(build(tasks, at: day(1))), ['a']);
    });

    test('timed task is overdue only once its time has passed', () {
      final tasks = [task('a', dueAt: day(0, 15))];

      expect(ids(build(tasks, at: day(0, 15)).today), ['a']);
      expect(overdueIds(build(tasks, at: day(0, 15, 1))), ['a']);
    });

    test('done tasks are never overdue', () {
      final data = build([
        task('a', status: 'done', dueAt: day(-3), completedAt: day(0, 9)),
      ]);

      expect(data.overdue, isEmpty);
    });
  });

  group('R2 Overdue', () {
    test('all-day task due yesterday has daysLate 1', () {
      final data = build([task('a', dueAt: day(-1))]);

      expect(overdueIds(data), ['a']);
      expect(data.overdue.single.daysLate, 1);
    });

    test('timed task due an hour ago has daysLate 0', () {
      final data = build([task('a', dueAt: day(0, 13, 30))]);

      expect(overdueIds(data), ['a']);
      expect(data.overdue.single.daysLate, 0);
      expect(data.today, isEmpty);
    });

    test('daysLate counts calendar days, not 24 hour periods', () {
      final data = build(
        [task('a', dueAt: day(-1, 23))],
        at: day(0, 1),
      );

      expect(data.overdue.single.daysLate, 1);
    });

    test('sorted oldest due first', () {
      final data = build([
        task('today', dueAt: day(0, 9)),
        task('lastWeek', dueAt: day(-7, 17)),
        task('yesterday', dueAt: day(-1)),
      ]);

      expect(overdueIds(data), ['lastWeek', 'yesterday', 'today']);
      expect(data.overdue.map((o) => o.daysLate), [7, 1, 0]);
    });
  });

  group('R3 Today', () {
    test('overdue ongoing task is not in Today', () {
      final data = build([
        task('a', status: 'ongoing', dueAt: day(-2, 10)),
      ]);

      expect(overdueIds(data), ['a']);
      expect(data.today, isEmpty);
    });

    test('undated pending is in Today', () {
      final data = build([task('a')]);

      expect(ids(data.today), ['a']);
    });

    test('ongoing is in Today whatever its due date', () {
      final data = build([
        task('later', status: 'ongoing', dueAt: day(10, 9)),
        task('undated', status: 'ongoing'),
      ]);

      expect(ids(data.today), ['later', 'undated']);
    });

    test('pending due on another day and done tasks are left out', () {
      final data = build([
        task('tomorrow', dueAt: day(1)),
        task('done', status: 'done', dueAt: day(0), completedAt: day(0, 9)),
      ]);

      expect(data.today, isEmpty);
    });

    test('sorted timed by due time, then all-day, then undated', () {
      final data = build([
        task('undated'),
        task('allDay', dueAt: day(0)),
        task('evening', dueAt: day(0, 20)),
        task('afternoon', dueAt: day(0, 16)),
      ]);

      expect(ids(data.today), ['afternoon', 'evening', 'allDay', 'undated']);
    });
  });

  group('R4 Done today', () {
    test('an old overdue task finished today counts as done today', () {
      final data = build([
        task('a', status: 'done', dueAt: day(-20), completedAt: day(0, 8)),
      ]);

      expect(ids(data.doneToday), ['a']);
      expect(data.overdue, isEmpty);
    });

    test('a task finished yesterday does not', () {
      final data = build([
        task('a', status: 'done', completedAt: day(-1, 23, 59)),
      ]);

      expect(data.doneToday, isEmpty);
    });

    test('a task finished at midnight counts, one without a time does not', () {
      final data = build([
        task('midnight', status: 'done', completedAt: day(0)),
        task('unknown', status: 'done'),
      ]);

      expect(ids(data.doneToday), ['midnight']);
    });

    test('latest finished first', () {
      final data = build([
        task('early', status: 'done', completedAt: day(0, 8)),
        task('late', status: 'done', completedAt: day(0, 12)),
      ]);

      expect(ids(data.doneToday), ['late', 'early']);
    });
  });

  group('R5 Today counts', () {
    test('pending and ongoing from Today, done from Done today', () {
      final data = build([
        task('p1'),
        task('p2', dueAt: day(0)),
        task('o', status: 'ongoing'),
        task('d', status: 'done', completedAt: day(0, 9)),
        task('oldDone', status: 'done', completedAt: day(-1, 9)),
        task('overdue', dueAt: day(-1)),
        task('overdueOngoing', status: 'ongoing', dueAt: day(-1)),
        task('future', dueAt: day(2)),
      ]);

      expect(data.pendingCount, 2);
      expect(data.ongoingCount, 1);
      expect(data.doneCount, 1);
      expect(data.totalCount, 4);
    });
  });

  group('R6 Needs attention', () {
    test('open high and urgent tasks only', () {
      final data = build([
        task('urgentUndated', priority: 'urgent'),
        task('highOverdue', priority: 'high', dueAt: day(-1)),
        task('highFar', priority: 'high', dueAt: day(30)),
        task('medium', dueAt: day(0)),
        task('low', priority: 'low'),
        task(
          'urgentDone',
          priority: 'urgent',
          status: 'done',
          completedAt: day(0, 9),
        ),
      ]);

      expect(
        ids(data.needsAttention),
        ['highOverdue', 'highFar', 'urgentUndated'],
      );
    });
  });

  group('R7 Upcoming', () {
    test('has three groups in order, empty ones included, and skips today', () {
      final data = build([
        task('today', dueAt: day(0, 18)),
        task('allDayToday', dueAt: day(0)),
        task('first', dueAt: day(1)),
        task('thirdLate', dueAt: day(3, 23, 59)),
        task('fourth', dueAt: day(4)),
      ]);

      expect(data.upcoming.map((g) => g.date), [day(1), day(2), day(3)]);
      expect(data.upcoming.map((g) => ids(g.tasks)), [
        ['first'],
        <String>[],
        ['thirdLate'],
      ]);
    });

    test('leaves out ongoing (already in Today) and done tasks', () {
      final data = build([
        task('ongoing', status: 'ongoing', dueAt: day(1)),
        task('done', status: 'done', dueAt: day(1), completedAt: day(0, 9)),
      ]);

      expect(data.upcoming.expand((g) => g.tasks), isEmpty);
      expect(ids(data.today), ['ongoing']);
    });

    test('has three empty groups when there are no tasks', () {
      final data = build([], hasAnyTask: false);

      expect(data.upcoming, hasLength(3));
      expect(data.upcoming.expand((g) => g.tasks), isEmpty);
    });

    test('crosses a month end', () {
      final data = build([], at: DateTime(2026, 6, 29, 12));

      expect(data.upcoming.map((g) => g.date), [
        DateTime(2026, 6, 30),
        DateTime(2026, 7, 1),
        DateTime(2026, 7, 2),
      ]);
    });
  });

  group('R8 Recurring due soon', () {
    test('open recurring tasks from today to the end of the third day', () {
      Task recurring(String id, DateTime? dueAt, {String status = 'pending'}) =>
          task(id, dueAt: dueAt, status: status, isRecurring: true);

      final data = build([
        recurring('yesterday', day(-1, 23, 59)),
        recurring('earlierToday', day(0, 9)),
        recurring('allDayToday', day(0)),
        recurring('third', day(3, 23, 59)),
        recurring('fourth', day(4)),
        recurring('undated', null),
        recurring('done', day(1), status: 'done'),
        task('oneOff', dueAt: day(1)),
      ]);

      expect(
        ids(data.recurringDueSoon),
        ['allDayToday', 'earlierToday', 'third'],
      );
      expect(data.recurringDueSoonCount, 3);
    });
  });

  group('R9 and R10', () {
    test('hasAnyTask is passed through', () {
      expect(build([], hasAnyTask: true).hasAnyTask, isTrue);
      expect(build([], hasAnyTask: false).hasAnyTask, isFalse);
    });

    test('caughtUp is true when nothing is overdue or left for today', () {
      final data = build([
        task('done', status: 'done', completedAt: day(0, 9)),
        task('future', dueAt: day(2)),
      ]);

      expect(data.caughtUp, isTrue);
    });

    test('caughtUp is false with no tasks at all', () {
      expect(build([], hasAnyTask: false).caughtUp, isFalse);
    });

    test('caughtUp is false with a Today task', () {
      expect(build([task('a')]).caughtUp, isFalse);
    });

    test('caughtUp is false with an overdue task', () {
      expect(build([task('a', dueAt: day(-1))]).caughtUp, isFalse);
    });
  });

  test('events change no list and no count', () {
    final tasks = [
      task('overdue', dueAt: day(-2)),
      task('today', dueAt: day(0, 18)),
      task('ongoing', status: 'ongoing'),
      task('done', status: 'done', completedAt: day(0, 9)),
      task('urgent', priority: 'urgent', dueAt: day(2)),
      task('repeats', dueAt: day(1), isRecurring: true, recurrenceId: 'r'),
    ];
    Task event(String id, DateTime? dueAt, {String status = 'pending'}) => task(
          id,
          kind: 'event',
          status: status,
          priority: 'urgent',
          dueAt: dueAt,
          completedAt: status == 'done' ? day(0, 10) : null,
          isRecurring: true,
          recurrenceId: 'e',
        );
    final events = [
      event('past', day(-2, 9)),
      event('earlier', day(0, 9)),
      event('later', day(0, 20)),
      event('tomorrow', day(1, 9)),
      event('undated', null),
      event('ongoingEvent', day(0, 14), status: 'ongoing'),
      event('doneEvent', day(0, 8), status: 'done'),
    ];

    DashboardData built(List<Task> tasks) => buildDashboardData(
          tasks,
          now,
          true,
          recurringWeekTasks: tasks,
        );
    final plain = built(tasks);
    final mixed = built([...events, ...tasks]);

    expect(overdueIds(plain), ['overdue']);
    expect(overdueIds(mixed), overdueIds(plain));
    expect(ids(mixed.today), ids(plain.today));
    expect(ids(mixed.doneToday), ids(plain.doneToday));
    expect(ids(mixed.needsAttention), ids(plain.needsAttention));
    expect(
      mixed.upcoming.map((g) => ids(g.tasks)),
      plain.upcoming.map((g) => ids(g.tasks)),
    );
    expect(ids(mixed.recurringDueSoon), ids(plain.recurringDueSoon));
    expect(mixed.recurringWeek, plain.recurringWeek);
    expect(mixed.pendingCount, plain.pendingCount);
    expect(mixed.ongoingCount, plain.ongoingCount);
    expect(mixed.doneCount, plain.doneCount);
    expect(mixed.totalCount, plain.totalCount);
    expect(mixed.recurringDueSoonCount, plain.recurringDueSoonCount);
    expect(built(events).caughtUp, isTrue);
  });

  group('events in Today', () {
    Task event(
      String id,
      DateTime dueAt,
      DateTime endAt, {
      bool allDay = false,
      DateTime? deletedAt,
    }) =>
        task(
          id,
          kind: 'event',
          priority: 'urgent',
          dueAt: dueAt,
          endAt: endAt,
          eventAllDay: allDay,
          deletedAt: deletedAt,
        );

    DashboardData withEvents(
      List<Task> events, {
      List<Task> tasks = const [],
      DateTime? at,
      bool hasAnyTask = true,
    }) =>
        buildDashboardData(tasks, at ?? now, hasAnyTask, events: events);

    test('a timed event is placed by its start among the tasks', () {
      final data = withEvents(
        [
          event('supper', day(0, 19), day(0, 20)),
          event('lunch', day(0, 13), day(0, 15)),
        ],
        tasks: [
          task('undated'),
          task('all day', dueAt: day(0)),
          task('call', dueAt: day(0, 18)),
        ],
      );

      expect(
        ids(data.today),
        ['lunch', 'call', 'supper', 'all day', 'undated'],
      );
      expect(data.todayEvents.keys, unorderedEquals(['lunch', 'supper']));
    });

    test('all-day events and later days sort as all-day', () {
      final data = withEvents(
        [
          event('conference', day(0), day(1), allDay: true),
          event('second day', day(-1, 9), day(0, 17)),
          event('first day', day(0, 20), day(1, 9)),
        ],
        tasks: [task('undated'), task('call', dueAt: day(0, 18))],
      );

      expect(
        ids(data.today),
        ['call', 'first day', 'second day', 'conference', 'undated'],
      );
      expect(data.todayEvents['second day']!.spanDay, 2);
      expect(data.todayEvents['conference']!.spanDays, 2);
    });

    test('no count and no other list has them', () {
      final tasks = [
        task('late', dueAt: day(-1)),
        task('open', dueAt: day(0, 18)),
        task('ongoing', status: 'ongoing'),
        task('done', status: 'done', completedAt: day(0, 9)),
        task('next', dueAt: day(1)),
      ];
      final plain = withEvents([], tasks: tasks);
      final mixed = withEvents(
        [
          event('ended', day(0, 8), day(0, 9)),
          event('trip', day(-1), day(2), allDay: true),
        ],
        tasks: tasks,
      );

      expect(mixed.today, hasLength(plain.today.length + 2));
      expect(mixed.pendingCount, 1);
      expect(mixed.ongoingCount, 1);
      expect(mixed.doneCount, 1);
      expect(mixed.totalCount, 3);
      expect(overdueIds(mixed), ['late']);
      expect(ids(mixed.doneToday), ids(plain.doneToday));
      expect(mixed.needsAttention, isEmpty);
      expect(
        mixed.upcoming.map((g) => ids(g.tasks)),
        plain.upcoming.map((g) => ids(g.tasks)),
      );
      expect(mixed.recurringDueSoon, isEmpty);
    });

    test('the time line names today, but counts the days of a longer one', () {
      final data = withEvents([
        event('tea', day(0, 16), day(0, 17)),
        event('birthday', day(0), day(0), allDay: true),
        event('conference', day(-1), day(1), allDay: true),
        event('night', day(0, 22), day(1, 2)),
      ]);
      String text(String id) => todayEventText(data.todayEvents[id]!);

      expect(text('tea'), 'Today, 16:00 – 17:00');
      expect(text('birthday'), 'Today, all day');
      expect(text('conference'), 'Day 2 of 3');
      expect(text('night'), 'Day 1 of 2');
    });

    test('an ended event stays in its place, and says it has ended', () {
      final events = [
        event('lunch', day(0, 13), day(0, 14)),
        event('run', day(0, 8), day(0, 9)),
      ];
      final tasks = [task('call', dueAt: day(0, 18))];

      final before = withEvents(events, tasks: tasks, at: day(0, 8, 59));
      expect(ids(before.today), ['run', 'lunch', 'call']);
      expect(before.todayEvents['run']!.isEnded, isFalse);

      final after = withEvents(events, tasks: tasks, at: day(0, 9));
      expect(ids(after.today), ['run', 'lunch', 'call']);
      expect(after.todayEvents['run']!.isEnded, isTrue);
      expect(after.todayEvents['lunch']!.isEnded, isFalse);
    });

    test('an all-day event stays for the whole of its last day', () {
      final events = [
        event('birthday', day(0), day(0), allDay: true),
        event('conference', day(-1), day(0), allDay: true),
      ];

      expect(
        ids(withEvents(events, at: day(0, 23, 59)).today),
        unorderedEquals(['birthday', 'conference']),
      );
      expect(withEvents(events, at: day(1)).today, isEmpty);
    });

    test('events on other days and deleted ones are left out', () {
      final data = withEvents([
        event('yesterday', day(-1, 9), day(-1, 10)),
        event('until midnight', day(-1, 22), day(0)),
        event('tomorrow', day(1), day(1), allDay: true),
        event('deleted', day(0, 9), day(0, 10), deletedAt: day(0, 8)),
      ]);

      expect(data.today, isEmpty);
    });

    test('the list moves on with the day', () {
      final events = [
        event('today', day(0, 20), day(0, 21)),
        event('tomorrow', day(1, 9), day(1, 10)),
      ];

      expect(ids(withEvents(events, at: day(0, 23, 59)).today), ['today']);
      expect(ids(withEvents(events, at: day(1)).today), ['tomorrow']);
    });

    test('with no task at all, events still make a Today list', () {
      final data = withEvents(
        [event('lunch', day(0, 13), day(0, 15))],
        hasAnyTask: false,
      );

      expect(ids(data.today), ['lunch']);
      expect(data.hasAnyTask, isFalse);
      expect(data.totalCount, 0);
    });

    test('events do not stop the tasks from being caught up', () {
      final events = [event('lunch', day(0, 13), day(0, 15))];

      expect(withEvents(events).caughtUp, isTrue);
      expect(withEvents(events, tasks: [task('a')]).caughtUp, isFalse);
    });
  });

  group('Up next', () {
    Task event(String id, DateTime dueAt, DateTime endAt,
            {bool allDay = false, DateTime? deletedAt}) =>
        task(id,
            kind: 'event',
            dueAt: dueAt,
            endAt: endAt,
            eventAllDay: allDay,
            deletedAt: deletedAt);

    List<String> upNext(
      List<Task> tasks, {
      List<Task> comingEvents = const [],
      bool hasAnyTask = true,
    }) =>
        ids(buildDashboardData(tasks, now, hasAnyTask,
                comingEvents: comingEvents)
            .upNext);

    test('a task 10 days away is included, and the hero list is unchanged', () {
      final tasks = [task('far', dueAt: day(10, 9))];

      expect(upNext(tasks), ['far']);
      expect(build(tasks).upcoming.expand((g) => g.tasks), isEmpty);
    });

    test('starts at midnight tonight', () {
      expect(
        upNext([
          task('tonight', dueAt: day(0, 23, 59)),
          task('tomorrow', dueAt: day(1)),
        ]),
        ['tomorrow'],
      );
    });

    test('tasks due today, overdue, undated or done are left out', () {
      expect(
        upNext([
          task('today', dueAt: day(0, 18)),
          task('today all day', dueAt: day(0)),
          task('overdue', dueAt: day(-1)),
          task('undated'),
          task('done', status: 'done', dueAt: day(2), completedAt: day(0, 9)),
        ]),
        isEmpty,
      );
    });

    test('an ongoing task is left out', () {
      expect(upNext([task('a', status: 'ongoing', dueAt: day(2))]), isEmpty);
    });

    test('an event starting tomorrow is included, with or without tasks', () {
      final events = [event('lunch', day(1, 13), day(1, 14))];

      expect(upNext([], comingEvents: events), ['lunch']);
      expect(upNext([], comingEvents: events, hasAnyTask: false), ['lunch']);
    });

    test('events that start today or earlier and deleted ones are left out',
        () {
      expect(
        upNext([], comingEvents: [
          event('today', day(0, 20), day(0, 21)),
          event('since yesterday', day(-1), day(2), allDay: true),
          event('deleted', day(1, 9), day(1, 10), deletedAt: day(0, 8)),
        ]),
        isEmpty,
      );
    });

    test('ordered by day, then by time, then all-day', () {
      expect(
        upNext([
          task('day 3', dueAt: day(3, 8)),
          task('day 1 all day', dueAt: day(1)),
          task('day 1 late', dueAt: day(1, 18)),
          task('day 1 early', dueAt: day(1, 9)),
        ]),
        ['day 1 early', 'day 1 late', 'day 1 all day', 'day 3'],
      );
    });

    test('ties go to the one created first', () {
      final tasks = [
        task('a', dueAt: day(1, 9)),
        task('b', dueAt: day(1, 9)).copyWith(createdAt: day(-40)),
      ];

      expect(upNext(tasks), ['b', 'a']);
    });

    test('tasks and events are mixed in one order', () {
      expect(
        upNext(
          [
            task('task 2', dueAt: day(1, 15)),
            task('task all day', dueAt: day(1)),
            task('task later', dueAt: day(2, 9)),
          ],
          comingEvents: [
            event('trip', day(2), day(4), allDay: true),
            event('event 3', day(1, 18), day(1, 19)),
            event('event 1', day(1, 13), day(1, 14)),
          ],
        ),
        ['event 1', 'task 2', 'event 3', 'task all day', 'task later', 'trip'],
      );
    });

    test('a coming event changes no count and not whether caught up', () {
      final data = buildDashboardData([], now, true,
          comingEvents: [event('lunch', day(1, 13), day(1, 14))]);

      expect(data.caughtUp, isTrue);
      expect(data.totalCount, 0);
      expect(data.today, isEmpty);
      expect(data.upcoming.expand((g) => g.tasks), isEmpty);
    });
  });

  group('the clear state', () {
    final finished = [
      task('old', status: 'done', completedAt: day(-5, 12)),
    ];
    Task event(int days) => task('event',
        kind: 'event', dueAt: day(days, 18), endAt: day(days, 19));

    bool isClear({
      List<Task> tasks = const [],
      List<Task> events = const [],
      List<Task> comingEvents = const [],
      bool hasAnyTask = true,
    }) =>
        buildDashboardData(tasks, now, hasAnyTask,
                events: events, comingEvents: comingEvents, lastDone: finished)
            .isClear;

    test('true with only finished tasks, today or before', () {
      expect(isClear(), isTrue);
      expect(
        isClear(tasks: [
          task('done', status: 'done', dueAt: day(0), completedAt: day(0, 9)),
        ]),
        isTrue,
      );
    });

    test('false with no task at all', () {
      expect(isClear(hasAnyTask: false), isFalse);
    });

    test('false when not caught up', () {
      expect(isClear(tasks: [task('overdue', dueAt: day(-1))]), isFalse);
      expect(isClear(tasks: [task('today', dueAt: day(0))]), isFalse);
      expect(isClear(tasks: [task('undated')]), isFalse);
    });

    test('false when a task or an event is coming', () {
      expect(isClear(tasks: [task('far', dueAt: day(30))]), isFalse);
      expect(isClear(comingEvents: [event(1)]), isFalse);
    });

    test('false with an event today, over or not', () {
      expect(isClear(events: [event(0)]), isFalse);
      expect(
        isClear(events: [
          task('over', kind: 'event', dueAt: day(0, 9), endAt: day(0, 10)),
        ]),
        isFalse,
      );
    });
  });

  group('Recently done', () {
    Task done(String id, DateTime at, {String kind = 'task'}) =>
        task(id, status: 'done', completedAt: at, kind: kind);

    List<String> recentlyDone(List<Task> tasks, List<Task> lastDone) =>
        ids(buildDashboardData(tasks, now, true, lastDone: lastDone)
            .recentlyDone);

    test('only those of today when any was finished today, latest first', () {
      final today = [done('a', day(0, 8)), done('b', day(0, 10))];

      expect(
        recentlyDone(today, [...today, done('yesterday', day(-1, 9))]),
        ['b', 'a'],
      );
    });

    test('the last ones finished when none was finished today', () {
      expect(
        recentlyDone([], [done('a', day(-5, 9)), done('b', day(-2, 9))]),
        ['b', 'a'],
      );
    });

    test('three at most, the latest', () {
      final today = [for (var h = 1; h <= 5; h++) done('$h', day(0, h))];
      final before = [for (var d = 1; d <= 5; d++) done('$d', day(-d, 9))];

      expect(recentlyDone(today, before), ['5', '4', '3']);
      expect(recentlyDone([], before), ['1', '2', '3']);
    });

    test('never an event, an open task or one with no finished time', () {
      expect(
        recentlyDone([
          done('event today', day(0, 9), kind: 'event'),
        ], [
          done('event', day(-1, 9), kind: 'event'),
          task('open'),
          task('no time', status: 'done'),
        ]),
        isEmpty,
      );
    });
  });

  group('W1 to W5 Recurring week', () {
    // Wednesday 17 June 2026, 10:00: the week runs Monday 15 to Sunday 21.
    final wednesday = DateTime(2026, 6, 17, 10);
    DateTime weekDay(int index, [int hour = 0]) =>
        DateTime(2026, 6, 15 + index, hour);

    Task recurring(
      String id,
      DateTime dueAt, {
      String status = 'pending',
      bool isRecurring = true,
      String? rule = 'rule',
      DateTime? deletedAt,
    }) =>
        task(
          id,
          dueAt: dueAt,
          status: status,
          completedAt: status == 'done' ? dueAt : null,
          isRecurring: isRecurring,
          recurrenceId: rule,
          deletedAt: deletedAt,
        );

    List<RecurringDayState> week(
      List<Task> tasks, {
      List<DateTime> projected = const [],
      DateTime? at,
    }) =>
        buildDashboardData(
          const [],
          at ?? wednesday,
          true,
          recurringWeekTasks: tasks,
          projectedRecurringDates: projected,
        ).recurringWeek;

    const done = RecurringDayState.done;
    const due = RecurringDayState.due;
    const none = RecurringDayState.none;

    test('W1 a week with nothing has seven none days', () {
      expect(week([]), List.filled(7, none));
      expect(build([]).recurringWeek, List.filled(7, none));
    });

    test('W1 the week is Monday to Sunday whichever day today is', () {
      final tasks = [
        recurring('mon', weekDay(0, 8), status: 'done'),
        recurring('sun', weekDay(6, 20)),
      ];
      final expected = [done, none, none, none, none, none, due];

      expect(week(tasks, at: weekDay(0, 9)), expected);
      expect(week(tasks), expected);
      expect(week(tasks, at: weekDay(6, 23)), expected);
    });

    test('W2 a day whose recurring tasks are all done is done', () {
      expect(
        week([
          recurring('a', weekDay(0), status: 'done'),
          recurring('b', weekDay(0, 18), status: 'done'),
        ]),
        [done, none, none, none, none, none, none],
      );
    });

    test('W3 one done and one open task on a day makes it due', () {
      expect(
        week([
          recurring('a', weekDay(1, 9), status: 'done'),
          recurring('b', weekDay(1, 17)),
        ]),
        [none, due, none, none, none, none, none],
      );
    });

    test('W3 an open task in the past or today is due', () {
      expect(
        week([
          recurring('missed', weekDay(0)),
          recurring('today', weekDay(2, 18), status: 'ongoing'),
        ]),
        [due, none, due, none, none, none, none],
      );
    });

    test('W3 a projected occurrence makes a future day due', () {
      expect(
        week(
          [recurring('a', weekDay(2))],
          projected: [weekDay(4), weekDay(6, 9)],
        ),
        [none, none, due, none, due, none, due],
      );
    });

    test('W3 a projected occurrence turns a done future day due', () {
      expect(
        week(
          [recurring('early', weekDay(4), status: 'done')],
          projected: [weekDay(4, 7)],
        ),
        [none, none, none, none, due, none, none],
      );
    });

    test('W3 projected occurrences today or earlier do not count', () {
      expect(
        week(
          [recurring('done', weekDay(2), status: 'done')],
          projected: [weekDay(0), weekDay(1), weekDay(2, 20)],
        ),
        [none, none, done, none, none, none, none],
      );
    });

    test('W1 dates outside the week are ignored', () {
      expect(
        week(
          [
            recurring('lastSunday', weekDay(-1, 12)),
            recurring('nextMonday', weekDay(7)),
          ],
          projected: [weekDay(7), weekDay(-1)],
        ),
        List.filled(7, none),
      );
    });

    test('W5 deleted, non-recurring and rule-less tasks do not count', () {
      expect(
        week([
          recurring('deleted', weekDay(0), deletedAt: weekDay(0, 1)),
          recurring('oneOff', weekDay(1), isRecurring: false),
          recurring('noRule', weekDay(2), rule: null),
          recurring('doneDay', weekDay(3), status: 'done'),
          recurring('deletedOpen', weekDay(3, 9), deletedAt: weekDay(0)),
        ]),
        [none, none, none, done, none, none, none],
      );
    });

    test('W1 to W5 the mockup week', () {
      // Seen on Friday: Monday missed, Wednesday and Friday done.
      expect(
        week(
          [
            recurring('mon', weekDay(0)),
            recurring('wed', weekDay(2), status: 'done'),
            recurring('fri', weekDay(4), status: 'done'),
          ],
          at: weekDay(4, 18),
        ),
        [due, none, done, none, done, none, none],
      );
    });
  });
}
