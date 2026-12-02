import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/recurrence_rule.dart';

/// Works out the dates of a recurring task's occurrences from its rule.
///
/// Pure logic: no database, no side effects, and no reading of the device
/// clock; every computation starts from an explicit `after` date. Nothing in
/// the app calls it yet.
///
/// Every result keeps the time of day of `after` (a midnight `after` gives
/// midnight results). Weeks start on Monday.
class RecurrenceService {
  const RecurrenceService();

  /// Safety valve for loops that skip occurrences.
  static const int _maxSteps = 10000;

  // ── Public API ────────────────────────────────────────────────────────────

  /// The next [count] occurrences after [after], in order.
  ///
  /// [existingCount] is how many occurrences of the series already exist. With
  /// a `maxCount` on the rule, no more than `maxCount - existingCount` are
  /// returned. No occurrence falls on a day after the rule's `endDate`.
  List<DateTime> nextOccurrences(
    RecurrenceRule rule, {
    required DateTime after,
    int count = 5,
    int existingCount = 0,
  }) {
    final results = <DateTime>[];
    var cursor = after;

    while (results.length < count &&
        !_countReached(rule, existingCount + results.length)) {
      final next = _nextAfter(rule, cursor);
      if (next == null || _pastEnd(rule, next)) break;
      results.add(next);
      cursor = next;
    }
    return results;
  }

  /// The first occurrence after [after], or null when the series has ended
  /// (past its `endDate`, or [existingCount] has reached its `maxCount`).
  ///
  /// With [notBefore], occurrences that fall before the start of
  /// [notBefore]'s day are skipped (for example the ones missed while a task
  /// sat overdue), and the first one on or after that day is returned.
  /// Skipped occurrences do not count towards `maxCount`.
  DateTime? nextOccurrence(
    RecurrenceRule rule, {
    required DateTime after,
    int existingCount = 0,
    DateTime? notBefore,
  }) {
    if (_countReached(rule, existingCount)) return null;

    final threshold = notBefore == null ? null : _startOfDay(notBefore);
    var cursor = after;
    for (var step = 0; step < _maxSteps; step++) {
      final next = _nextAfter(rule, cursor);
      if (next == null || _pastEnd(rule, next)) return null;
      if (threshold == null || !next.isBefore(threshold)) return next;
      cursor = next;
    }
    return null;
  }

  /// Human-readable label for a recurrence rule, e.g. "Every 2 weeks on Mon, Wed".
  String label(RecurrenceRule rule) {
    switch (rule.frequency) {
      case 'daily':
        if (rule.interval == 1) return 'Daily';
        return 'Every ${rule.interval} days';

      case 'weekly':
        final days = _daysLabel(rule.daysOfWeek);
        if (rule.interval == 1) {
          return days.isEmpty ? 'Weekly' : 'Weekly on $days';
        }
        return days.isEmpty
            ? 'Every ${rule.interval} weeks'
            : 'Every ${rule.interval} weeks on $days';

      case 'monthly':
        if (rule.dayOfMonth != null) {
          final suffix = _ordinal(rule.dayOfMonth!);
          if (rule.interval == 1) return 'Monthly on the $suffix';
          return 'Every ${rule.interval} months on the $suffix';
        }
        if (rule.weekOfMonth != null && rule.daysOfWeek != null && rule.daysOfWeek!.isNotEmpty) {
          final weekLabel = _weekOfMonthLabel(rule.weekOfMonth!);
          final dayLabel  = _daysLabel(rule.daysOfWeek);
          if (rule.interval == 1) return 'Monthly on the $weekLabel $dayLabel';
          return 'Every ${rule.interval} months on the $weekLabel $dayLabel';
        }
        if (rule.interval == 1) return 'Monthly';
        return 'Every ${rule.interval} months';

      default:
        return 'Recurring';
    }
  }

  // ── Limits ────────────────────────────────────────────────────────────────

  bool _countReached(RecurrenceRule rule, int existing) {
    final max = rule.maxCount;
    return max != null && existing >= max;
  }

  /// Whether [date] falls on a day after the rule's end date. The end date's
  /// whole day still counts, whatever its time.
  bool _pastEnd(RecurrenceRule rule, DateTime date) {
    final end = rule.endDate;
    return end != null && _startOfDay(date).isAfter(_startOfDay(end));
  }

  // ── Core computation ──────────────────────────────────────────────────────

  DateTime? _nextAfter(RecurrenceRule rule, DateTime after) {
    final interval = math.max(1, rule.interval);
    switch (rule.frequency) {
      case 'daily':
        return _at(after, after.year, after.month, after.day + interval);
      case 'weekly':
        return _nextWeekly(rule, after, interval);
      case 'monthly':
        return _nextMonthly(rule, after, interval);
      default:
        return null;
    }
  }

  /// A selected weekday later in the week of [after]; otherwise the first
  /// selected weekday of the week [interval] weeks on. With no weekdays, the
  /// same weekday [interval] weeks on.
  DateTime _nextWeekly(RecurrenceRule rule, DateTime after, int interval) {
    final weekdays = (rule.daysOfWeek ?? const <String>[])
        .map(_dayAbbrevToWeekday)
        .whereType<int>()
        .toSet()
        .toList()
      ..sort();

    if (weekdays.isEmpty) {
      return _at(after, after.year, after.month, after.day + 7 * interval);
    }

    // Day of month of this week's Monday; DateTime normalises overflow.
    final monday = after.day - (after.weekday - DateTime.monday);
    for (final weekday in weekdays) {
      if (weekday > after.weekday) {
        return _at(after, after.year, after.month,
            monday + weekday - DateTime.monday);
      }
    }
    return _at(after, after.year, after.month,
        monday + 7 * interval + weekdays.first - DateTime.monday);
  }

