import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/categories_table.dart';

part 'categories_dao.g.dart';

/// Data Access Object for categories.
///
/// Categories are user-defined named + coloured groups.
/// The Settings page's Categories screen manages them; tasks reference them by ID.
@DriftAccessor(tables: [CategoriesTable])
class CategoriesDao extends DatabaseAccessor<AppDatabase>
    with _$CategoriesDaoMixin {
  CategoriesDao(super.db);

  // ── Watches ───────────────────────────────────────────────────────────────

  /// Stream of [userId]'s non-deleted categories, alphabetically sorted.
  /// Watched by the category provider — rebuilds UI whenever categories change.
  Stream<List<CategoryRow>> watchAllCategories(String userId) {
    return (select(categoriesTable)
          ..where((c) => c.deletedAt.isNull() & c.userId.equals(userId))
          ..orderBy([(c) => OrderingTerm.asc(c.name)]))
        .watch();
  }

  // ── One-shot reads ────────────────────────────────────────────────────────

  /// Get [userId]'s non-deleted categories — used when building the task form category picker.
  Future<List<CategoryRow>> getAllCategories(String userId) {
    return (select(categoriesTable)
          ..where((c) => c.deletedAt.isNull() & c.userId.equals(userId))
          ..orderBy([(c) => OrderingTerm.asc(c.name)]))
        .get();
  }

  /// Get a single category by ID — used when rendering task cards.
  Future<CategoryRow?> getCategoryById(String id) {
    return (select(categoriesTable)
          ..where((c) => c.id.equals(id) & c.deletedAt.isNull()))
        .getSingleOrNull();
  }

  /// Get a single category by ID, deleted or not — used by sync.
  Future<CategoryRow?> getCategoryByIdIncludingDeleted(String id) {
    return (select(categoriesTable)..where((c) => c.id.equals(id)))
        .getSingleOrNull();
  }

  /// Every category row owned by [userId], deleted or not.
  Future<List<CategoryRow>> getCategoriesOwnedBy(String userId) {
    return (select(categoriesTable)..where((c) => c.userId.equals(userId)))
        .get();
  }

  // ── Writes ────────────────────────────────────────────────────────────────

  /// Insert a new category.
  Future<void> insertCategory(CategoriesTableCompanion category) {
    return into(categoriesTable).insert(category);
  }

  /// Update an existing category. Every column is written: one left out of
  /// [category] is set to null.
  Future<bool> updateCategory(CategoriesTableCompanion category) {
    return update(categoriesTable).replace(category);
  }

  /// Soft-delete a category — mirrors backend deleted_at pattern.
  /// Tasks that reference this category will retain the category_id
  /// but the category won't appear in pickers.
  Future<void> softDeleteCategory(String id, int deletedAt) {
    return (update(categoriesTable)..where((c) => c.id.equals(id))).write(
      CategoriesTableCompanion(
        deletedAt: Value(deletedAt),
        updatedAt: Value(deletedAt),
      ),
    );
  }

  /// Gives [userId] to every category row with an empty user_id.
  Future<int> assignOwnerToUnowned(String userId) {
    return (update(categoriesTable)..where((c) => c.userId.equals(''))).write(
      CategoriesTableCompanion(userId: Value(userId)),
    );
  }

  /// Moves every category row owned by [fromUserId] to [toUserId].
  Future<int> transferOwner(String fromUserId, String toUserId) {
    return (update(categoriesTable)..where((c) => c.userId.equals(fromUserId)))
        .write(CategoriesTableCompanion(userId: Value(toUserId)));
  }

  /// Removes every category row owned by [userId], deleted or not. Nothing is
  /// queued for sync.
  Future<int> deleteCategoriesOwnedBy(String userId) {
    return (delete(categoriesTable)..where((c) => c.userId.equals(userId)))
        .go();
  }

  /// Removes a category row locally. Nothing is queued for sync.
  Future<int> hardDeleteCategory(String id) {
    return (delete(categoriesTable)..where((c) => c.id.equals(id))).go();
  }
}