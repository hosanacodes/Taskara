import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/recurrence_rule.dart';
import '../models/task.dart';

/// Generates the next occurrence dates for a recurring task.
/// Pure logic — no DB writes, no side effects.
/// Called by the dashboard "Recurring Due Soon" card and by the
/// task form when previewing a recurrence pattern.
class RecurrenceService {
  const RecurrenceService();

  // ── Public API ────────────────────────────────────────────────────────────

  /// Returns the next [count] occurrence dates after [after] for a given rule.
  /// [after] defaults to now if not provided.
  List<DateTime> nextOccurrences(
    RecurrenceRule rule, {
    DateTime? after,
    int count = 5,
  }) {
    final start = after ?? DateTime.now();
    final results = <DateTime>[];
    var cursor = start;
    var iterations = 0;
    const maxIterations = 1000; // safety valve

    while (results.length < count && iterations < maxIterations) {
      iterations++;
      final next = _nextAfter(rule, cursor);
      if (next == null) break;

      // Respect end_date
      if (rule.endDate != null && next.isAfter(rule.endDate!)) break;

      // Respect max_count — caller must track how many have been generated
      // historically; here we just stop at [count] requested
      results.add(next);
      cursor = next;
    }

    return results;
  }

  /// Returns the single next occurrence after [after], or null if the series
  /// has ended.
  DateTime? nextOccurrence(RecurrenceRule rule, {DateTime? after}) {
    final list = nextOccurrences(rule, after: after, count: 1);
    return list.isEmpty ? null : list.first;
  }

  /// Human-readable label for a recurrence rule, e.g. "Every 2 weeks on Mon, Wed".
  String label(RecurrenceRule rule) {
    final intervalStr = rule.interval == 1 ? '' : 'every ${rule.interval} ';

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

  // ── Core computation ──────────────────────────────────────────────────────

  DateTime? _nextAfter(RecurrenceRule rule, DateTime after) {
    switch (rule.frequency) {
      case 'daily':
        return _nextDaily(rule, after);
      case 'weekly':
        return _nextWeekly(rule, after);
      case 'monthly':
        return _nextMonthly(rule, after);
      default:
        return null;
    }
  }

  DateTime _nextDaily(RecurrenceRule rule, DateTime after) {
    // Add interval days, preserving time-of-day
    return DateTime(
      after.year,
      after.month,
      after.day + rule.interval,
      after.hour,
      after.minute,
    );
  }

  DateTime? _nextWeekly(RecurrenceRule rule, DateTime after) {
    final targetDays = rule.daysOfWeek ?? [];

    if (targetDays.isEmpty) {
      // No specific days — just add interval weeks
      return after.add(Duration(days: 7 * rule.interval));
    }

    // Map day abbreviations to weekday integers (1 = Mon … 7 = Sun)
    final targetWeekdays = targetDays
        .map(_dayAbbrevToWeekday)
        .whereType<int>()
        .toSet();

    // Search forward up to (interval * 7) days for the next matching weekday
    for (var i = 1; i <= 7 * rule.interval + 7; i++) {
      final candidate = after.add(Duration(days: i));
      if (targetWeekdays.contains(candidate.weekday)) {
        // Make sure we haven't overshot by more than one interval's worth of weeks
        return candidate;
      }
    }
    return null;
  }

  DateTime? _nextMonthly(RecurrenceRule rule, DateTime after) {
    // Specific day of month (e.g. 15th of every month)
    if (rule.dayOfMonth != null) {
      return _nextMonthlyByDay(rule, after);
    }

    // Relative day (e.g. last Friday of every month)
    if (rule.weekOfMonth != null &&
        rule.daysOfWeek != null &&
        rule.daysOfWeek!.isNotEmpty) {
      return _nextMonthlyByWeekday(rule, after);
    }

    // Fallback: same day next interval months
    return DateTime(
      after.year,
      after.month + rule.interval,
      after.day,
      after.hour,
      after.minute,
    );
  }

  DateTime? _nextMonthlyByDay(RecurrenceRule rule, DateTime after) {
    final targetDay = rule.dayOfMonth!;
    var month = after.month;
    var year  = after.year;

    for (var attempt = 0; attempt < 24; attempt++) {
      month += rule.interval;
      while (month > 12) {
        month -= 12;
        year++;
      }

      final daysInMonth = DateTime(year, month + 1, 0).day;
      if (targetDay <= daysInMonth) {
        final candidate = DateTime(year, month, targetDay, after.hour, after.minute);
        if (candidate.isAfter(after)) return candidate;
      }
    }
    return null;
  }

  DateTime? _nextMonthlyByWeekday(RecurrenceRule rule, DateTime after) {
    final weekOfMonth = rule.weekOfMonth!; // -1 = last, 1 = first, 2 = second, etc.
    final targetWeekday = _dayAbbrevToWeekday(rule.daysOfWeek!.first);
    if (targetWeekday == null) return null;

    var month = after.month;
    var year  = after.year;

    for (var attempt = 0; attempt < 24; attempt++) {
      month += rule.interval;
      while (month > 12) {
        month -= 12;
        year++;
      }

      DateTime? candidate;
      if (weekOfMonth == -1) {
        candidate = _lastWeekdayInMonth(year, month, targetWeekday);
      } else {
        candidate = _nthWeekdayInMonth(year, month, weekOfMonth, targetWeekday);
      }

      if (candidate != null && candidate.isAfter(after)) return candidate;
    }
    return null;
  }

  // ── Date helpers ──────────────────────────────────────────────────────────

  /// Returns the last occurrence of [weekday] in the given month.
  DateTime? _lastWeekdayInMonth(int year, int month, int weekday) {
    final lastDay = DateTime(year, month + 1, 0);
    for (var d = lastDay; d.month == month; d = d.subtract(const Duration(days: 1))) {
      if (d.weekday == weekday) return d;
    }
    return null;
  }

  /// Returns the [nth] occurrence of [weekday] in the given month (1-indexed).
  DateTime? _nthWeekdayInMonth(int year, int month, int nth, int weekday) {
    var count = 0;
    for (var day = 1; day <= 31; day++) {
      final d = DateTime(year, month, day);
      if (d.month != month) break;
      if (d.weekday == weekday) {
        count++;
        if (count == nth) return d;
      }
    }
    return null;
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