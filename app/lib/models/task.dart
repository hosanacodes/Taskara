import 'package:taskara/database/app_database.dart';
import 'tag.dart';
import 'subtask.dart';
import 'recurrence_rule.dart';

/// The longest reminder lead the server accepts: a week, in minutes.
const int maxReminderMins = 7 * 24 * 60;

/// [value] as a reminder lead in minutes: an integer from 1 to
/// [maxReminderMins], else null. What a server sends is read through this, so
/// a bad value means no reminder instead of an error.
int? validReminderMins(Object? value) {
  if (value is! int || value < 1 || value > maxReminderMins) return null;
  return value;
}

class Task {
  final String id;
  final String userId;
  final String title;
  final String? description;
  final String status;
  final String priority;

  /// 'task' or 'event'.
  final String kind;
  final DateTime? startAt;
  final DateTime? dueAt;

  /// When an event ends.
  final DateTime? endAt;

  /// Whether this is stored as an all-day event. [isAllDay] follows it for an
  /// event and goes by the due time for a task.
  final bool eventAllDay;
  final String? location;
  final int? durationMins;

  /// Minutes before the start that the user is reminded; null for no
  /// reminder.
  final int? reminderMins;
  final String? categoryId;
  final String? recurrenceId;
  final bool isRecurring;
  final DateTime? completedAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final List<Tag> tags;
  final List<Subtask> subtasks;
  final RecurrenceRule? recurrence;

  const Task({
    required this.id,
    required this.userId,
    required this.title,
    this.description,
    required this.status,
    required this.priority,
    this.kind = 'task',
    this.startAt,
    this.dueAt,
    this.endAt,
    this.eventAllDay = false,
    this.location,
    this.durationMins,
    this.reminderMins,
    this.categoryId,
    this.recurrenceId,
    required this.isRecurring,
    this.completedAt,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.tags = const [],
    this.subtasks = const [],
    this.recurrence,
  });

  // ── Convenience getters ───────────────────────────────────────────────────

  bool get isPending => status == 'pending';
  bool get isOngoing => status == 'ongoing';
  bool get isDone    => status == 'done';
  bool get isEvent   => kind == 'event';

  /// A task due at exactly local 00:00 has a due day but no due time. An event
  /// goes by [eventAllDay] instead.
  bool get isAllDay {
    if (isEvent) return eventAllDay;
    final due = dueAt?.toLocal();
    if (due == null) return false;
    return due.hour == 0 &&
        due.minute == 0 &&
        due.second == 0 &&
        due.millisecond == 0 &&
        due.microsecond == 0;
  }

  /// An all-day task is overdue once its due day has ended; a timed task once
  /// its due time has passed. Done tasks and events are never overdue.
  bool get isOverdue {
    if (isEvent || isDone || dueAt == null) return false;
    final now = DateTime.now();
    if (!isAllDay) return dueAt!.isBefore(now);
    final due = dueAt!.toLocal();
    return due.isBefore(DateTime(now.year, now.month, now.day));
  }

  /// The moment an event is over, in local time: a timed one's end, or its
  /// start when it has none; the midnight after an all-day one's last day. Null
  /// for a task.
  DateTime? get eventOverAt {
    final end = (endAt ?? dueAt)?.toLocal();
    if (!isEvent || end == null) return null;
    return eventAllDay ? DateTime(end.year, end.month, end.day + 1) : end;
  }

  /// Whether an event is over at [now]. Never for a task.
  bool hasEnded(DateTime now) {
    final over = eventOverAt;
    return over != null && !now.isBefore(over);
  }

  int get daysOverdue {
    if (!isOverdue) return 0;
    return DateTime.now().difference(dueAt!).inDays;
  }

  /// The first day this task appears on the calendar.
  /// For pending/ongoing: startAt if set, otherwise createdAt.
  DateTime get originDate => startAt ?? createdAt;

  /// Returns true if this pending task has rolled over to [viewDay].
  ///
  /// A task rolls over when the viewing day is strictly after the origin
  /// date — the task was not completed on its original day and has carried
  /// forward. The UI renders a ↩ rollover indicator in this case.
  bool isRolledOver(DateTime viewDay) {
    if (!isPending) return false;
    final origin = DateTime(originDate.year, originDate.month, originDate.day);
    final view   = DateTime(viewDay.year,    viewDay.month,    viewDay.day);
    return view.isAfter(origin);
  }

  /// Returns true if this ongoing task has passed its due date.
  ///
  /// Distinct from [isOverdue] (which fires for all statuses) — this is
  /// specifically for ongoing tasks so the UI can apply a warning-amber
  /// treatment instead of the standard overdue-red.
  bool get isOngoingPastDue {
    if (!isOngoing || dueAt == null) return false;
    return dueAt!.isBefore(DateTime.now());
  }

  // ── fromRow ───────────────────────────────────────────────────────────────

