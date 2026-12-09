import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskara/database/app_database.dart';
import 'package:taskara/models/dashboard_data.dart';
import 'package:taskara/models/subtask.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/models/task_detail_data.dart';
import 'package:taskara/models/task_form_values.dart';
import 'package:taskara/providers/auth_providers.dart';
import 'package:taskara/repositories/recurrence_repository.dart';
import 'package:taskara/repositories/task_repository.dart';
import 'package:taskara/services/reminder_scheduler.dart';

// Screens pass repeat settings to the notifier without importing a repository.
export 'package:taskara/repositories/recurrence_repository.dart'
    show RecurrenceSettings;

// ── Database provider ─────────────────────────────────────────────────────────

/// Singleton AppDatabase instance — shared across all providers.
/// Override this in tests with AppDatabase.forTesting().
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

// ── Repository provider ───────────────────────────────────────────────────────

/// TaskRepository instance — depends on the database.
final taskRepositoryProvider = Provider<TaskRepository>((ref) {
  return TaskRepository(ref.read(appDatabaseProvider));
});

// ── Current user helper ───────────────────────────────────────────────────────

/// Returns the active userId, falling back to 'guest' if unauthenticated.
/// Using 'guest' as the fallback means guest-mode tasks are stored under a
/// stable, consistent key and are never mixed with real user data.
String _userId(Ref ref) => ref.watch(currentUserIdProvider) ?? 'guest';

// ── Stream providers — watched by Dashboard and Calendar ─────────────────────

/// Today's tasks — powers Dashboard Today card.
/// Rebuilds automatically whenever tasks change in SQLite or the user changes.
final todayTasksProvider = StreamProvider<List<Task>>((ref) {
  return ref.watch(taskRepositoryProvider).watchTodayTasks(_userId(ref));
});

/// Urgent + High priority tasks — powers Dashboard Priority Flags card.
final priorityFlagTasksProvider = StreamProvider<List<Task>>((ref) {
  return ref.watch(taskRepositoryProvider).watchPriorityFlagTasks(_userId(ref));
});

/// Tasks in next 3 days — powers Dashboard Upcoming card.
final upcomingTasksProvider = StreamProvider<List<Task>>((ref) {
  return ref.watch(taskRepositoryProvider).watchUpcomingTasks(_userId(ref));
});

/// Recurring tasks due soon — powers Dashboard Recurring Due Soon card.
final recurringDueSoonProvider = StreamProvider<List<Task>>((ref) {
  return ref.watch(taskRepositoryProvider).watchRecurringDueSoon(_userId(ref));
});

// ── Dashboard data ────────────────────────────────────────────────────────────

/// The current time: at start, at the top of every minute, and when the app
/// returns to the foreground.
class DashboardClockNotifier extends Notifier<DateTime> {
  Timer? _timer;

  @override
  DateTime build() {
    final lifecycle = AppLifecycleListener(onResume: _tick);
    ref.onDispose(() {
      _timer?.cancel();
      lifecycle.dispose();
    });
    final now = DateTime.now();
    _scheduleNextMinute(now);
    return now;
  }

  void _tick() {
    final now = DateTime.now();
    state = now;
    _scheduleNextMinute(now);
  }

  void _scheduleNextMinute(DateTime now) {
    _timer?.cancel();
    _timer = Timer(
      const Duration(minutes: 1) -
          Duration(seconds: now.second, milliseconds: now.millisecond),
      _tick,
    );
  }
}

final dashboardClockProvider =
    NotifierProvider<DashboardClockNotifier, DateTime>(
        DashboardClockNotifier.new);

// Keyed by user, so a user switch never shows the previous user's data. A new
// day re-runs the task query and keeps the last list until the result arrives.
final _dashboardTasksProvider =
    StreamProvider.family<List<Task>, String>((ref, userId) {
  final startOfToday = ref.watch(dashboardClockProvider
      .select((now) => DateTime(now.year, now.month, now.day)));
  return ref
      .watch(taskRepositoryProvider)
      .watchDashboardTasks(userId, startOfToday);
});

final _hasAnyTaskProvider = StreamProvider.family<bool, String>((ref, userId) {
  return ref.watch(taskRepositoryProvider).watchHasAnyTask(userId);
});

