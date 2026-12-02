import 'package:flutter_test/flutter_test.dart';

import 'package:taskara/models/recurrence_rule.dart';
import 'package:taskara/services/recurrence_service.dart';

const service = RecurrenceService();

RecurrenceRule rule(
  String frequency, {
  int interval = 1,
  List<String>? days,
  int? dayOfMonth,
  int? weekOfMonth,
  DateTime? endDate,
  int? maxCount,
}) {
  return RecurrenceRule(
    id: 'r',
    userId: 'u',
    frequency: frequency,
    interval: interval,
    daysOfWeek: days,
    dayOfMonth: dayOfMonth,
    weekOfMonth: weekOfMonth,
    endDate: endDate,
    maxCount: maxCount,
    createdAt: DateTime(2026),
  );
}

// 2026-01-05 is a Monday; 2026-01-07 a Wednesday; 2026-01-11 a Sunday.
void main() {
  group('daily', () {
    test('every 3 days keeps the time of day', () {
      expect(
        service.nextOccurrences(
          rule('daily', interval: 3),
          after: DateTime(2026, 1, 5, 9, 30),
          count: 3,
        ),
        [
          DateTime(2026, 1, 8, 9, 30),
          DateTime(2026, 1, 11, 9, 30),
          DateTime(2026, 1, 14, 9, 30),
        ],
      );
    });

    test('crosses a month and a year end', () {
      expect(
        service.nextOccurrence(
          rule('daily', interval: 3),
          after: DateTime(2026, 12, 30, 8),
        ),
        DateTime(2027, 1, 2, 8),
      );
    });
  });

  group('weekly on weekdays honours the interval', () {
    final everyOtherMonWed = rule('weekly', interval: 2, days: ['mon', 'wed']);

    test('from a Monday: Wednesday that week, then Monday two weeks on', () {
      expect(
        service.nextOccurrences(
          everyOtherMonWed,
          after: DateTime(2026, 1, 5, 10),
          count: 4,
        ),
        [
          DateTime(2026, 1, 7, 10),
          DateTime(2026, 1, 19, 10),
          DateTime(2026, 1, 21, 10),
          DateTime(2026, 2, 2, 10),
        ],
      );
    });

    test('from a Wednesday: Monday two weeks on', () {
      expect(
        service.nextOccurrence(everyOtherMonWed, after: DateTime(2026, 1, 7, 10)),
        DateTime(2026, 1, 19, 10),
      );
    });

    test('from a Sunday: weeks start on Monday, so Monday two weeks on', () {
      expect(
        service.nextOccurrence(everyOtherMonWed, after: DateTime(2026, 1, 11, 10)),
        DateTime(2026, 1, 19, 10),
      );
    });

    test('weekday order in the rule does not matter', () {
      expect(
        service.nextOccurrence(
          rule('weekly', interval: 2, days: ['wed', 'mon']),
          after: DateTime(2026, 1, 5, 10),
        ),
        DateTime(2026, 1, 7, 10),
      );
    });
  });

  group('weekly with no weekdays', () {
    test('same weekday, N weeks on', () {
      expect(
        service.nextOccurrences(
          rule('weekly', interval: 2),
          after: DateTime(2026, 1, 8, 17),
          count: 2,
        ),
        [DateTime(2026, 1, 22, 17), DateTime(2026, 2, 5, 17)],
      );
    });
  });

  group('monthly on a date', () {
    test('the 31st across February in a leap year', () {
      expect(
        service.nextOccurrences(
          rule('monthly', dayOfMonth: 31),
          after: DateTime(2024, 1, 31, 8),
          count: 4,
        ),
        [
          DateTime(2024, 2, 29, 8),
          DateTime(2024, 3, 31, 8),
          DateTime(2024, 4, 30, 8),
          DateTime(2024, 5, 31, 8),
        ],
      );
    });

    test('the 31st across February in a normal year', () {
      expect(
        service.nextOccurrences(
          rule('monthly', dayOfMonth: 31),
          after: DateTime(2026, 1, 31, 8),
          count: 2,
        ),
        [DateTime(2026, 2, 28, 8), DateTime(2026, 3, 31, 8)],
      );
    });

    test('a date still to come this month is returned first', () {
      expect(
        service.nextOccurrence(
          rule('monthly', interval: 3, dayOfMonth: 15),
          after: DateTime(2026, 1, 10, 9),
        ),
        DateTime(2026, 1, 15, 9),
      );
    });

    test('every N months from the date itself', () {
      expect(
        service.nextOccurrence(
          rule('monthly', interval: 3, dayOfMonth: 15),
          after: DateTime(2026, 11, 15, 9),
        ),
        DateTime(2027, 2, 15, 9),
      );
    });
  });

  group('monthly with neither a date nor a relative day', () {
    test('same day of month, N months on, using the last day when missing', () {
      expect(
        service.nextOccurrences(
          rule('monthly'),
          after: DateTime(2026, 1, 31, 12),
          count: 2,
        ),
        // The second step starts from 28 February, so it stays on the 28th.
        [DateTime(2026, 2, 28, 12), DateTime(2026, 3, 28, 12)],
      );
    });

    test('every 2 months', () {
      expect(
        service.nextOccurrence(
          rule('monthly', interval: 2),
          after: DateTime(2026, 3, 15, 12),
        ),
        DateTime(2026, 5, 15, 12),
      );
    });
  });

  group('monthly on a relative day keeps the time', () {
    test('last Friday', () {
      expect(
        service.nextOccurrences(
          rule('monthly', weekOfMonth: -1, days: ['fri']),
          after: DateTime(2026, 1, 1, 18, 45),
          count: 3,
        ),
        [
          DateTime(2026, 1, 30, 18, 45),
          DateTime(2026, 2, 27, 18, 45),
          DateTime(2026, 3, 27, 18, 45),
        ],
      );
    });

    test('first Monday', () {
      expect(
        service.nextOccurrences(
          rule('monthly', weekOfMonth: 1, days: ['mon']),
          after: DateTime(2026, 1, 5, 7, 15),
          count: 2,
        ),
        [DateTime(2026, 2, 2, 7, 15), DateTime(2026, 3, 2, 7, 15)],
      );
    });

    test('a month without a fifth Monday is passed over', () {
      // January 2026 has no fifth Monday; March 2026 has one (the 30th).
      expect(
        service.nextOccurrence(
          rule('monthly', weekOfMonth: 5, days: ['mon']),
          after: DateTime(2026, 1, 1, 9),
        ),
        DateTime(2026, 3, 30, 9),
      );
    });
  });

  group('end date', () {
    final untilThird = rule('daily', endDate: DateTime(2026, 1, 3));

    test('stops at the end date, whose whole day still counts', () {
      expect(
        service.nextOccurrences(
          untilThird,
          after: DateTime(2026, 1, 1, 10),
          count: 5,
        ),
        [DateTime(2026, 1, 2, 10), DateTime(2026, 1, 3, 10)],
      );
    });

    test('nothing once the end date is reached', () {
      expect(
        service.nextOccurrence(untilThird, after: DateTime(2026, 1, 3, 10)),
        isNull,
      );
    });
  });

  group('number of occurrences', () {
    final threeTimes = rule('daily', maxCount: 3);

    test('only the occurrences still allowed are returned', () {
      expect(
        service.nextOccurrences(
          threeTimes,
          after: DateTime(2026, 1, 1, 10),
          existingCount: 1,
        ),
        [DateTime(2026, 1, 2, 10), DateTime(2026, 1, 3, 10)],
      );
    });

    test('the last one allowed is still returned', () {
      expect(
        service.nextOccurrence(
          threeTimes,
          after: DateTime(2026, 1, 2, 10),
          existingCount: 2,
        ),
        DateTime(2026, 1, 3, 10),
      );
    });

    test('nothing once max count is reached', () {
      expect(
        service.nextOccurrence(
          threeTimes,
          after: DateTime(2026, 1, 3, 10),
          existingCount: 3,
        ),
        isNull,
      );
      expect(
        service.nextOccurrences(
          threeTimes,
          after: DateTime(2026, 1, 3, 10),
          existingCount: 3,
        ),
        isEmpty,
      );
    });
  });

  group('notBefore', () {
    test('skips three missed daily occurrences', () {
      // Due on the 1st, completed on the 5th: the 2nd, 3rd and 4th are missed.
      expect(
        service.nextOccurrence(
          rule('daily'),
          after: DateTime(2026, 1, 1, 9),
          notBefore: DateTime(2026, 1, 5, 14),
        ),
        DateTime(2026, 1, 5, 9),
      );
    });

    test('has no effect when the next occurrence is already on or after it', () {
      expect(
        service.nextOccurrence(
          rule('daily'),
          after: DateTime(2026, 1, 1, 9),
          notBefore: DateTime(2026, 1, 1, 20),
        ),
        DateTime(2026, 1, 2, 9),
      );
    });

    test('skipped occurrences do not count towards max count', () {
      expect(
        service.nextOccurrence(
          rule('daily', maxCount: 2),
          after: DateTime(2026, 1, 1, 9),
          existingCount: 1,
          notBefore: DateTime(2026, 1, 5),
        ),
        DateTime(2026, 1, 5, 9),
      );
    });

    test('still respects the end date', () {
      expect(
        service.nextOccurrence(
          rule('daily', endDate: DateTime(2026, 1, 3)),
          after: DateTime(2026, 1, 1, 9),
          notBefore: DateTime(2026, 1, 5),
        ),
        isNull,
      );
    });
  });

  group('midnight stays midnight', () {
    void expectMidnight(DateTime? date) {
      expect(date, isNotNull);
      expect(
        [date!.hour, date.minute, date.second, date.millisecond],
        [0, 0, 0, 0],
      );
    }

    test('daily, weekly and monthly', () {
      final after = DateTime(2026, 1, 31);
      expectMidnight(service.nextOccurrence(rule('daily'), after: after));
      expectMidnight(service.nextOccurrence(
          rule('weekly', interval: 2, days: ['mon', 'wed']),
          after: after));
      expectMidnight(service.nextOccurrence(
          rule('monthly', dayOfMonth: 31),
          after: after));
      expectMidnight(service.nextOccurrence(
          rule('monthly', weekOfMonth: -1, days: ['fri']),
          after: after));
      expect(
        service.nextOccurrence(rule('monthly', dayOfMonth: 31), after: after),
        DateTime(2026, 2, 28),
      );
    });
  });

  test('an unknown frequency has no occurrences', () {
    expect(
      service.nextOccurrence(rule('yearly'), after: DateTime(2026, 1, 1)),
      isNull,
    );
  });
}
