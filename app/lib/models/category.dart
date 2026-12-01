import 'package:flutter/material.dart';
import 'package:taskara/database/app_database.dart';

/// App-level Category model — used by providers, repositories, and screens.
///
/// Fields mirror the backend Category model and CategoryResponse schema.
class Category {
  final String id;
  final String userId;
  final String name;

  /// Hex colour string e.g. '#FF6B6B' — mirrors backend colour field.
  final String colour;

  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  const Category({
    required this.id,
    required this.userId,
    required this.name,
    required this.colour,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  // ── Convenience getter ────────────────────────────────────────────────────

  /// Parses the hex colour string into a Flutter Color.
  /// Used by widgets to render category chips and task card accents.
  Color get flutterColor {
    final hex = colour.replaceAll('#', '');
    return Color(int.parse('FF$hex', radix: 16));
  }

  // ── fromRow ───────────────────────────────────────────────────────────────

  factory Category.fromRow(CategoryRow row) {
    return Category(
      id: row.id,
      userId: row.userId,
      name: row.name,
      colour: row.colour,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt),
      deletedAt: row.deletedAt != null
          ? DateTime.fromMillisecondsSinceEpoch(row.deletedAt!)
          : null,
    );
  }

  // ── fromJson ──────────────────────────────────────────────────────────────

  factory Category.fromJson(Map<String, dynamic> json) {
    return Category(
      id: json['id'] as String,
      userId: json['user_id'] as String? ?? '',
      name: json['name'] as String,
      colour: json['colour'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  // ── toJson ────────────────────────────────────────────────────────────────

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'name': name,
      'colour': colour,
      // Times go to the server in UTC with a zone marker.
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  // ── copyWith ──────────────────────────────────────────────────────────────

  Category copyWith({
    String? id,
    String? userId,
    String? name,
    String? colour,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) {
    return Category(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      colour: colour ?? this.colour,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  @override
  String toString() => 'Category(id: $id, name: $name, colour: $colour)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Category && other.id == id;

  @override
  int get hashCode => id.hashCode;
}