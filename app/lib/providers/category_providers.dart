import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskara/models/category.dart';
import 'package:taskara/repositories/category_repository.dart';
import 'auth_providers.dart';
import 'task_providers.dart';

// ── Repository provider ───────────────────────────────────────────────────────

/// CategoryRepository instance — depends on the shared database.
final categoryRepositoryProvider = Provider<CategoryRepository>((ref) {
  return CategoryRepository(ref.read(appDatabaseProvider));
});

// ── Stream providers ──────────────────────────────────────────────────────────

/// Stream of the current user's non-deleted categories, alphabetically sorted.
/// Watched by the task form category picker, the Settings page,
/// and any widget that renders category chips.
final categoriesProvider = StreamProvider<List<Category>>((ref) {
  final userId = ref.watch(currentUserIdProvider) ?? 'guest';
  return ref.watch(categoryRepositoryProvider).watchAllCategories(userId);
});

/// Get a single category by ID — used to resolve a task's categoryId
/// when rendering task cards and task detail.
/// Returns null if the category has been deleted.
final categoryByIdProvider =
    FutureProvider.family<Category?, String>((ref, categoryId) {
  return ref.read(categoryRepositoryProvider).getCategoryById(categoryId);
});

// ── Action notifier ───────────────────────────────────────────────────────────

/// Handles all category write operations — create, update, delete.
class CategoryNotifier extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  CategoryRepository get _repo => ref.read(categoryRepositoryProvider);

  /// Create a new category.
  Future<Category> createCategory({
    required String userId,
    required String name,
    required String colour,
    String? icon,
  }) {
    return _repo.createCategory(
      userId: userId,
      name: name,
      colour: colour,
      icon: icon,
    );
  }

  /// Update a category's name, colour or icon.
  Future<Category> updateCategory(Category category) {
    return _repo.updateCategory(category);
  }

  /// Soft-delete a category.
  /// Tasks that reference it retain the category_id but the
  /// category won't appear in pickers after deletion.
  Future<void> deleteCategory(String categoryId) {
    return _repo.deleteCategory(categoryId);
  }
}

/// The category notifier — the Settings page's Categories screen uses this
/// to manage categories.
final categoryNotifierProvider =
    AsyncNotifierProvider<CategoryNotifier, void>(CategoryNotifier.new);