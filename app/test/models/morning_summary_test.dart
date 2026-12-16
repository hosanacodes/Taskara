import 'package:flutter_test/flutter_test.dart';

import 'package:taskara/models/morning_summary.dart';
import 'package:taskara/models/task.dart';

void main() {
  // A Tuesday, at the start of the day.
  final morning = DateTime(2026, 12, 15, 7);

  Task task(
    DateTime? due, {
    String title = 'A task',
    String status = 'pending',
    DateTime? deletedAt,
    String kind = 'task',
  }) {
    final created = DateTime(2026, 1, 1);
    return Task(
      id: '$title $due',
      userId: 'u1',
      title: title,
      status: status,
      priority: 'medium',
      kind: kind,
      dueAt: due,
      isRecurring: false,
      createdAt: created,
      updatedAt: created,
      deletedAt: deletedAt,
    );
  }

  final laterToday = DateTime(2026, 12, 15, 10);
  final yesterday = DateTime(2026, 12, 14, 10);

  group('counts', () {
    test('a timed task is overdue once its due time has passed', () {
      final summary = buildMorningSummary([
        task(DateTime(2026, 12, 15, 6, 59)),
        task(DateTime(2026, 12, 15, 7)),
        task(DateTime(2026, 12, 15, 7, 1)),
      ], morning)!;

      // The one due earlier on the same day is overdue and not also today's.
      expect(summary.overdueCount, 1);
      expect(summary.todayCount, 2);
    });

    test('an all-day task is overdue from the day after its due date', () {
      final summary = buildMorningSummary([
        task(DateTime(2026, 12, 14)),
        task(DateTime(2026, 12, 15)),
        task(DateTime(2026, 12, 16)),
      ], morning)!;

      expect(summary.overdueCount, 1);
      expect(summary.todayCount, 1);
    });

    test('pending and ongoing both count', () {
      final summary = buildMorningSummary([
        task(laterToday),
        task(laterToday, status: 'ongoing'),
        task(yesterday),
        task(yesterday, status: 'ongoing'),
      ], morning)!;

      expect(summary.todayCount, 2);
      expect(summary.overdueCount, 2);
    });

    test('done, deleted, undated and later tasks do not', () {
      final summary = buildMorningSummary([
        task(laterToday),
        task(laterToday, status: 'done'),
        task(yesterday, status: 'done'),
        task(laterToday, deletedAt: yesterday),
        task(yesterday, deletedAt: yesterday),
        task(null),
        task(DateTime(2026, 12, 16, 6)),
      ], morning)!;

      expect(summary.todayCount, 1);
      expect(summary.overdueCount, 0);
    });

    test('events are neither overdue nor counted today', () {
      final events = [
        task(yesterday, kind: 'event'),
        task(DateTime(2026, 12, 8, 6), kind: 'event'),
        task(laterToday, kind: 'event'),
      ];
      final summary = buildMorningSummary([task(laterToday), ...events], morning)!;

      expect(summary.overdueCount, 0);
      expect(summary.todayCount, 1);
      expect(summary.weekLine, isNull);
      expect(buildMorningSummary(events, morning), isNull);
    });

    test('a due time in UTC is read in local time', () {
      final summary =
          buildMorningSummary([task(laterToday.toUtc())], morning)!;

      expect(summary.todayCount, 1);
    });
  });

  group('nothing to send', () {
    test('with no tasks', () {
      expect(buildMorningSummary([], morning), isNull);
    });

    test('with no task due that day or overdue', () {
      expect(
        buildMorningSummary([
          task(DateTime(2026, 12, 16)),
          task(null),
          task(yesterday, status: 'done'),
        ], morning),
        isNull,
      );
    });
  });

  group('counts line', () {
    String line(int today, int overdue) => buildMorningSummary([
          for (var i = 0; i < today; i++) task(laterToday),
          for (var i = 0; i < overdue; i++) task(yesterday),
        ], morning)!
            .countsLine;

    test('names both counts', () {
      expect(line(3, 2), '3 tasks today, 2 overdue');
      expect(line(1, 1), '1 task today, 1 overdue');
    });

    test('names only today', () {
      expect(line(3, 0), '3 tasks today');
      expect(line(1, 0), '1 task today');
    });

    test('names only overdue', () {
      expect(line(0, 2), '2 tasks overdue');
      expect(line(0, 1), '1 task overdue');
    });
  });

  group('week line', () {
    /// The mornings of December 2026 and early January on which [due] is named.
    List<DateTime> namedOn(DateTime due) => [
          for (var i = 0; i < 40; i++)
            if (buildMorningSummary(
                  [task(due)],
                  DateTime(2026, 12, 1 + i, 7),
                )?.weekLine !=
                null)
              DateTime(2026, 12, 1 + i),
        ];

    test('names a timed task on one morning only', () {
      // A week after 14:00 on the 8th is past the 15th's morning.
      expect(namedOn(DateTime(2026, 12, 8, 14)), [DateTime(2026, 12, 16)]);
      expect(namedOn(DateTime(2026, 12, 8, 6)), [DateTime(2026, 12, 15)]);
      // Exactly a week, to the minute.
      expect(namedOn(DateTime(2026, 12, 8, 7)), [DateTime(2026, 12, 15)]);
      expect(namedOn(DateTime(2026, 12, 8, 7, 1)), [DateTime(2026, 12, 16)]);
    });

    test('names an all-day task on one morning only', () {
      // Overdue from the start of the 9th.
      expect(namedOn(DateTime(2026, 12, 8)), [DateTime(2026, 12, 16)]);
    });

    test('is missing when no task has just reached a week', () {
      expect(buildMorningSummary([task(yesterday)], morning)!.weekLine, isNull);
    });

    test('names one task, or the longest overdue and how many more', () {
      final first = task(DateTime(2026, 12, 7, 12), title: 'Pay rent');
      final second = task(DateTime(2026, 12, 7, 18), title: 'Call Sam');
      final third = task(DateTime(2026, 12, 8, 6), title: 'Book');

      expect(
        buildMorningSummary([first], morning)!.weekLine,
        'Waiting a week: Pay rent',
      );
      final summary = buildMorningSummary([third, second, first], morning)!;
      expect(summary.weekTitles, ['Pay rent', 'Call Sam', 'Book']);
      expect(summary.weekLine, 'Waiting a week: Pay rent and 2 more');
      // They are counted as overdue too.
      expect(summary.countsLine, '3 tasks overdue');
    });

    test('leaves out done and deleted tasks', () {
      final due = DateTime(2026, 12, 8, 6);
      final summary = buildMorningSummary([
        task(due, status: 'done'),
        task(due, deletedAt: yesterday),
        task(laterToday),
      ], morning)!;

      expect(summary.weekLine, isNull);
    });
  });
}
