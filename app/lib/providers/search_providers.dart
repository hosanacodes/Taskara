import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskara/models/category.dart';
import 'package:taskara/models/search_data.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/providers/auth_providers.dart';
import 'package:taskara/providers/category_providers.dart';
import 'package:taskara/providers/task_providers.dart';

// ── Current user helper ───────────────────────────────────────────────────────

/// The active userId, or 'guest' when nobody is signed in.
String _userId(Ref ref) => ref.watch(currentUserIdProvider) ?? 'guest';

// ── Tasks ─────────────────────────────────────────────────────────────────────

/// Every non-deleted task and event of the current user, any status, without tags,
/// sub-tasks or repeat rules. Emits again whenever a task changes.
final allTasksProvider = StreamProvider<List<Task>>((ref) {
  return ref.watch(taskRepositoryProvider).watchAllTasks(_userId(ref));
});

// ── Criteria ──────────────────────────────────────────────────────────────────

/// Holds what the Search page asks for. It outlives the page, so a search is
/// still there on coming back to the tab.
class SearchCriteriaNotifier extends Notifier<SearchCriteria> {
  @override
  SearchCriteria build() => const SearchCriteria();

  /// Replaces everything at once, as the filter sheet does on "Show N tasks".
  void set(SearchCriteria criteria) => state = criteria;

  void setQuery(String query) => state = state.withQuery(query);

  /// Null closes the open tile.
  void setScope(SearchScope? scope) => state = state.withScope(scope);

  void toggleStatus(String status) => state = state.toggleStatus(status);

  void togglePriority(String priority) =>
      state = state.togglePriority(priority);

  void toggleCategory(String categoryId) =>
      state = state.toggleCategory(categoryId);

  void setSort(SearchSort sort) => state = state.withSort(sort);

  /// No filter and the usual order; the query and the open tile are kept.
  void clearFilters() => state = state.clearFilters();

  /// Back to nothing asked for.
  void reset() => state = const SearchCriteria();
}

final searchCriteriaProvider =
    NotifierProvider<SearchCriteriaNotifier, SearchCriteria>(
        SearchCriteriaNotifier.new);

// ── Derived data ──────────────────────────────────────────────────────────────

/// What [build] makes of the user's tasks and the ids of the categories that
/// still exist, once both have loaded. An error of either is passed on.
AsyncValue<T> _fromTasks<T>(
  Ref ref,
  T Function(List<Task> tasks, Set<String> liveCategoryIds) build,
) {
  final tasks = ref.watch(allTasksProvider);
  final categories = ref.watch(categoriesProvider);

  for (final source in <AsyncValue<Object>>[tasks, categories]) {
    if (source.hasError) {
      return AsyncError(source.error!, source.stackTrace!);
    }
  }
  final taskList = tasks.value;
  final categoryList = categories.value;
  if (taskList == null || categoryList == null) {
    return const AsyncLoading();
  }
  return AsyncData(build(
    taskList,
    {for (final Category category in categoryList) category.id},
  ));
}

/// The number on each Search tile. Recalculated when tasks or categories
/// change.
final searchCountsProvider = Provider<AsyncValue<SearchCounts>>((ref) {
  return _fromTasks(ref, searchCounts);
});

/// The tasks and events the current criteria ask for, in order. Recalculated
/// when they, the categories or the criteria change, and when the clock moves.
final searchListProvider = Provider<AsyncValue<List<Task>>>((ref) {
  final criteria = ref.watch(searchCriteriaProvider);
  final now = ref.watch(dashboardClockProvider);
  return _fromTasks(
    ref,
    (tasks, liveCategoryIds) =>
        searchResults(tasks, criteria, liveCategoryIds, now: now),
  );
});

/// How many tasks the given criteria would list, or events in the Events tile,
/// whatever the current criteria are: the filter sheet's "Show N tasks" for
/// choices not yet applied.
final searchResultCountProvider =
    Provider.autoDispose.family<AsyncValue<int>, SearchCriteria>(
        (ref, criteria) {
  final now = ref.watch(dashboardClockProvider);
  final events = criteria.scope is EventsScope;
  return _fromTasks(
    ref,
    (tasks, liveCategoryIds) =>
        searchResults(tasks, criteria, liveCategoryIds, now: now)
            .where((task) => task.isEvent == events)
            .length,
  );
});
