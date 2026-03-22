import 'package:flutter/material.dart';
import 'dart:ui';
import '../theme/app_colors.dart';
import '../theme/glass_theme.dart';
import 'status_badge.dart';
import 'priority_badge.dart';
import 'category_chip.dart';

/// A full-height task card used in the Dashboard sections, Search results,
/// and the Day View timeline.
///
/// Features:
/// - Category colour left bar (4dp)
/// - Title + StatusBadge row
/// - CategoryChip + PriorityBadge + due date row
/// - Overdue state: red tinted border + "Overdue" badge
/// - Done state: reduced opacity + strikethrough title
/// - Swipe right → done (green reveal)
/// - Swipe left → delete (red reveal)
/// - Long press → triggers [onLongPress] for multi-select
///
/// Usage:
/// ```dart
/// TaskCard(
///   taskId: task.id,
///   title: task.title,
///   status: TaskStatus.pending,
///   priority: TaskPriority.high,
///   categoryName: 'Work',
///   categoryColor: Color(0xFF4CAF50),
///   dueAt: task.dueAt,
///   isOverdue: task.isOverdue,
///   onTap: () => context.push(AppRoutes.taskDetailPath(task.id)),
///   onMarkDone: () => ref.read(taskProvider.notifier).markDone(task.id),
///   onDelete: () => ref.read(taskProvider.notifier).delete(task.id),
/// )
/// ```
class TaskCard extends StatelessWidget {
  final String taskId;
  final String title;
  final TaskStatus status;
  final TaskPriority priority;
  final String? categoryName;
  final Color? categoryColor;
  final DateTime? dueAt;
  final bool isOverdue;
  final bool isDone;

  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onMarkDone;
  final VoidCallback? onDelete;

  const TaskCard({
    super.key,
    required this.taskId,
    required this.title,
    required this.status,
    required this.priority,
    this.categoryName,
    this.categoryColor,
    this.dueAt,
    this.isOverdue = false,
    this.isDone    = false,
    this.onTap,
    this.onLongPress,
    this.onMarkDone,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: ValueKey('task_card_$taskId'),
      // Swipe right → mark done
      background: _SwipeBackground(
        alignment: Alignment.centerLeft,
        color: AppColors.statusDone,
        icon: Icons.check_circle_outline,
        label: 'Done',
      ),
      // Swipe left → delete
      secondaryBackground: _SwipeBackground(
        alignment: Alignment.centerRight,
        color: AppColors.statusOverdue,
        icon: Icons.delete_outline,
        label: 'Delete',
      ),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          onMarkDone?.call();
          return false; // don't actually remove — status change handles it
        } else {
          onDelete?.call();
          return false; // caller handles removal after confirmation
        }
      },
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Opacity(
          opacity: isDone ? 0.55 : 1.0,
          child: _CardBody(
            title: title,
            status: status,
            priority: priority,
            categoryName: categoryName,
            categoryColor: categoryColor,
            dueAt: dueAt,
            isOverdue: isOverdue,
            isDone: isDone,
          ),
        ),
      ),
    );
  }
}

// ── Card body (glass surface + content) ───────────────────────────────────────

class _CardBody extends StatelessWidget {
  final String title;
  final TaskStatus status;
  final TaskPriority priority;
  final String? categoryName;
  final Color? categoryColor;
  final DateTime? dueAt;
  final bool isOverdue;
  final bool isDone;

  const _CardBody({
    required this.title,
    required this.status,
    required this.priority,
    this.categoryName,
    this.categoryColor,
    this.dueAt,
    required this.isOverdue,
    required this.isDone,
  });

  @override
  Widget build(BuildContext context) {
    final isDark     = Theme.of(context).brightness == Brightness.dark;
    final accentBar  = categoryColor ?? AppColors.accent;
    final fillOpacity   = isDark ? 0.08 : 0.25;
    final borderOpacity = isDark ? 0.15 : 0.40;

    // Overdue gets a red tint on the border
    final borderColor = isOverdue
        ? AppColors.statusOverdue.withOpacity(0.5)
        : Colors.white.withOpacity(borderOpacity);

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppSpacing.radiusLG),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 72),
          decoration: BoxDecoration(
            color: isOverdue
                ? AppColors.statusOverdue.withOpacity(0.06)
                : Colors.white.withOpacity(fillOpacity),
            borderRadius: BorderRadius.circular(AppSpacing.radiusLG),
            border: Border.all(color: borderColor, width: 1.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(isDark ? 0.3 : 0.08),
                blurRadius: 20,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Category left bar
                Container(
                  width: 4,
                  decoration: BoxDecoration(
                    color: accentBar,
                    borderRadius: const BorderRadius.only(
                      topLeft:    Radius.circular(AppSpacing.radiusLG),
                      bottomLeft: Radius.circular(AppSpacing.radiusLG),
                    ),
                  ),
                ),
                // Content
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // Row 1: title + status badge
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Nunito',
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? const Color(0xFFF5F5F5)
                                      : const Color(0xFF1A1A2E),
                                  decoration: isDone
                                      ? TextDecoration.lineThrough
                                      : TextDecoration.none,
                                  decorationColor: isDark
                                      ? const Color(0xFF9CA3AF)
                                      : const Color(0xFF6B7280),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            StatusBadge(status: isOverdue ? TaskStatus.overdue : status),
                          ],
                        ),
                        const SizedBox(height: 6),
                        // Row 2: category + priority + due date
                        Row(
                          children: [
                            if (categoryName != null && categoryColor != null) ...[
                              CategoryChip(
                                name: categoryName!,
                                color: categoryColor!,
                              ),
                              const SizedBox(width: 6),
                            ],
                            PriorityBadge(priority: priority),
                            if (dueAt != null) ...[
                              const SizedBox(width: 8),
                              _DueLabel(
                                dueAt: dueAt!,
                                isOverdue: isOverdue,
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Due date label ────────────────────────────────────────────────────────────

class _DueLabel extends StatelessWidget {
  final DateTime dueAt;
  final bool isOverdue;

  const _DueLabel({required this.dueAt, required this.isOverdue});

  String _format(DateTime dt) {
    final now   = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date  = DateTime(dt.year, dt.month, dt.day);
    final diff  = date.difference(today).inDays;

    if (diff == 0)  return 'Today';
    if (diff == 1)  return 'Tomorrow';
    if (diff == -1) return 'Yesterday';
    if (diff < -1)  return '${diff.abs()}d overdue';

    // e.g. "12 Mar"
    const months = ['Jan','Feb','Mar','Apr','May','Jun',
                    'Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${dt.day} ${months[dt.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    final color = isOverdue
        ? AppColors.statusOverdue
        : const Color(0xFF6B7280);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.schedule, size: 11, color: color),
        const SizedBox(width: 3),
        Text(
          _format(dueAt),
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}

// ── Swipe reveal background ───────────────────────────────────────────────────

class _SwipeBackground extends StatelessWidget {
  final AlignmentGeometry alignment;
  final Color color;
  final IconData icon;
  final String label;

  const _SwipeBackground({
    required this.alignment,
    required this.color,
    required this.icon,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLG),
      ),
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 22),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Nunito',
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}