  factory Task.fromRow(
    TaskRow row, {
    List<Tag> tags = const [],
    List<Subtask> subtasks = const [],
    RecurrenceRule? recurrence,
  }) {
    return Task(
      id: row.id,
      userId: row.userId,
      title: row.title,
      description: row.description,
      status: row.status,
      priority: row.priority,
      kind: row.kind,
      startAt: row.startAt != null
          ? DateTime.fromMillisecondsSinceEpoch(row.startAt!)
          : null,
      dueAt: row.dueAt != null
          ? DateTime.fromMillisecondsSinceEpoch(row.dueAt!)
          : null,
      endAt: row.endAt != null
          ? DateTime.fromMillisecondsSinceEpoch(row.endAt!)
          : null,
      eventAllDay: row.isAllDay,
      location: row.location,
      durationMins: row.durationMins,
      reminderMins: row.reminderMins,
      categoryId: row.categoryId,
      recurrenceId: row.recurrenceId,
      isRecurring: row.isRecurring,
      completedAt: row.completedAt != null
          ? DateTime.fromMillisecondsSinceEpoch(row.completedAt!)
          : null,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt),
      deletedAt: row.deletedAt != null
          ? DateTime.fromMillisecondsSinceEpoch(row.deletedAt!)
          : null,
      tags: tags,
      subtasks: subtasks,
      recurrence: recurrence,
    );
  }

  // ── fromJson ──────────────────────────────────────────────────────────────

  factory Task.fromJson(Map<String, dynamic> json) {
    return Task(
      id: json['id'] as String,
      userId: json['user_id'] as String? ?? '',
      title: json['title'] as String,
      description: json['description'] as String?,
      status: json['status'] as String? ?? 'pending',
      priority: json['priority'] as String? ?? 'medium',
      kind: json['kind'] as String? ?? 'task',
      startAt: json['start_at'] != null
          ? DateTime.parse(json['start_at'] as String)
          : null,
      dueAt: json['due_at'] != null
          ? DateTime.parse(json['due_at'] as String)
          : null,
      endAt: json['end_at'] != null
          ? DateTime.parse(json['end_at'] as String)
          : null,
      eventAllDay: json['is_all_day'] as bool? ?? false,
      location: json['location'] as String?,
      durationMins: json['duration_mins'] as int?,
      reminderMins: validReminderMins(json['reminder_mins']),
      categoryId: json['category_id'] as String?,
      recurrenceId: json['recurrence_id'] as String?,
      isRecurring: json['is_recurring'] as bool? ?? false,
      completedAt: json['completed_at'] != null
          ? DateTime.parse(json['completed_at'] as String)
          : null,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      tags: (json['tags'] as List<dynamic>?)
              ?.map((t) => Tag.fromJson(t as Map<String, dynamic>))
              .toList() ??
          [],
      subtasks: (json['subtasks'] as List<dynamic>?)
              ?.map((s) => Subtask.fromJson(s as Map<String, dynamic>))
              .toList() ??
          [],
      recurrence: json['recurrence'] != null
          ? RecurrenceRule.fromJson(json['recurrence'] as Map<String, dynamic>)
          : null,
    );
  }

  // ── toJson ────────────────────────────────────────────────────────────────

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'title': title,
      'description': description,
      'status': status,
      'priority': priority,
      'kind': kind,
      // Times go to the server in UTC with a zone marker.
      'start_at': startAt?.toUtc().toIso8601String(),
      'due_at': dueAt?.toUtc().toIso8601String(),
      'end_at': endAt?.toUtc().toIso8601String(),
      'is_all_day': eventAllDay,
      'location': location,
      'duration_mins': durationMins,
      // Always sent, so that no reminder reaches the server as a null.
      'reminder_mins': reminderMins,
      'category_id': categoryId,
      'recurrence_id': recurrenceId,
      'is_recurring': isRecurring,
      'completed_at': completedAt?.toUtc().toIso8601String(),
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'tags': tags.map((t) => t.toJson()).toList(),
    };
  }

  // ── copyWith ──────────────────────────────────────────────────────────────

  Task copyWith({
    String? id,
    String? userId,
    String? title,
    String? description,
    String? status,
    String? priority,
    String? kind,
    DateTime? startAt,
    DateTime? dueAt,
    DateTime? endAt,
    bool? eventAllDay,
    String? location,
    int? durationMins,
    int? reminderMins,
    String? categoryId,
    String? recurrenceId,
    bool? isRecurring,
    DateTime? completedAt,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    List<Tag>? tags,
    List<Subtask>? subtasks,
    RecurrenceRule? recurrence,
  }) {
    return Task(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      description: description ?? this.description,
      status: status ?? this.status,
      priority: priority ?? this.priority,
      kind: kind ?? this.kind,
      startAt: startAt ?? this.startAt,
      dueAt: dueAt ?? this.dueAt,
      endAt: endAt ?? this.endAt,
      eventAllDay: eventAllDay ?? this.eventAllDay,
      location: location ?? this.location,
      durationMins: durationMins ?? this.durationMins,
      reminderMins: reminderMins ?? this.reminderMins,
      categoryId: categoryId ?? this.categoryId,
      recurrenceId: recurrenceId ?? this.recurrenceId,
      isRecurring: isRecurring ?? this.isRecurring,
      completedAt: completedAt ?? this.completedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      tags: tags ?? this.tags,
      subtasks: subtasks ?? this.subtasks,
      recurrence: recurrence ?? this.recurrence,
    );
  }

  @override
  String toString() => 'Task(id: $id, title: $title, status: $status)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Task && other.id == id;

  @override
  int get hashCode => id.hashCode;
}