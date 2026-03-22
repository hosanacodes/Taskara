import 'package:taskara/database/tables/tags_table.dart';

/// App-level Tag model — used by providers, repositories, and screens.
///
/// Fields mirror the backend Tag model and TagResponse schema.
/// Tags are simple — just an ID and a name. The task↔tag relationship
/// is managed via the task_tags junction table.
class Tag {
  final String id;
  final String userId;
  final String name;

  const Tag({
    required this.id,
    required this.userId,
    required this.name,
  });

  // ── fromRow ───────────────────────────────────────────────────────────────

  factory Tag.fromRow(TagRow row) {
    return Tag(
      id: row.id,
      userId: row.userId,
      name: row.name,
    );
  }

  // ── fromJson ──────────────────────────────────────────────────────────────

  factory Tag.fromJson(Map<String, dynamic> json) {
    return Tag(
      id: json['id'] as String,
      userId: json['user_id'] as String? ?? '',
      name: json['name'] as String,
    );
  }

  // ── toJson ────────────────────────────────────────────────────────────────

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'name': name,
    };
  }

  // ── copyWith ──────────────────────────────────────────────────────────────

  Tag copyWith({
    String? id,
    String? userId,
    String? name,
  }) {
    return Tag(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      name: name ?? this.name,
    );
  }

  @override
  String toString() => 'Tag(id: $id, name: $name)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Tag && other.id == id;

  @override
  int get hashCode => id.hashCode;
}