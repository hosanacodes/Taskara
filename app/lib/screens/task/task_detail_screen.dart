// lib/screens/task/task_detail_screen.dart

import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:taskara/models/task.dart';
import 'package:taskara/models/category.dart';
import 'package:taskara/models/subtask.dart';
import 'package:taskara/models/tag.dart';
import 'package:taskara/providers/task_providers.dart';
import 'package:taskara/providers/category_providers.dart';
import 'package:taskara/theme/app_colors.dart';
import 'package:taskara/theme/glass_theme.dart';
import 'package:taskara/router/app_router.dart';
import 'package:taskara/widgets/status_badge.dart';
import 'package:taskara/widgets/priority_badge.dart';
import 'package:taskara/widgets/category_chip.dart';
import 'package:taskara/widgets/tag_chip.dart';
import 'package:taskara/widgets/glass_container.dart';
import 'package:taskara/database/app_database.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Screen entry point
// ─────────────────────────────────────────────────────────────────────────────

class TaskDetailScreen extends ConsumerStatefulWidget {
  final String taskId;

  /// When true the widget renders as a bottom sheet panel (no Scaffold/AppBar).
  /// Pass [scrollController] from DraggableScrollableSheet so scroll and drag
  /// work together seamlessly.
  final bool asSheet;
  final ScrollController? scrollController;

  const TaskDetailScreen({
    super.key,
    required this.taskId,
    this.asSheet = false,
    this.scrollController,
  });

  // ── Static helper — open as a draggable bottom sheet ─────────────────────
  //
  // Usage (in any widget):
  //   TaskDetailScreen.show(context, task.id);
  //
  // Replace every: context.push(AppRoutes.taskDetailPath(task.id))
  // With:          TaskDetailScreen.show(context, task.id)