  DateTime? _nextMonthly(RecurrenceRule rule, DateTime after, int interval) {
    final dayOfMonth = rule.dayOfMonth;
    if (dayOfMonth != null) {
      return _nextMonthlyOnDate(after, interval, dayOfMonth);
    }

    final weekOfMonth = rule.weekOfMonth;
    final days = rule.daysOfWeek;
    if (weekOfMonth != null && days != null && days.isNotEmpty) {
      final weekday = _dayAbbrevToWeekday(days.first);
      if (weekday == null) return null;
      return _nextMonthlyOnWeekday(after, interval, weekOfMonth, weekday);
    }

    // Neither set: the same day of month as [after], [interval] months on.
    final (year, month) = _addMonths(after.year, after.month, interval);
    return _at(after, year, month, _clampDay(year, month, after.day));
  }

  /// This month's date if it is still to come, otherwise the date [interval]
  /// months on. A month without that date uses its last day.
  DateTime _nextMonthlyOnDate(DateTime after, int interval, int dayOfMonth) {
    final thisMonth = _at(after, after.year, after.month,
        _clampDay(after.year, after.month, dayOfMonth));
    if (thisMonth.isAfter(after)) return thisMonth;

    final (year, month) = _addMonths(after.year, after.month, interval);
    return _at(after, year, month, _clampDay(year, month, dayOfMonth));
  }

  /// This month's relative day (e.g. last Friday) if it is still to come,
  /// otherwise the one [interval] months on. A month without it (a fifth
  /// Monday) is passed over for the next one in the series.
  DateTime? _nextMonthlyOnWeekday(
    DateTime after,
    int interval,
    int weekOfMonth,
    int weekday,
  ) {
    var year = after.year;
    var month = after.month;
    for (var step = 0; step < 120; step++) {
      final day = weekOfMonth == -1
          ? _lastWeekdayInMonth(year, month, weekday)
          : _nthWeekdayInMonth(year, month, weekOfMonth, weekday);
      if (day != null) {
        final candidate = _at(after, year, month, day);
        if (candidate.isAfter(after)) return candidate;
      }
      (year, month) = _addMonths(year, month, interval);
    }
    return null;
  }

  // ── Date helpers ──────────────────────────────────────────────────────────

  /// The given date at the time of day of [time]. Built from parts, so a
  /// daylight-saving change never shifts the time.
  DateTime _at(DateTime time, int year, int month, int day) => DateTime(
        year,
        month,
        day,
        time.hour,
        time.minute,
        time.second,
        time.millisecond,
        time.microsecond,
      );

  DateTime _startOfDay(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  (int, int) _addMonths(int year, int month, int months) {
    final index = year * 12 + (month - 1) + months;
    return (index ~/ 12, index % 12 + 1);
  }

  int _daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

  int _clampDay(int year, int month, int day) =>
      math.min(day, _daysInMonth(year, month));

  /// Day of month of the last [weekday] in the month.
  int _lastWeekdayInMonth(int year, int month, int weekday) {
    final last = _daysInMonth(year, month);
    final lastWeekday = DateTime(year, month, last).weekday;
    return last - (lastWeekday - weekday + 7) % 7;
  }

  /// Day of month of the [nth] [weekday] (1-indexed), or null if the month has
  /// fewer.
  int? _nthWeekdayInMonth(int year, int month, int nth, int weekday) {
    if (nth < 1) return null;
    final firstWeekday = DateTime(year, month, 1).weekday;
    final day = 1 + (weekday - firstWeekday + 7) % 7 + 7 * (nth - 1);
    return day <= _daysInMonth(year, month) ? day : null;
  }

  int? _dayAbbrevToWeekday(String abbrev) {
    const map = {
      'mon': DateTime.monday,
      'tue': DateTime.tuesday,
      'wed': DateTime.wednesday,
      'thu': DateTime.thursday,
      'fri': DateTime.friday,
      'sat': DateTime.saturday,
      'sun': DateTime.sunday,
    };
    return map[abbrev.toLowerCase()];
  }

  String _daysLabel(List<String>? days) {
    if (days == null || days.isEmpty) return '';
    const labels = {
      'mon': 'Mon', 'tue': 'Tue', 'wed': 'Wed', 'thu': 'Thu',
      'fri': 'Fri', 'sat': 'Sat', 'sun': 'Sun',
    };
    return days.map((d) => labels[d.toLowerCase()] ?? d).join(', ');
  }

  String _ordinal(int n) {
    if (n >= 11 && n <= 13) return '${n}th';
    switch (n % 10) {
      case 1: return '${n}st';
      case 2: return '${n}nd';
      case 3: return '${n}rd';
      default: return '${n}th';
    }
  }

  String _weekOfMonthLabel(int week) {
    const labels = {-1: 'last', 1: 'first', 2: 'second', 3: 'third', 4: 'fourth'};
    return labels[week] ?? '$week';
  }
}

// ── Provider ──────────────────────────────────────────────────────────────────

final recurrenceServiceProvider = Provider<RecurrenceService>((ref) {
  return const RecurrenceService();
});
