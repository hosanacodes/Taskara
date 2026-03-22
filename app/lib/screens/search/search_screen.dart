// lib/screens/search/search_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:taskara/models/task.dart';
import 'package:taskara/models/category.dart';
import 'package:taskara/providers/task_providers.dart';
import 'package:taskara/providers/category_providers.dart';
import 'package:taskara/theme/app_colors.dart';
import 'package:taskara/router/app_router.dart';
import 'package:taskara/widgets/task_card.dart';
import 'package:taskara/widgets/status_badge.dart';
import 'package:taskara/widgets/priority_badge.dart';
import 'package:taskara/widgets/glass_container.dart';

// ── Sort options ──────────────────────────────────────────────────────────────

enum _SortBy { dueDate, priority, created, alphabetical }

extension _SortByLabel on _SortBy {
  String get label => switch (this) {
        _SortBy.dueDate      => 'Due Date',
        _SortBy.priority     => 'Priority',
        _SortBy.created      => 'Created',
        _SortBy.alphabetical => 'A – Z',
      };
}

// ── Priority order helper ─────────────────────────────────────────────────────

int _priorityOrder(String p) => switch (p) {
      'urgent' => 0,
      'high'   => 1,
      'medium' => 2,
      _        => 3,
    };

// ─────────────────────────────────────────────────────────────────────────────
// Screen
// ─────────────────────────────────────────────────────────────────────────────

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _searchCtrl = TextEditingController();
  _SortBy _sortBy   = _SortBy.dueDate;

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_onQueryChanged);
    // Auto-focus the search bar when the tab opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) FocusScope.of(context).requestFocus(_focusNode);
    });
  }

  final _focusNode = FocusNode();

  void _onQueryChanged() {
    ref.read(searchQueryProvider.notifier).set(_searchCtrl.text);
  }

  @override
  void dispose() {
    _searchCtrl.removeListener(_onQueryChanged);
    _searchCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _clearQuery() {
    _searchCtrl.clear();
    ref.read(searchQueryProvider.notifier).clear();
  }

  void _clearFilters() {
    ref.read(searchFiltersProvider.notifier).clear();
    setState(() => _sortBy = _SortBy.dueDate);
  }

  List<Task> _sorted(List<Task> tasks) {
    final list = [...tasks];
    switch (_sortBy) {
      case _SortBy.dueDate:
        list.sort((a, b) {
          if (a.dueAt == null && b.dueAt == null) return 0;
          if (a.dueAt == null) return 1;
          if (b.dueAt == null) return -1;
          return a.dueAt!.compareTo(b.dueAt!);
        });
      case _SortBy.priority:
        list.sort((a, b) =>
            _priorityOrder(a.priority).compareTo(_priorityOrder(b.priority)));
      case _SortBy.created:
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      case _SortBy.alphabetical:
        list.sort((a, b) => a.title.compareTo(b.title));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final isDark    = Theme.of(context).brightness == Brightness.dark;
    final primary   = isDark ? AppColors.textPrimaryDark   : AppColors.textPrimaryLight;
    final secondary = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final topPad    = MediaQuery.of(context).padding.top;

    final query     = ref.watch(searchQueryProvider);
    final filters   = ref.watch(searchFiltersProvider);
    final results   = ref.watch(searchResultsProvider);
    final categories = ref.watch(categoriesProvider).value ?? [];

    final catMap = <String, Category>{
      for (final c in categories) c.id: c,
    };

    final hasActiveFilters = !filters.isEmpty ||
        _sortBy != _SortBy.dueDate;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          SizedBox(height: topPad),

          // ── Search bar ───────────────────────────────────────────────────
          _SearchBar(
            controller: _searchCtrl,
            focusNode: _focusNode,
            isDark: isDark,
            primary: primary,
            secondary: secondary,
            onClear: _clearQuery,
          ),

          // ── Filter chips ─────────────────────────────────────────────────
          _FilterChips(
            filters: filters,
            categories: categories,
            secondary: secondary,
            onStatusTap: (s) {
              final current = filters.status;
              ref.read(searchFiltersProvider.notifier).updateStatus(current == s ? null : s);
            },
            onPriorityTap: (p) {
              final current = filters.priority;
              ref.read(searchFiltersProvider.notifier).updatePriority(current == p ? null : p);
            },
            onCategoryTap: (id) {
              final current = filters.categoryId;
              ref.read(searchFiltersProvider.notifier).updateCategory(current == id ? null : id);
            },
          ),

          // ── Sort row ─────────────────────────────────────────────────────
          _SortRow(
            sortBy: _sortBy,
            resultCount: results.value?.length,
            hasActiveFilters: hasActiveFilters,
            secondary: secondary,
            onSortChanged: (s) => setState(() => _sortBy = s),
            onClearAll: _clearFilters,
          ),

          // ── Results ───────────────────────────────────────────────────────
          Expanded(
            child: results.when(
              loading: () => const Center(
                child: CircularProgressIndicator(color: AppColors.accent),
              ),
              error: (_, __) => _EmptyState(
                icon: Icons.error_outline_rounded,
                title: 'Something went wrong',
                subtitle: 'Try a different search',
                secondary: secondary,
              ),
              data: (tasks) {
                if (query.isEmpty && filters.isEmpty) {
                  return _EmptyState(
                    icon: Icons.search_rounded,
                    title: 'Search your tasks',
                    subtitle: 'Search by title, or filter by status or priority',
                    secondary: secondary,
                  );
                }

                final sorted = _sorted(tasks);

                if (sorted.isEmpty) {
                  return _EmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'No tasks found',
                    subtitle: 'Try different filters',
                    secondary: secondary,
                  );
                }

                return ListView.separated(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                  itemCount: sorted.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (ctx, i) {
                    final task = sorted[i];
                    final cat  = catMap[task.categoryId];
                    return TaskCard(
                      taskId: task.id,
                      title: task.title,
                      status: TaskStatus.values.firstWhere(
                        (s) => s.name == task.status,
                        orElse: () => TaskStatus.pending,
                      ),
                      priority: TaskPriority.values.firstWhere(
                        (p) => p.name == task.priority,
                        orElse: () => TaskPriority.medium,
                      ),
                      categoryName: cat?.name,
                      categoryColor: cat?.flutterColor,
                      dueAt: task.dueAt,
                      isOverdue: task.isOverdue,
                      isDone: task.isDone,
                      onTap: () => ctx.push(AppRoutes.taskDetailPath(task.id)),
                      onMarkDone: () => ref
                          .read(taskNotifierProvider.notifier)
                          .updateStatus(task.id, 'done'),
                      onDelete: () => ref
                          .read(taskNotifierProvider.notifier)
                          .deleteTask(task.id),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Search bar
// ─────────────────────────────────────────────────────────────────────────────

class _SearchBar extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isDark;
  final Color primary;
  final Color secondary;
  final VoidCallback onClear;

  const _SearchBar({
    required this.controller,
    required this.focusNode,
    required this.isDark,
    required this.primary,
    required this.secondary,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(
          children: [
            Icon(Icons.search_rounded, size: 20, color: secondary),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 16,
                  color: primary,
                ),
                decoration: InputDecoration(
                  hintText: 'Search tasks...',
                  hintStyle: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 16,
                    color: secondary.withOpacity(0.5),
                  ),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
                textInputAction: TextInputAction.search,
              ),
            ),
            if (controller.text.isNotEmpty)
              GestureDetector(
                onTap: onClear,
                child: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: secondary.withOpacity(0.6),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Filter chips — two scrollable rows
// ─────────────────────────────────────────────────────────────────────────────

class _FilterChips extends StatelessWidget {
  final TaskFilters filters;
  final List<Category> categories;
  final Color secondary;
  final void Function(String?) onStatusTap;
  final void Function(String?) onPriorityTap;
  final void Function(String?) onCategoryTap;

  const _FilterChips({
    required this.filters,
    required this.categories,
    required this.secondary,
    required this.onStatusTap,
    required this.onPriorityTap,
    required this.onCategoryTap,
  });

  static const _statuses = [
    ('pending', 'Pending', AppColors.statusPending),
    ('ongoing', 'Ongoing', AppColors.statusOngoing),
    ('done',    'Done',    AppColors.statusDone),
  ];

  static const _priorities = [
    ('low',    'Low',    AppColors.priorityLow),
    ('medium', 'Medium', AppColors.priorityMedium),
    ('high',   'High',   AppColors.priorityHigh),
    ('urgent', 'Urgent', AppColors.priorityUrgent),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Row 1: Status chips
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              // "All" chip
              _FilterChip(
                label: 'All',
                isActive: filters.status == null &&
                    filters.priority == null &&
                    filters.categoryId == null,
                color: secondary,
                onTap: () {
                  onStatusTap(null);
                  onPriorityTap(null);
                  onCategoryTap(null);
                },
              ),
              const SizedBox(width: 6),
              ..._statuses.map((s) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _FilterChip(
                      label: s.$2,
                      isActive: filters.status == s.$1,
                      color: s.$3,
                      onTap: () => onStatusTap(s.$1),
                    ),
                  )),
            ],
          ),
        ),
        const SizedBox(height: 4),
        // Row 2: Priority + category chips
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              ..._priorities.map((p) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _FilterChip(
                      label: p.$2,
                      isActive: filters.priority == p.$1,
                      color: p.$3,
                      onTap: () => onPriorityTap(p.$1),
                    ),
                  )),
              ...categories.map((cat) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _FilterChip(
                      label: cat.name,
                      isActive: filters.categoryId == cat.id,
                      color: cat.flutterColor,
                      onTap: () => onCategoryTap(cat.id),
                    ),
                  )),
            ],
          ),
        ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool isActive;
  final Color color;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.isActive,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isActive ? color.withOpacity(0.18) : color.withOpacity(0.06),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: isActive ? color.withOpacity(0.6) : color.withOpacity(0.25),
            width: 1.5,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: isActive ? color : color.withOpacity(0.7),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Sort row
// ─────────────────────────────────────────────────────────────────────────────

class _SortRow extends StatelessWidget {
  final _SortBy sortBy;
  final int? resultCount;
  final bool hasActiveFilters;
  final Color secondary;
  final void Function(_SortBy) onSortChanged;
  final VoidCallback onClearAll;

  const _SortRow({
    required this.sortBy,
    required this.resultCount,
    required this.hasActiveFilters,
    required this.secondary,
    required this.onSortChanged,
    required this.onClearAll,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
      child: Row(
        children: [
          if (resultCount != null)
            Text(
              '$resultCount result${resultCount == 1 ? '' : 's'}',
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 12,
                color: secondary,
              ),
            ),
          const Spacer(),
          if (hasActiveFilters)
            GestureDetector(
              onTap: onClearAll,
              child: const Text(
                'Clear all',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.accent,
                ),
              ),
            ),
          if (hasActiveFilters) const SizedBox(width: 12),
          // Sort dropdown
          GestureDetector(
            onTap: () => _showSortSheet(context),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Sort: ${sortBy.label}',
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: secondary,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(Icons.keyboard_arrow_down_rounded,
                    size: 16, color: secondary),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showSortSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _SortSheet(
        current: sortBy,
        onSelected: (s) {
          Navigator.pop(context);
          onSortChanged(s);
        },
      ),
    );
  }
}

class _SortSheet extends StatelessWidget {
  final _SortBy current;
  final void Function(_SortBy) onSelected;

  const _SortSheet({required this.current, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    final isDark    = Theme.of(context).brightness == Brightness.dark;
    final primary   = isDark ? AppColors.textPrimaryDark   : AppColors.textPrimaryLight;
    final bottomPad = MediaQuery.of(context).padding.bottom;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: Container(
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF1A1A2E)
              : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + bottomPad),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36, height: 4,
                decoration: BoxDecoration(
                  color: primary.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Sort by',
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: primary,
              ),
            ),
            const SizedBox(height: 8),
            ..._SortBy.values.map((s) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    s.label,
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontWeight: s == current
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: s == current ? AppColors.accent : primary,
                    ),
                  ),
                  trailing: s == current
                      ? const Icon(Icons.check_rounded,
                          color: AppColors.accent, size: 18)
                      : null,
                  onTap: () => onSelected(s),
                )),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Empty / prompt state
// ─────────────────────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color secondary;

  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.secondary,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: secondary.withOpacity(0.4)),
            const SizedBox(height: 16),
            Text(
              title,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: secondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 13,
                color: secondary.withOpacity(0.6),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}