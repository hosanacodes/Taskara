// The Search rules, as pure Dart: no database, provider or Flutter code.

import 'calendar_data.dart';
import 'dashboard_data.dart' show todayEventText;
import 'task.dart';
import 'task_detail_data.dart' show detailEventWhen;

/// The order of a search's results.
enum SearchSort { dueDate, priority, created, aToZ }

/// The tile a search was opened from: what the list is narrowed to before any
/// query or filter.
sealed class SearchScope {
  const SearchScope();
}

/// Every task.
final class AllTasksScope extends SearchScope {
  const AllTasksScope();

  @override
  bool operator ==(Object other) => other is AllTasksScope;

  @override
  int get hashCode => (AllTasksScope).hashCode;

  @override
  String toString() => 'AllTasksScope()';
}

/// Every event, and no task. The other scopes hold tasks only.
final class EventsScope extends SearchScope {
  const EventsScope();

  @override
  bool operator ==(Object other) => other is EventsScope;

  @override
  int get hashCode => (EventsScope).hashCode;

  @override
  String toString() => 'EventsScope()';
}

/// The tasks of one status: 'pending', 'ongoing' or 'done'.
final class StatusScope extends SearchScope {
  const StatusScope(this.status);

  final String status;

  @override
  bool operator ==(Object other) =>
      other is StatusScope && other.status == status;

  @override
  int get hashCode => Object.hash(StatusScope, status);

  @override
  String toString() => 'StatusScope($status)';
}

/// The tasks of the category with this id.
final class CategoryScope extends SearchScope {
  const CategoryScope(this.categoryId);

  final String categoryId;

  @override
  bool operator ==(Object other) =>
      other is CategoryScope && other.categoryId == categoryId;

  @override
  int get hashCode => Object.hash(CategoryScope, categoryId);

  @override
  String toString() => 'CategoryScope($categoryId)';
}

/// The tasks with no category, or with one that was deleted.
final class NoCategoryScope extends SearchScope {
  const NoCategoryScope();

  @override
  bool operator ==(Object other) => other is NoCategoryScope;

  @override
  int get hashCode => (NoCategoryScope).hashCode;

  @override
  String toString() => 'NoCategoryScope()';
}

/// Marks an argument of [SearchCriteria._copy] that was not given.
const Object _unset = Object();

/// What a search asks for: the typed words, the tile it was opened from, the
/// filters and the order. Never changed; each method gives a new one.
class SearchCriteria {
  const SearchCriteria({
    this.query = '',
    this.scope,
    this.statuses = const {},
    this.priorities = const {},
    this.categoryIds = const {},
    this.sort = SearchSort.dueDate,
  });

  /// As typed.
  final String query;

  /// Null when no tile is open.
  final SearchScope? scope;

  /// 'pending' | 'ongoing' | 'done'. Empty for any status.
  final Set<String> statuses;

  /// 'low' | 'medium' | 'high' | 'urgent'. Empty for any priority.
  final Set<String> priorities;

  /// Category ids. Empty for any category, or none.
  final Set<String> categoryIds;

  final SearchSort sort;

  /// [query] without the spaces around it: what titles are matched against.
  String get trimmedQuery => query.trim();

  /// Nothing is asked for yet, so the tiles show and not a list.
  bool get isBrowsing =>
      trimmedQuery.isEmpty &&
      scope == null &&
      statuses.isEmpty &&
      priorities.isEmpty &&
      categoryIds.isEmpty;

  /// How many of the filter sheet's groups are in use: one for each filter
  /// with a choice made, and one for an order other than by due date.
  int get filterCount =>
      (statuses.isEmpty ? 0 : 1) +
      (priorities.isEmpty ? 0 : 1) +
      (categoryIds.isEmpty ? 0 : 1) +
      (sort == SearchSort.dueDate ? 0 : 1);

  SearchCriteria withQuery(String query) => _copy(query: query);

