import 'package:taskara/database/app_database.dart';

/// App-level Subtask model — used by providers, repositories, and screens.
///
/// Fields mirror the backend Subtask model and SubtaskResponse schema.
/// Subtasks are checklist items that live inside a parent task.
class Subtask {
  final String id;
  final String taskId;
  final String title;
  final bool isDone;

  /// Display order — used to sort the checklist and support drag reorder.
  final int position;

  final DateTime createdAt;
  final DateTime updatedAt;

  /// Set when the sub-task was deleted; the row is kept so the deletion syncs.
  final DateTime? deletedAt;

  const Subtask({
    required this.id,
    required this.taskId,
    required this.title,
    required this.isDone,
    required this.position,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  // ── fromRow ───────────────────────────────────────────────────────────────

  factory Subtask.fromRow(SubtaskRow row) {
    return Subtask(
      id: row.id,
      taskId: row.taskId,
      title: row.title,
      isDone: row.isDone,
      position: row.position,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt),
      deletedAt: row.deletedAt != null
          ? DateTime.fromMillisecondsSinceEpoch(row.deletedAt!)
          : null,
    );
  }

  // ── fromJson ──────────────────────────────────────────────────────────────

  factory Subtask.fromJson(Map<String, dynamic> json) {
    return Subtask(
      id: json['id'] as String,
      taskId: json['task_id'] as String,
      title: json['title'] as String,
      isDone: json['is_done'] as bool? ?? false,
      position: json['position'] as int? ?? 0,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      deletedAt: json['deleted_at'] != null
          ? DateTime.parse(json['deleted_at'] as String)
          : null,
    );
  }

  // ── toJson ────────────────────────────────────────────────────────────────

  /// The whole row as the sync push sends it. A deletion travels as the
  /// queue item's operation, not as a key here.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'task_id': taskId,
      'title': title,
      'is_done': isDone,
      'position': position,
      // Times go to the server in UTC with a zone marker.
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  // ── copyWith ──────────────────────────────────────────────────────────────

  Subtask copyWith({
    String? id,
    String? taskId,
    String? title,
    bool? isDone,
    int? position,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) {
    return Subtask(
      id: id ?? this.id,
      taskId: taskId ?? this.taskId,
      title: title ?? this.title,
      isDone: isDone ?? this.isDone,
      position: position ?? this.position,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  @override
  String toString() =>
      'Subtask(id: $id, title: $title, isDone: $isDone, position: $position)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Subtask && other.id == id;

  @override
  int get hashCode => id.hashCode;
}