  static Future<void> show(BuildContext context, String taskId) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useRootNavigator: true,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        expand: false,
        snap: true,
        snapSizes: const [0.6, 0.95],
        builder: (ctx, scrollController) => TaskDetailScreen(
          taskId: taskId,
          asSheet: true,
          scrollController: scrollController,
        ),
      ),
    );
  }

  @override
  ConsumerState<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends ConsumerState<TaskDetailScreen> {
  bool _isChangingStatus = false;

  @override
  Widget build(BuildContext context) {
    final taskAsync = ref.watch(taskByIdProvider(widget.taskId));

    return taskAsync.when(
      loading: () => widget.asSheet
          ? const _SheetLoadingState()
          : const _LoadingScaffold(),
      error: (_, __) => widget.asSheet
          ? _SheetErrorState(onClose: () => Navigator.pop(context))
          : _ErrorScaffold(onBack: () => context.pop()),
      data: (task) {
        if (task == null) {
          return widget.asSheet
              ? _SheetErrorState(onClose: () => Navigator.pop(context))
              : _ErrorScaffold(onBack: () => context.pop());
        }

        if (widget.asSheet) {
          return _DetailSheet(
            task: task,
            scrollController: widget.scrollController,
            isChangingStatus: _isChangingStatus,
            onStatusChange: _changeStatus,
            onDelete: () => _showDeleteSheet(task),
            onEdit: () {
              // Dismiss the sheet first, then open the full-screen edit form
              Navigator.pop(context);
              context.push(AppRoutes.taskEditPath(task.id));
            },
          );
        }

        return _DetailScaffold(
          task: task,
          isChangingStatus: _isChangingStatus,
          onStatusChange: _changeStatus,
          onDelete: () => _showDeleteSheet(task),
          onEdit: () => context.push(AppRoutes.taskEditPath(task.id)),
        );
      },
    );
  }

  Future<void> _changeStatus(Task task, String newStatus) async {
    if (_isChangingStatus) return;
    setState(() => _isChangingStatus = true);
    try {
      await ref.read(taskNotifierProvider.notifier).updateStatus(task.id, newStatus);
    } finally {
      if (mounted) setState(() => _isChangingStatus = false);
    }
  }

  void _showDeleteSheet(Task task) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (_) => _DeleteSheet(
        taskTitle: task.title,
        onConfirm: () async {
          Navigator.pop(context);  // close delete confirmation
          Navigator.pop(context);  // close task detail sheet
          await ref.read(taskNotifierProvider.notifier).deleteTask(task.id);
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Bottom sheet variant — glass container with drag handle
// ─────────────────────────────────────────────────────────────────────────────

class _DetailSheet extends StatelessWidget {
  final Task task;
  final ScrollController? scrollController;
  final bool isChangingStatus;
  final void Function(Task, String) onStatusChange;
  final VoidCallback onDelete;
  final VoidCallback onEdit;

  const _DetailSheet({
    required this.task,
    required this.scrollController,
    required this.isChangingStatus,
    required this.onStatusChange,
    required this.onDelete,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final isDark    = Theme.of(context).brightness == Brightness.dark;
    final primary   = isDark ? AppColors.textPrimaryDark   : AppColors.textPrimaryLight;
    final secondary = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withOpacity(0.08)
                : Colors.white.withOpacity(0.75),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(
              top: BorderSide(
                color: Colors.white.withOpacity(isDark ? 0.14 : 0.55),
                width: 1.5,
              ),
            ),
          ),
          child: Column(
            children: [
              // ── Drag handle + top bar ─────────────────────────────────────
              _SheetTopBar(
                primary: primary,
                secondary: secondary,
                onEdit: onEdit,
                onClose: () => Navigator.pop(context),
              ),

              // ── Scrollable content ────────────────────────────────────────
              Expanded(
                child: _DetailContent(
                  task: task,
                  scrollController: scrollController,
                  isChangingStatus: isChangingStatus,
                  onStatusChange: onStatusChange,
                  onDelete: onDelete,
                  isDark: isDark,
                  primary: primary,
                  secondary: secondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Sheet top bar — drag handle + title row + edit/close actions
// ─────────────────────────────────────────────────────────────────────────────

class _SheetTopBar extends StatelessWidget {
  final Color primary;
  final Color secondary;
  final VoidCallback onEdit;
  final VoidCallback onClose;

  const _SheetTopBar({
    required this.primary,
    required this.secondary,
    required this.onEdit,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 12, 0),
      child: Column(
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: primary.withOpacity(0.2),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 10),
          // Edit / close row
          Row(
            children: [
              Text(
                'Task',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: secondary,
                  letterSpacing: 0.3,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: onEdit,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.accent,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  'Edit',
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              GestureDetector(
                onTap: onClose,
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: primary.withOpacity(0.08),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: secondary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Shared scrollable content — used by both sheet and full-screen variants
// ─────────────────────────────────────────────────────────────────────────────

class _DetailContent extends ConsumerWidget {
  final Task task;
  final ScrollController? scrollController;
  final bool isChangingStatus;
  final void Function(Task, String) onStatusChange;
  final VoidCallback onDelete;
  final bool isDark;
  final Color primary;
  final Color secondary;

  const _DetailContent({
    required this.task,
    required this.scrollController,
    required this.isChangingStatus,
    required this.onStatusChange,
    required this.onDelete,
    required this.isDark,
    required this.primary,
    required this.secondary,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoryAsync = task.categoryId != null
        ? ref.watch(categoryByIdProvider(task.categoryId!))
        : const AsyncData<Category?>(null);
    final category = categoryAsync.value;

    return SingleChildScrollView(
      controller: scrollController,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _HeaderCard(task: task, category: category, isDark: isDark),
          const SizedBox(height: 12),
          _ActionButtons(
            task: task,
            isLoading: isChangingStatus,
            onStatusChange: (s) => onStatusChange(task, s),
          ),
          const SizedBox(height: 12),
          _DetailsCard(task: task, isDark: isDark, secondary: secondary),
          const SizedBox(height: 12),
          if (task.description != null && task.description!.isNotEmpty) ...[
            _NotesCard(notes: task.description!, isDark: isDark, primary: primary),
            const SizedBox(height: 12),
          ],
          if (task.subtasks.isNotEmpty) ...[
            _SubtasksCard(task: task, isDark: isDark, primary: primary),
            const SizedBox(height: 12),
          ],
          if (task.tags.isNotEmpty) ...[
            _TagsCard(tags: task.tags),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: onDelete,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.statusOverdue,
              ),
              child: const Text(
                'Delete Task',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Full-screen scaffold variant (kept for router deep-link fallback)
// ─────────────────────────────────────────────────────────────────────────────

class _DetailScaffold extends ConsumerWidget {
  final Task task;
  final bool isChangingStatus;
  final void Function(Task, String) onStatusChange;
  final VoidCallback onDelete;
  final VoidCallback onEdit;

  const _DetailScaffold({
    required this.task,
    required this.isChangingStatus,
    required this.onStatusChange,
    required this.onDelete,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark    = Theme.of(context).brightness == Brightness.dark;
    final primary   = isDark ? AppColors.textPrimaryDark   : AppColors.textPrimaryLight;
    final secondary = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: _DetailAppBar(
        onBack: () => context.pop(),
        onEdit: onEdit,
        isDark: isDark,
      ),
      body: _DetailContent(
        task: task,
        scrollController: null,
        isChangingStatus: isChangingStatus,
        onStatusChange: onStatusChange,
        onDelete: onDelete,
        isDark: isDark,
        primary: primary,
        secondary: secondary,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// App bar — full-screen variant only
// ─────────────────────────────────────────────────────────────────────────────

class _DetailAppBar extends StatelessWidget implements PreferredSizeWidget {
  final VoidCallback onBack;
  final VoidCallback onEdit;
  final bool isDark;

  const _DetailAppBar({
    required this.onBack,
    required this.onEdit,
    required this.isDark,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final iconColor = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    return AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: IconButton(
        icon: Icon(Icons.arrow_back_ios_new_rounded, color: iconColor, size: 20),
        onPressed: onBack,
      ),
      actions: [
        TextButton(
          onPressed: onEdit,
          child: Text(
            'Edit',
            style: TextStyle(
              fontFamily: 'Nunito',
              fontWeight: FontWeight.w700,
              color: AppColors.accent,
              fontSize: 16,
            ),
          ),
        ),
        const SizedBox(width: 8),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Header card — title, category, priority, status
// ─────────────────────────────────────────────────────────────────────────────

class _HeaderCard extends StatelessWidget {
  final Task task;
  final Category? category;
  final bool isDark;

  const _HeaderCard({
    required this.task,
    required this.category,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final primary = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            task.title,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: primary,
              height: 1.25,
              decoration: task.isDone ? TextDecoration.lineThrough : null,
              decorationColor: primary.withOpacity(0.5),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (category != null) CategoryChip(
                name: category!.name,
                color: category!.flutterColor,
              ),
              PriorityBadge.fromString(task.priority, showLabel: true),
            ],
          ),
          const SizedBox(height: 8),
          StatusBadge.fromString(task.status),
          if (task.isOverdue) ...[
            const SizedBox(height: 6),
            _OverdueChip(days: task.daysOverdue),
          ],
        ],
      ),
    );
  }
}

class _OverdueChip extends StatelessWidget {
  final int days;
  const _OverdueChip({required this.days});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.statusOverdue.withOpacity(0.15),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.statusOverdue.withOpacity(0.4)),
      ),
      child: Text(
        days == 1 ? '1 day overdue' : '$days days overdue',
        style: const TextStyle(
          fontFamily: 'Nunito',
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: AppColors.statusOverdue,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Action buttons — context-aware based on current status
// ─────────────────────────────────────────────────────────────────────────────

class _ActionButtons extends StatelessWidget {
  final Task task;
  final bool isLoading;
  final void Function(String) onStatusChange;

  const _ActionButtons({
    required this.task,
    required this.isLoading,
    required this.onStatusChange,
  });

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return GlassCard(
        child: SizedBox(
          height: 48,
          child: Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.accent,
              ),
            ),
          ),
        ),
      );
    }

    return GlassCard(
      padding: const EdgeInsets.all(12),
      child: Row(children: _buildButtons()),
    );
  }

  List<Widget> _buildButtons() {
    if (task.isPending) {
      return [
        Expanded(
          child: _ActionBtn(
            label: 'Start',
            icon: Icons.play_arrow_rounded,
            color: AppColors.statusOngoing,
            onTap: () => onStatusChange('ongoing'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _ActionBtn(
            label: 'Mark Done',
            icon: Icons.check_rounded,
            color: AppColors.statusDone,
            onTap: () => onStatusChange('done'),
          ),
        ),
      ];
    }
    if (task.isOngoing) {
      return [
        Expanded(
          child: _ActionBtn(
            label: 'Mark Done',
            icon: Icons.check_rounded,
            color: AppColors.statusDone,
            onTap: () => onStatusChange('done'),
          ),
        ),
      ];
    }
    return [
      Expanded(
        child: _ActionBtn(
          label: 'Re-open',
          icon: Icons.refresh_rounded,
          color: AppColors.statusPending,
          onTap: () => onStatusChange('pending'),
        ),
      ),
    ];
  }
}

class _ActionBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _ActionBtn({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 48,
        decoration: BoxDecoration(
          color: color.withOpacity(0.15),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.4)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Details card — dates, duration, recurrence
// ─────────────────────────────────────────────────────────────────────────────

class _DetailsCard extends StatelessWidget {
  final Task task;
  final bool isDark;
  final Color secondary;

  const _DetailsCard({
    required this.task,
    required this.isDark,
    required this.secondary,
  });

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];

    if (task.startAt != null) {
      rows.add(_DetailRow(
        icon: Icons.calendar_today_rounded,
        label: 'Start',
        value: _formatDateTime(task.startAt!),
        secondary: secondary,
      ));
    }
    if (task.dueAt != null) {
      rows.add(_DetailRow(
        icon: Icons.alarm_rounded,
        label: 'Due',
        value: _formatDateTime(task.dueAt!),
        valueColor: task.isOverdue ? AppColors.statusOverdue : null,
        secondary: secondary,
      ));
    }
    if (task.durationMins != null) {
      rows.add(_DetailRow(
        icon: Icons.timer_outlined,
        label: 'Duration',
        value: _formatDuration(task.durationMins!),
        secondary: secondary,
      ));
    }
    if (task.isRecurring && task.recurrence != null) {
      rows.add(_DetailRow(
        icon: Icons.repeat_rounded,
        label: 'Repeats',
        value: task.recurrence!.label,
        secondary: secondary,
      ));
    }

    if (rows.isEmpty) return const SizedBox.shrink();

    final dividerColor = (isDark
            ? AppColors.textSecondaryDark
            : AppColors.textSecondaryLight)
        .withOpacity(0.2);

    return GlassCard(
      child: Column(
        children: rows
            .expand((row) => [
                  row,
                  if (row != rows.last)
                    Divider(color: dividerColor, height: 16, thickness: 1),
                ])
            .toList(),
      ),
    );
  }

  static String _formatDateTime(DateTime dt) {
    const days   = ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'];
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    final hour   = dt.hour.toString().padLeft(2, '0');
    final min    = dt.minute.toString().padLeft(2, '0');
    return '${days[dt.weekday - 1]} ${dt.day} ${months[dt.month - 1]} ${dt.year}  $hour:$min';
  }

  static String _formatDuration(int mins) {
    if (mins < 60) return '${mins}m';
    final h = mins ~/ 60;
    final m = mins % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}m';
  }
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;
  final Color secondary;

  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.secondary,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: secondary),
        const SizedBox(width: 10),
        Text(
          label,
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: secondary,
          ),
        ),
        const Spacer(),
        Text(
          value,
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: valueColor ?? secondary,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Notes card
// ─────────────────────────────────────────────────────────────────────────────

class _NotesCard extends StatelessWidget {
  final String notes;
  final bool isDark;
  final Color primary;

  const _NotesCard({
    required this.notes,
    required this.isDark,
    required this.primary,
  });

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.notes_rounded, size: 16, color: primary.withOpacity(0.6)),
              const SizedBox(width: 8),
              Text(
                'Notes',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: primary.withOpacity(0.6),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            notes,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 15,
              fontWeight: FontWeight.w400,
              color: primary,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Subtasks card — inline toggle with optimistic state
// ─────────────────────────────────────────────────────────────────────────────

class _SubtasksCard extends ConsumerStatefulWidget {
  final Task task;
  final bool isDark;
  final Color primary;

  const _SubtasksCard({
    required this.task,
    required this.isDark,
    required this.primary,
  });

  @override
  ConsumerState<_SubtasksCard> createState() => _SubtasksCardState();
}

class _SubtasksCardState extends ConsumerState<_SubtasksCard> {
  final Map<String, bool> _localState = {};

  @override
  Widget build(BuildContext context) {
    final subtasks  = widget.task.subtasks;
    final doneCount = subtasks.where((s) => _localState[s.id] ?? s.isDone).length;
    final total     = subtasks.length;
    final progress  = total == 0 ? 0.0 : doneCount / total;

    Color progressColor = AppColors.accent;
    if (widget.task.categoryId != null) {
      final catAsync = ref.watch(categoryByIdProvider(widget.task.categoryId!));
      progressColor = catAsync.value?.flutterColor ?? AppColors.accent;
    }

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.checklist_rounded, size: 16, color: widget.primary.withOpacity(0.6)),
              const SizedBox(width: 8),
              Text(
                'Sub-tasks',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: widget.primary.withOpacity(0.6),
                ),
              ),
              const Spacer(),
              Text(
                '$doneCount of $total done',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 12,
                  color: widget.primary.withOpacity(0.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              backgroundColor: widget.primary.withOpacity(0.1),
              valueColor: AlwaysStoppedAnimation<Color>(progressColor),
              minHeight: 4,
            ),
          ),
          const SizedBox(height: 12),
          ...subtasks.map((s) {
            final done = _localState[s.id] ?? s.isDone;
            return _SubtaskRow(
              subtask: s,
              isDone: done,
              primary: widget.primary,
              onToggle: () => _toggle(s),
            );
          }),
        ],
      ),
    );
  }

  Future<void> _toggle(Subtask s) async {
    setState(() => _localState[s.id] = !((_localState[s.id] ?? s.isDone)));
    try {
      final db = ref.read(appDatabaseProvider);
      await db.subtasksDao.toggleSubtaskDone(
          s.id, !s.isDone, DateTime.now().millisecondsSinceEpoch);
    } catch (_) {
      if (mounted) setState(() => _localState.remove(s.id));
    }
  }
}

class _SubtaskRow extends StatelessWidget {
  final Subtask subtask;
  final bool isDone;
  final Color primary;
  final VoidCallback onToggle;

  const _SubtaskRow({
    required this.subtask,
    required this.isDone,
    required this.primary,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: GestureDetector(
        onTap: onToggle,
        behavior: HitTestBehavior.opaque,
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: isDone ? AppColors.statusDone : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: isDone ? AppColors.statusDone : primary.withOpacity(0.35),
                  width: 1.5,
                ),
              ),
              child: isDone
                  ? const Icon(Icons.check_rounded, size: 13, color: Colors.white)
                  : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                subtask.title,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                  color: isDone ? primary.withOpacity(0.4) : primary,
                  decoration: isDone ? TextDecoration.lineThrough : null,
                  decorationColor: primary.withOpacity(0.4),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Tags card
// ─────────────────────────────────────────────────────────────────────────────

class _TagsCard extends StatelessWidget {
  final List<Tag> tags;
  const _TagsCard({required this.tags});

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: tags.map((t) => TagChip(name: t.name)).toList(),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Delete confirmation bottom sheet
// ─────────────────────────────────────────────────────────────────────────────

class _DeleteSheet extends StatelessWidget {
  final String taskTitle;
  final VoidCallback onConfirm;

  const _DeleteSheet({required this.taskTitle, required this.onConfirm});

  @override
  Widget build(BuildContext context) {
    final isDark    = Theme.of(context).brightness == Brightness.dark;
    final primary   = isDark ? AppColors.textPrimaryDark   : AppColors.textPrimaryLight;
    final secondary = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final bottomPad = MediaQuery.of(context).padding.bottom;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: EdgeInsets.fromLTRB(24, 16, 24, 24 + bottomPad),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withOpacity(0.08)
                : Colors.white.withOpacity(0.75),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(
              top: BorderSide(
                color: Colors.white.withOpacity(isDark ? 0.12 : 0.5),
                width: 1.5,
              ),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36, height: 4,
                decoration: BoxDecoration(
                  color: primary.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Delete this task?',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: primary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '"$taskTitle" will be moved to trash\nand removed after 30 days.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 14,
                  color: secondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: primary,
                        side: BorderSide(color: primary.withOpacity(0.3)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(fontFamily: 'Nunito', fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: onConfirm,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.statusOverdue,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Delete',
                        style: TextStyle(fontFamily: 'Nunito', fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Sheet loading / error states
// ─────────────────────────────────────────────────────────────────────────────

class _SheetLoadingState extends StatelessWidget {
  const _SheetLoadingState();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: Container(
        color: isDark ? const Color(0xFF1A1A2E) : const Color(0xFFF0E8FD),
        child: const Center(
          child: CircularProgressIndicator(color: AppColors.accent),
        ),
      ),
    );
  }
}

class _SheetErrorState extends StatelessWidget {
  final VoidCallback onClose;
  const _SheetErrorState({required this.onClose});

  @override
  Widget build(BuildContext context) {
    final isDark   = Theme.of(context).brightness == Brightness.dark;
    final secondary = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: Container(
        color: isDark ? const Color(0xFF1A1A2E) : const Color(0xFFF0E8FD),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('Task not found', style: TextStyle(fontFamily: 'Nunito', color: secondary)),
            const SizedBox(height: 16),
            TextButton(onPressed: onClose, child: const Text('Close')),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Full-screen loading / error states
// ─────────────────────────────────────────────────────────────────────────────

class _LoadingScaffold extends StatelessWidget {
  const _LoadingScaffold();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.transparent,
      body: Center(child: CircularProgressIndicator(color: AppColors.accent)),
    );
  }
}

class _ErrorScaffold extends StatelessWidget {
  final VoidCallback onBack;
  const _ErrorScaffold({required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: onBack,
        ),
      ),
      body: Center(
        child: Text('Task not found', style: Theme.of(context).textTheme.bodyLarge),
      ),
    );
  }
}