  /// Null closes the open tile. An event has no status or priority, so the
  /// Events tile opens without those filters and not sorted by priority.
  SearchCriteria withScope(SearchScope? scope) {
    if (scope is! EventsScope) return _copy(scope: scope);
    return _copy(
      scope: scope,
      statuses: const {},
      priorities: const {},
      sort: sort == SearchSort.priority ? SearchSort.dueDate : sort,
    );
  }

  /// Adds [status] to the status filter, or takes it out when it is there.
  SearchCriteria toggleStatus(String status) =>
      _copy(statuses: _toggled(statuses, status));

  /// Adds [priority] to the priority filter, or takes it out.
  SearchCriteria togglePriority(String priority) =>
      _copy(priorities: _toggled(priorities, priority));

  /// Adds [categoryId] to the category filter, or takes it out.
  SearchCriteria toggleCategory(String categoryId) =>
      _copy(categoryIds: _toggled(categoryIds, categoryId));

  SearchCriteria withSort(SearchSort sort) => _copy(sort: sort);

  /// No filter and the usual order. The query and the open tile are kept.
  SearchCriteria clearFilters() => _copy(
        statuses: const {},
        priorities: const {},
        categoryIds: const {},
        sort: SearchSort.dueDate,
      );

  /// [scope] may be given as null, which clears it; left out, it is kept.
  SearchCriteria _copy({
    String? query,
    Object? scope = _unset,
    Set<String>? statuses,
    Set<String>? priorities,
    Set<String>? categoryIds,
    SearchSort? sort,
  }) {
    return SearchCriteria(
      query: query ?? this.query,
      scope: identical(scope, _unset) ? this.scope : scope as SearchScope?,
      statuses: statuses ?? this.statuses,
      priorities: priorities ?? this.priorities,
      categoryIds: categoryIds ?? this.categoryIds,
      sort: sort ?? this.sort,
    );
  }

  static Set<String> _toggled(Set<String> values, String value) {
    return Set.unmodifiable(
      values.contains(value)
          ? values.where((v) => v != value)
          : {...values, value},
    );
  }

  static bool _sameSet(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SearchCriteria &&
          other.query == query &&
          other.scope == scope &&
          other.sort == sort &&
          _sameSet(other.statuses, statuses) &&
          _sameSet(other.priorities, priorities) &&
          _sameSet(other.categoryIds, categoryIds);

  @override
  int get hashCode => Object.hash(
        query,
        scope,
        sort,
        Object.hashAllUnordered(statuses),
        Object.hashAllUnordered(priorities),
        Object.hashAllUnordered(categoryIds),
      );

  @override
  String toString() => 'SearchCriteria(query: $query, scope: $scope, '
      'statuses: $statuses, priorities: $priorities, '
      'categoryIds: $categoryIds, sort: $sort)';
}

/// How many tasks each Search tile stands for, and how many events the Events
/// tile does.
class SearchCounts {
  SearchCounts({
    required this.pending,
    required this.ongoing,
    required this.done,
    required this.all,
    required this.noCategory,
    required this.events,
    required Map<String, int> byCategory,
  }) : byCategory = Map.unmodifiable(byCategory);

  final int pending;
  final int ongoing;
  final int done;

  /// Every task: [pending] + [ongoing] + [done], and also the [byCategory]
  /// values + [noCategory].
  final int all;

  /// Tasks with no category, or with one that was deleted.
  final int noCategory;

  /// Every event. No other number counts them.
  final int events;

