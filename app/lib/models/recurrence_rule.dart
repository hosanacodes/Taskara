import 'dart:convert';
import 'package:taskara/database/app_database.dart';

/// App-level RecurrenceRule model — used by providers, repositories, and screens.
///
/// Fields mirror the backend RecurrenceRule model and RecurrenceRuleResponse schema.
///
/// Note on daysOfWeek: PostgreSQL stores this as a String array.
/// SQLite stores it as a JSON string e.g. '["mon","wed"]'.
/// This model always exposes it as a List<String> — the conversion
/// happens in fromRow() and toJson().
class RecurrenceRule {
  final String id;
  final String userId;

  /// 'daily' | 'weekly' | 'monthly'
  final String frequency;

  /// Every N frequency units e.g. every 2 weeks
  final int interval;

  /// Days of week for weekly recurrence e.g. ['mon', 'wed']
  final List<String>? daysOfWeek;

  /// Day of month for monthly recurrence e.g. 15
  final int? dayOfMonth;

  /// Week of month for monthly recurrence e.g. -1 for last Friday
  final int? weekOfMonth;

  /// Stop recurring after this date
  final DateTime? endDate;

  /// Stop after N occurrences
  final int? maxCount;

  final DateTime createdAt;

  const RecurrenceRule({
    required this.id,
    required this.userId,
    required this.frequency,
    required this.interval,
    this.daysOfWeek,
    this.dayOfMonth,
    this.weekOfMonth,
    this.endDate,
    this.maxCount,
    required this.createdAt,
  });

  // ── Convenience getter ────────────────────────────────────────────────────

  /// Human-readable label for display in Task Detail and task cards.
  /// e.g. "Daily", "Every 2 weeks", "Monthly"
  String get label {
    switch (frequency) {
      case 'daily':
        return interval == 1 ? 'Daily' : 'Every $interval days';
      case 'weekly':
        if (interval == 1 && (daysOfWeek == null || daysOfWeek!.isEmpty)) {
          return 'Weekly';
        }
        if (daysOfWeek != null && daysOfWeek!.isNotEmpty) {
          final days = daysOfWeek!
              .map((d) => d[0].toUpperCase() + d.substring(1))
              .join(', ');
          return interval == 1 ? 'Weekly on $days' : 'Every $interval weeks on $days';
        }
        return 'Every $interval weeks';
      case 'monthly':
        return interval == 1 ? 'Monthly' : 'Every $interval months';
      default:
        return 'Recurring';
    }
  }

  // ── fromRow ───────────────────────────────────────────────────────────────

  factory RecurrenceRule.fromRow(RecurrenceRuleRow row) {
    // Parse JSON string back to List<String>
    List<String>? daysOfWeek;
    if (row.daysOfWeek != null) {
      final decoded = jsonDecode(row.daysOfWeek!) as List<dynamic>;
      daysOfWeek = decoded.cast<String>();
    }

    return RecurrenceRule(
      id: row.id,
      userId: row.userId,
      frequency: row.frequency,
      interval: row.interval,
      daysOfWeek: daysOfWeek,
      dayOfMonth: row.dayOfMonth,
      weekOfMonth: row.weekOfMonth,
      endDate: row.endDate != null
          ? DateTime.fromMillisecondsSinceEpoch(row.endDate!)
          : null,
      maxCount: row.maxCount,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt),
    );
  }

  // ── fromJson ──────────────────────────────────────────────────────────────

  factory RecurrenceRule.fromJson(Map<String, dynamic> json) {
    return RecurrenceRule(
      id: json['id'] as String,
      userId: json['user_id'] as String? ?? '',
      frequency: json['frequency'] as String,
      interval: json['interval'] as int? ?? 1,
      daysOfWeek: (json['days_of_week'] as List<dynamic>?)?.cast<String>(),
      dayOfMonth: json['day_of_month'] as int?,
      weekOfMonth: json['week_of_month'] as int?,
      // The server sends UTC; the app works in device-local time.
      endDate: json['end_date'] != null
          ? DateTime.parse(json['end_date'] as String).toLocal()
          : null,
      maxCount: json['max_count'] as int?,
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
    );
  }

  // ── toJson ────────────────────────────────────────────────────────────────

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'frequency': frequency,
      'interval': interval,
      'days_of_week': daysOfWeek,
      'day_of_month': dayOfMonth,
      'week_of_month': weekOfMonth,
      // Times go to the server in UTC with a zone marker.
      'end_date': endDate?.toUtc().toIso8601String(),
      'max_count': maxCount,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }

  // ── copyWith ──────────────────────────────────────────────────────────────

  RecurrenceRule copyWith({
    String? id,
    String? userId,
    String? frequency,
    int? interval,
    List<String>? daysOfWeek,
    int? dayOfMonth,
    int? weekOfMonth,
    DateTime? endDate,
    int? maxCount,
    DateTime? createdAt,
  }) {
    return RecurrenceRule(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      frequency: frequency ?? this.frequency,
      interval: interval ?? this.interval,
      daysOfWeek: daysOfWeek ?? this.daysOfWeek,
      dayOfMonth: dayOfMonth ?? this.dayOfMonth,
      weekOfMonth: weekOfMonth ?? this.weekOfMonth,
      endDate: endDate ?? this.endDate,
      maxCount: maxCount ?? this.maxCount,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  String toString() =>
      'RecurrenceRule(id: $id, frequency: $frequency, interval: $interval)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is RecurrenceRule && other.id == id;

  @override
  int get hashCode => id.hashCode;
}