// The recurring tasks due this week, Monday to Sunday. A new week re-runs the
// query.
final _recurringWeekProvider =
    StreamProvider.family<RecurringWeekTasks, String>((ref, userId) {
  final weekStart = ref.watch(dashboardClockProvider.select(
      (now) => DateTime(now.year, now.month, now.day - (now.weekday - 1))));
  return ref
      .watch(taskRepositoryProvider)
      .watchRecurringWeek(userId, weekStart);
});

/// Everything the redesigned dashboard shows. Recalculated when tasks change
/// and when the clock moves.
final dashboardDataProvider = Provider<AsyncValue<DashboardData>>((ref) {
  final userId = _userId(ref);
  final now = ref.watch(dashboardClockProvider);
  final tasks = ref.watch(_dashboardTasksProvider(userId));
  final hasAnyTask = ref.watch(_hasAnyTaskProvider(userId));
  final recurringWeek = ref.watch(_recurringWeekProvider(userId));

  for (final source in <AsyncValue<Object>>[tasks, hasAnyTask, recurringWeek]) {
    if (source.hasError) {
      return AsyncError(source.error!, source.stackTrace!);
    }
  }
  final taskList = tasks.value;
  final any = hasAnyTask.value;
  final week = recurringWeek.value;
  if (taskList == null || any == null || week == null) {
    return const AsyncLoading();
  }
  return AsyncData(buildDashboardData(
    taskList,
    now,
    any,
    recurringWeekTasks: week.tasks,
    projectedRecurringDates: week.projected,
  ));
});

/// Single task by ID — watched by Task Detail screen.
final taskByIdProvider =
    StreamProvider.family<Task?, String>((ref, taskId) {
  return ref.watch(taskRepositoryProvider).watchTaskById(taskId);
});

/// Task by ID that notifies on every emission; [Task] equality by id hides some.
final taskDetailProvider =
    StreamProvider.family<TaskDetailSnapshot?, String>((ref, taskId) {
  return ref
      .watch(taskRepositoryProvider)
      .watchTaskById(taskId)
      .map((task) => task == null ? null : TaskDetailSnapshot(task));
});

// ── Search providers ──────────────────────────────────────────────────────────

/// Holds the current search query string.
class SearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void set(String query) => state = query;
  void clear() => state = '';
}

final searchQueryProvider =
    NotifierProvider<SearchQueryNotifier, String>(SearchQueryNotifier.new);

/// Holds the active filter state for the Search screen.
class SearchFiltersNotifier extends Notifier<TaskFilters> {
  @override
  TaskFilters build() => const TaskFilters();

  void set(TaskFilters filters) => state = filters;

  void updateStatus(String? status) =>
      state = state.copyWith(status: status);

  void updatePriority(String? priority) =>
      state = state.copyWith(priority: priority);

  void updateCategory(String? categoryId) =>
      state = state.copyWith(categoryId: categoryId);

  void clear() => state = const TaskFilters();
}

final searchFiltersProvider =
    NotifierProvider<SearchFiltersNotifier, TaskFilters>(SearchFiltersNotifier.new);

/// Search results — recomputes when query, filters, or user changes.
final searchResultsProvider = FutureProvider<List<Task>>((ref) async {
  final query   = ref.watch(searchQueryProvider);
  final filters = ref.watch(searchFiltersProvider);
  final userId  = _userId(ref);

  if (query.isEmpty && filters.isEmpty) return [];

  final repo = ref.read(taskRepositoryProvider);

  if (query.isNotEmpty) {
    return repo.searchTasks(query, userId);
  }

  return repo.filterTasks(
    userId:     userId,
    status:     filters.status,
    priority:   filters.priority,
    categoryId: filters.categoryId,
  );
});

// ── Action notifier ───────────────────────────────────────────────────────────