  /// By category id. Every live category is here, with 0 when it has no task.
  final Map<String, int> byCategory;
}

/// The status a task counts under: one that is not 'ongoing' or 'done' is
/// pending.
String _statusOf(Task task) => switch (task.status) {
      'ongoing' => 'ongoing',
      'done' => 'done',
      _ => 'pending',
    };

/// The priority a task counts under: one that is not 'low', 'high' or
/// 'urgent' is medium, as the task sheet labels it.
String _priorityOf(Task task) => switch (task.priority) {
      'low' => 'low',
      'high' => 'high',
      'urgent' => 'urgent',
      _ => 'medium',
    };

/// The id of the task's category, or null when it has none or its category
/// is not one of [liveCategoryIds]: a deleted category's tasks keep its id.
String? _categoryOf(Task task, Set<String> liveCategoryIds) {
  final id = task.categoryId;
  return id != null && liveCategoryIds.contains(id) ? id : null;
}

/// Counts [tasks], the user's non-deleted tasks and events, for the Search
/// tiles. Events have a number of their own and are in no other.
/// [liveCategoryIds] are the ids of the categories that still exist.
SearchCounts searchCounts(List<Task> tasks, Set<String> liveCategoryIds) {
  final events = tasks.where((t) => t.isEvent).length;
  tasks = tasks.where((t) => !t.isEvent).toList();

  var pending = 0;
  var ongoing = 0;
  var done = 0;
  var noCategory = 0;
  final byCategory = {for (final id in liveCategoryIds) id: 0};

  for (final task in tasks) {
    switch (_statusOf(task)) {
      case 'ongoing':
        ongoing++;
      case 'done':
        done++;
      default:
        pending++;
    }
    final category = _categoryOf(task, liveCategoryIds);
    if (category == null) {
      noCategory++;
    } else {
      byCategory[category] = byCategory[category]! + 1;
    }
  }

  return SearchCounts(
    pending: pending,
    ongoing: ongoing,
    done: done,
    all: tasks.length,
    noCategory: noCategory,
    events: events,
    byCategory: byCategory,
  );
}

/// The tasks and events of [tasks] that [c] asks for, in its order. One is kept
/// only when it passes every part of [c] that is in use.
///
/// Events are kept with no tile open and in the Events tile, and never while a
/// status or priority filter is on. In the Events tile the order by date has
/// those that are over at [now] last.
List<Task> searchResults(
  List<Task> tasks,
  SearchCriteria c,
  Set<String> liveCategoryIds, {
  required DateTime now,
}) {
  final query = c.trimmedQuery.toLowerCase();
  final scope = c.scope;

  bool inScope(Task task) => switch (scope) {
        null => true,
        EventsScope() => task.isEvent,
        _ when task.isEvent => false,
        AllTasksScope() => true,
        StatusScope(:final status) => _statusOf(task) == status,
        CategoryScope(:final categoryId) =>
          _categoryOf(task, liveCategoryIds) == categoryId,
        NoCategoryScope() => _categoryOf(task, liveCategoryIds) == null,
      };

  bool passes(Task task) {
    if (!inScope(task)) return false;
    if (task.isEvent && (c.statuses.isNotEmpty || c.priorities.isNotEmpty)) {
      return false;
    }
    if (query.isNotEmpty && !task.title.toLowerCase().contains(query)) {
      return false;
    }
    if (c.statuses.isNotEmpty && !c.statuses.contains(_statusOf(task))) {
      return false;
    }
    if (c.priorities.isNotEmpty &&
        !c.priorities.contains(_priorityOf(task))) {
      return false;
    }
    if (c.categoryIds.isNotEmpty &&
        !c.categoryIds.contains(_categoryOf(task, liveCategoryIds))) {
      return false;
    }
    return true;
  }

  final compare = switch (c.sort) {
    SearchSort.dueDate when scope is EventsScope => (Task a, Task b) =>
        _compareComingFirst(a, b, now),
    SearchSort.dueDate => _compareByDue,
    SearchSort.priority => _compareByPriority,
    SearchSort.created => _compareNewestFirst,
    SearchSort.aToZ => _compareByTitle,
  };

  return tasks.where(passes).toList()
    ..sort((a, b) {
      final order = compare(a, b);
      return order != 0 ? order : _compareNewestFirst(a, b);
    });
}

/// What the line above the results says of [found], which [scope] lists:
/// "3 tasks", "1 event", or "5 results" when it holds both.
String searchCountLine(List<Task> found, SearchScope? scope) {
  final events = found.where((t) => t.isEvent).length;
  return switch (scope) {
    EventsScope() => countLabel(events, 'event'),
    null when events == found.length =>
      countLabel(events, events == 0 ? 'result' : 'event'),
    null when events > 0 => countLabel(found.length, 'result'),
    _ => countLabel(found.length, 'task'),
  };
}

/// What the filter sheet's button says for [c]: "Show 3 tasks", "Show 1 event"
/// or "Show 5 results". The number and the words are those of the line above
/// the list that [searchResults] gives for the same [c].
String searchShowLabel(
  List<Task> tasks,
  SearchCriteria c,
  Set<String> liveCategoryIds, {
  required DateTime now,
}) {
  final found = searchResults(tasks, c, liveCategoryIds, now: now);
  return 'Show ${searchCountLine(found, c.scope)}';
}

/// "1 task", "2 tasks".
String countLabel(int count, String noun) =>
    count == 1 ? '1 $noun' : '$count ${noun}s';

/// When an event is, on one line: "Today, 13:00 – 14:00", "Sun 6 Dec, all day",
/// "Thu 3 Dec – Fri 4 Dec", or "Thu 3 Dec, 22:00 – Fri 4 Dec, 23:00".
/// [entry] is the event's on its first day.
String searchEventWhen(CalendarEntry entry, DateTime now) {
  if (entry.task.dueAt == null) return 'No date';
  if (entry.spanDays == 1 && entry.date == calendarDayRange(now).first) {
    return todayEventText(entry);
  }
  final (first, last) = detailEventWhen(entry.task, now);
  if (entry.spanDays > 1) return entry.isAllDay ? first : '$first – $last';
  return '$first, ${entry.isAllDay ? 'all day' : last}';
}

/// Where the trimmed [query] occurs in [title], compared in lower case: each
/// place from [start] up to, not including, [end], left to right, none
/// overlapping another. Empty for an empty query.
List<({int start, int end})> titleMatchRanges(String title, String query) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return const [];

