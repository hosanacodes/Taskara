import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/database/tables/categories_table.dart';
import 'package:taskara/models/category.dart';

const _uuid = Uuid();

/// The categories a guest starts with. The server gives a new account the
/// same five, so a guest's merge into them by name when the guest signs up.
const List<({String name, String colour, String icon})> defaultCategories = [
  (name: 'Work', colour: '#4F52E8', icon: 'checklist'),
  (name: 'Health', colour: '#34C27A', icon: 'ring'),
  (name: 'Personal', colour: '#F59E0B', icon: 'cards'),
  (name: 'Finance', colour: '#14B8A6', icon: 'columns'),
  (name: 'Home', colour: '#A855F7', icon: 'grid'),
];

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
    String? icon,
  }) async {
    final id = _uuid.v4();
    final now = _now;

    final companion = CategoriesTableCompanion(
      id: Value(id),
      userId: Value(userId),
      name: Value(name),
      colour: Value(colour),
      icon: Value(icon),
      createdAt: Value(now),
      updatedAt: Value(now),
    );

    final category = Category(
      id: id,
      userId: userId,
      name: name,
      colour: colour,
      icon: icon,
      createdAt: DateTime.fromMillisecondsSinceEpoch(now),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(now),
    );

    await _db.transaction(() async {
      await _db.categoriesDao.insertCategory(companion);
      await _enqueue(id, 'create', category.toJson());
    });
    return category;
  }

  /// Create the categories a guest starts with that [userId] does not have
  /// yet, all or none of them. A name is taken, ignoring case and surrounding
  /// spaces, even by a deleted category, so running this again adds nothing.
  Future<void> createDefaultCategories(String userId) {
    String nameKey(String name) => name.trim().toLowerCase();

    // The read is inside the transaction: a second call started meanwhile
    // waits, then sees what the first one created.
    return _db.transaction(() async {
      final taken = {
        for (final row in await _db.categoriesDao.getCategoriesOwnedBy(userId))
          nameKey(row.name),
      };
      for (final (:name, :colour, :icon) in defaultCategories) {
        if (taken.contains(nameKey(name))) continue;
        await createCategory(
          userId: userId,
          name: name,
          colour: colour,
          icon: icon,
        );
      }
    });
  }

  /// Update a category's name, colour or icon and enqueue for sync.
  Future<Category> updateCategory(Category category) async {
    final now = _now;

    final companion = CategoriesTableCompanion(
      id: Value(category.id),
      userId: Value(category.userId),
      name: Value(category.name),
      colour: Value(category.colour),
      icon: Value(category.icon),
      createdAt: Value(category.createdAt.millisecondsSinceEpoch),
      updatedAt: Value(now),
    );

    final updated = category.copyWith(
        updatedAt: DateTime.fromMillisecondsSinceEpoch(now));
    await _db.transaction(() async {
      await _db.categoriesDao.updateCategory(companion);
      await _enqueue(category.id, 'update', updated.toJson());
    });
    return updated;
  }

  /// Soft-delete a category and enqueue for sync.
  Future<void> deleteCategory(String id) async {
    final now = _now;
    await _db.transaction(() async {
      await _db.categoriesDao.softDeleteCategory(id, now);
      await _enqueue(id, 'delete', {'id': id});
    });
  }
}