/// Handles all task write operations — create, update, delete, status change.
/// Screens call methods on this notifier to mutate task state.
class TaskNotifier extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  TaskRepository get _repo => ref.read(taskRepositoryProvider);

  /// Puts one task's reminder notification in step with what was just saved.
  /// Called once the write has finished; it never throws.
  Future<void> _remind(String taskId) async {
    try {
      await ref.read(reminderSchedulerProvider).rescheduleTask(taskId);
    } catch (error) {
      debugPrint('TaskNotifier: reminder of $taskId not updated: $error');
    }
  }

  /// Puts every reminder notification in step, for a change that can create or
  /// remove another task of a series. Called once the write has finished; it
  /// never throws.
  Future<void> _remindAll() async {
    try {
      await ref.read(reminderSchedulerProvider).rescheduleAll();
    } catch (error) {
      debugPrint('TaskNotifier: reminders not updated: $error');
    }
  }

  /// Create a new task.
  Future<Task> createTask({
    required String userId,
    required String title,
    String? description,
    String status = 'pending',
    String priority = 'medium',
    DateTime? startAt,
    DateTime? dueAt,
    int? durationMins,
    String? categoryId,
    bool isRecurring = false,
    String? recurrenceId,
    List<String> tagIds = const [],
    RecurrenceSettings? repeat,
  }) async {
    final task = await _repo.createTask(
      userId:       userId,
      title:        title,
      description:  description,
      status:       status,
      priority:     priority,
      startAt:      startAt,
      dueAt:        dueAt,
      durationMins: durationMins,
      categoryId:   categoryId,
      isRecurring:  isRecurring,
      recurrenceId: recurrenceId,
      tagIds:       tagIds,
      repeat:       repeat,
    );
    await _remind(task.id);
    return task;
  }

  /// Update an existing task. [repeatOn] null leaves its repeat settings as
  /// they are; see [TaskRepository.updateTask].
  Future<Task> updateTask(
    Task task, {
    bool? repeatOn,
    RecurrenceSettings? repeat,
  }) async {
    final saved = await _repo.updateTask(task, repeatOn: repeatOn, repeat: repeat);
    await _remind(saved.id);
    return saved;
  }

  /// Create the task the form holds, with its tags, sub-tasks and repeat.
  Future<Task> createTaskFromForm({
    required String userId,
    required TaskFormValues values,
  }) async {
    final task = await _repo.createTaskFromForm(userId: userId, values: values);
    await _remind(task.id);
    return task;
  }

  /// Save the form's values over a task; a null value clears what was stored.
  Future<Task> updateTaskFromForm({
    required String taskId,
    required TaskFormValues values,
  }) async {
    final task = await _repo.updateTaskFromForm(taskId: taskId, values: values);
    await _remind(task.id);
    return task;
  }

  /// Change a task's status — handles side effects (timestamps). Finishing a
  /// repeating task makes its next one, so every reminder is put in step.
  Future<void> updateStatus(String taskId, String newStatus) async {
    await _repo.updateStatus(taskId, newStatus);
    await _remindAll();
  }

  /// Soft-delete a task.
  Future<void> deleteTask(String taskId) async {
    await _repo.deleteTask(taskId);
    await _remind(taskId);
  }

  /// Soft-delete one task of a series, which goes on with its next task, so
  /// every reminder is put in step.
  Future<void> deleteTaskOnly(String taskId) async {
    await _repo.deleteTaskOnly(taskId);
    await _remindAll();
  }

  /// Add a sub-task to a task; null when the title is blank.
  Future<Subtask?> addSubtask(String taskId, String title) =>
      _repo.addSubtask(taskId, title);

  /// Mark a sub-task done or not done.
  Future<void> setSubtaskDone(String subtaskId, bool isDone) =>
      _repo.setSubtaskDone(subtaskId, isDone);

  /// Rename a sub-task; a blank title changes nothing.
  Future<void> renameSubtask(String subtaskId, String title) =>
      _repo.renameSubtask(subtaskId, title);

  /// Delete a sub-task.
  Future<void> deleteSubtask(String subtaskId) =>
      _repo.deleteSubtask(subtaskId);
}

/// The task notifier — screens use this to create, update, delete tasks.
final taskNotifierProvider =
    AsyncNotifierProvider<TaskNotifier, void>(TaskNotifier.new);

// ── Filter model ──────────────────────────────────────────────────────────────

/// Holds the active filter state for the Search screen.
class TaskFilters {
  final String? status;
  final String? priority;
  final String? categoryId;

  const TaskFilters({this.status, this.priority, this.categoryId});

  bool get isEmpty => status == null && priority == null && categoryId == null;

  TaskFilters copyWith({
    String? status,
    String? priority,
    String? categoryId,
  }) {
    return TaskFilters(
      status:     status     ?? this.status,
      priority:   priority   ?? this.priority,
      categoryId: categoryId ?? this.categoryId,
    );
  }
}