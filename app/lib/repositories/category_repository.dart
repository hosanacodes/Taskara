import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/database/tables/categories_table.dart';
import 'package:taskara/models/category.dart';

const _uuid = Uuid();

/// Repository for all category-related data operations.
///
/// Categories are user-defined named + coloured groups.
/// Every write is enqueued for backend sync.
class CategoryRepository {
  final AppDatabase _db;

  CategoryRepository(this._db);

  // ── Private helpers ───────────────────────────────────────────────────────

  int get _now => DateTime.now().millisecondsSinceEpoch;

  Future<void> _enqueue(
      String entityId, String operation, Map<String, dynamic> payload) async {
    await _db.into(_db.syncQueueTable).insert(
      SyncQueueTableCompanion(
        id: Value(_uuid.v4()),
        entityType: const Value('category'),
        entityId: Value(entityId),
        operation: Value(operation),
        payload: Value(jsonEncode(payload)),
        createdAt: Value(_now),
        attempts: const Value(0),
      ),
    );
  }

  // ── Streams ───────────────────────────────────────────────────────────────

  /// Stream of [userId]'s non-deleted categories.
  /// Watched by the category provider — used in Settings and task form.
  Stream<List<Category>> watchAllCategories(String userId) {
    return _db.categoriesDao
        .watchAllCategories(userId)
        .map((rows) => rows.map(Category.fromRow).toList());
  }

  // ── One-shot reads ────────────────────────────────────────────────────────

  /// Get [userId]'s non-deleted categories — used when building task cards.
  Future<List<Category>> getAllCategories(String userId) async {
    final rows = await _db.categoriesDao.getAllCategories(userId);
    return rows.map(Category.fromRow).toList();
  }

  /// Get a single category by ID.
  Future<Category?> getCategoryById(String id) async {
    final row = await _db.categoriesDao.getCategoryById(id);
    if (row == null) return null;
    return Category.fromRow(row);
  }

  // ── Writes ────────────────────────────────────────────────────────────────

  /// Create a new category and enqueue for sync.
  Future<Category> createCategory({
    required String userId,
    required String name,
    required String colour,
  }) async {
    final id = _uuid.v4();
    final now = _now;

    final companion = CategoriesTableCompanion(
      id: Value(id),
      userId: Value(userId),
      name: Value(name),
      colour: Value(colour),
      createdAt: Value(now),
      updatedAt: Value(now),
    );

    await _db.categoriesDao.insertCategory(companion);

    final category = Category(
      id: id,
      userId: userId,
      name: name,
      colour: colour,
      createdAt: DateTime.fromMillisecondsSinceEpoch(now),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(now),
    );

    await _enqueue(id, 'create', category.toJson());
    return category;
  }

  /// Update a category's name or colour and enqueue for sync.
  Future<Category> updateCategory(Category category) async {
    final now = _now;

    final companion = CategoriesTableCompanion(
      id: Value(category.id),
      userId: Value(category.userId),
      name: Value(category.name),
      colour: Value(category.colour),
      createdAt: Value(category.createdAt.millisecondsSinceEpoch),
      updatedAt: Value(now),
    );

    await _db.categoriesDao.updateCategory(companion);

    final updated = category.copyWith(
        updatedAt: DateTime.fromMillisecondsSinceEpoch(now));
    await _enqueue(category.id, 'update', updated.toJson());
    return updated;
  }

  /// Soft-delete a category and enqueue for sync.
  Future<void> deleteCategory(String id) async {
    final now = _now;
    await _db.categoriesDao.softDeleteCategory(id, now);
    await _enqueue(id, 'delete', {'id': id});
  }
}