import 'package:flutter/material.dart';
import '../models/task.dart';
import '../theme/glass_theme.dart';
import 'status_badge.dart';

/// A compact task pill used in the Week View grid and the Month View cells.
///
/// Shows a status colour dot + truncated title on a category-coloured background.
///
/// State indicators (shown instead of the status dot when applicable):
///   ↩  [isRolledOver]     — pending task that has carried forward past its origin date
///   ⚠  [isOngoingPastDue] — ongoing task that has passed its due date (amber tint)
///
/// Usage:
/// ```dart
/// TaskChip(
///   title: 'Team Meeting',
///   categoryColor: Color(0xFF4CAF50),
///   status: TaskStatus.ongoing,
///   task: task,
///   viewDay: day,
/// )
/// ```
class TaskChip extends StatelessWidget {
  final String title;
  final Color categoryColor;
  final TaskStatus status;

  /// The full task model — used to derive rollover and past-due state.
  final Task? task;

  /// The calendar day this chip is being rendered on — needed for rollover check.
  final DateTime? viewDay;

  /// If this task started before the visible period, show a left arrow.
  final bool continuesLeft;

  /// If this task ends after the visible period, show a right arrow.
  final bool continuesRight;

  /// When true the chip spans the full row width (multi-day ongoing task).
  final bool isSpanning;

  final VoidCallback? onTap;

  const TaskChip({
    super.key,
    required this.title,
    required this.categoryColor,
    required this.status,
    this.task,
    this.viewDay,
    this.continuesLeft  = false,
    this.continuesRight = false,
    this.isSpanning     = false,
    this.onTap,
  });

  // ── Derived state ─────────────────────────────────────────────────────────

  bool get _isRolledOver =>
      task != null && viewDay != null && task!.isRolledOver(viewDay!);

  bool get _isOngoingPastDue => task?.isOngoingPastDue ?? false;

  static const Color _rolloverColor  = Color(0xFF6C63FF);
  static const Color _pastDueColor   = Color(0xFFF59E0B);

  Color get _resolvedColor {
    if (_isOngoingPastDue) return _pastDueColor;
    if (_isRolledOver)     return _rolloverColor;
    return categoryColor;
  }

  Color get _statusDotColor {
    if (_isOngoingPastDue) return _pastDueColor;
    if (_isRolledOver)     return _rolloverColor.withOpacity(0.8);
    return switch (status) {
      TaskStatus.pending => const Color(0xFFFFA726),
      TaskStatus.ongoing => const Color(0xFF42A5F5),
      TaskStatus.done    => const Color(0xFF66BB6A),
      TaskStatus.overdue => const Color(0xFFEF5350),
    };
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final clr    = _resolvedColor;
    final radius = BorderRadius.horizontal(
      left:  Radius.circular(continuesLeft  ? 4 : AppSpacing.radiusFull),
      right: Radius.circular(continuesRight ? 4 : AppSpacing.radiusFull),
    );

    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: clr.withOpacity(0.18),
          borderRadius: radius,
          border: Border.all(
            color: clr.withOpacity(0.50),
            width: 1.5,
          ),
        ),
        child: Row(
          mainAxisSize: isSpanning ? MainAxisSize.max : MainAxisSize.min,
          children: [
            if (continuesLeft) ...[
              Icon(Icons.chevron_left, size: 12, color: clr),
              const SizedBox(width: 2),
            ] else ...[
              // State icon takes priority over the plain status dot
              if (_isOngoingPastDue)
                Padding(
                  padding: const EdgeInsets.only(right: 5),
                  child: Icon(Icons.warning_amber_rounded, size: 10, color: _pastDueColor),
                )
              else if (_isRolledOver)
                Padding(
                  padding: const EdgeInsets.only(right: 5),
                  child: Icon(Icons.replay_rounded, size: 10, color: _rolloverColor.withOpacity(0.8)),
                )
              else ...[
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: _statusDotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
              ],
            ],

            Flexible(
              child: Text(
                title,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: clr,
                ),
              ),
            ),

            if (continuesRight) ...[
              const SizedBox(width: 2),
              Icon(Icons.chevron_right, size: 12, color: clr),
            ],
          ],
        ),
      ),
    );
  }
}

/// A "+N more" overflow chip shown in week/month cells when tasks exceed the visible limit.
class MoreTasksChip extends StatelessWidget {
  final int count;
  final VoidCallback? onTap;

  const MoreTasksChip({super.key, required this.count, this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 20,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withOpacity(0.08)
              : Colors.black.withOpacity(0.06),
          borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
        ),
        child: Text(
          '+$count more',
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: isDark
                ? const Color(0xFF9CA3AF)
                : const Color(0xFF6B7280),
          ),
        ),
      ),
    );
  }
}