  final lower = title.toLowerCase();
  // A few letters change length in lower case, which would move the places.
  // The title is then matched as it is, ignoring case.
  if (lower.length != title.length) {
    return [
      for (final match in RegExp(
        RegExp.escape(query.trim()),
        caseSensitive: false,
        unicode: true,
      ).allMatches(title))
        (start: match.start, end: match.end),
    ];
  }

  final ranges = <({int start, int end})>[];
  var from = 0;
  while (true) {
    final start = lower.indexOf(needle, from);
    if (start < 0) break;
    final end = start + needle.length;
    ranges.add((start: start, end: end));
    from = end;
  }
  return ranges;
}

// ── Ordering ────────────────────────────────────────────────────────────────

/// Newest created first. Ties go by id, so the order does not shift between
/// rebuilds.
int _compareNewestFirst(Task a, Task b) {
  final byCreated = b.createdAt.compareTo(a.createdAt);
  return byCreated != 0 ? byCreated : a.id.compareTo(b.id);
}

/// The events still to end first, soonest start first, then those over at [now],
/// latest end first.
int _compareComingFirst(Task a, Task b, DateTime now) {
  final aEnded = a.hasEnded(now);
  if (aEnded != b.hasEnded(now)) return aEnded ? 1 : -1;
  return aEnded
      ? b.eventOverAt!.compareTo(a.eventOverAt!)
      : _compareByDue(a, b);
}

/// Earliest due first, undated last. An event's due time is its start.
int _compareByDue(Task a, Task b) {
  final aDue = a.dueAt;
  final bDue = b.dueAt;
  if (aDue == null || bDue == null) {
    if (aDue != null) return -1;
    if (bDue != null) return 1;
    return 0;
  }
  return aDue.compareTo(bDue);
}

/// Urgent, high, medium, low, then events by their start.
int _compareByPriority(Task a, Task b) {
  if (a.isEvent && b.isEvent) return _compareByDue(a, b);
  if (a.isEvent != b.isEvent) return a.isEvent ? 1 : -1;

  int rank(Task task) => switch (_priorityOf(task)) {
        'urgent' => 0,
        'high' => 1,
        'medium' => 2,
        _ => 3,
      };
  return rank(a).compareTo(rank(b));
}

/// By title, compared in lower case.
int _compareByTitle(Task a, Task b) =>
    a.title.toLowerCase().compareTo(b.title.toLowerCase());
