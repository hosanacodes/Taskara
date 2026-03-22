import 'package:flutter/material.dart';
import '../theme/glass_theme.dart';
import 'status_badge.dart';

/// A compact task pill used in the Week View grid and the Day View all-day strip.
///
/// Shows a status colour dot + truncated title on a category-coloured background.
/// For multi-day ongoing tasks, [continuesLeft] / [continuesRight] add arrow indicators.
///
/// Usage:
/// ```dart
/// TaskChip(
///   title: 'Team Meeting',
///   categoryColor: Color(0xFF4CAF50),
///   status: TaskStatus.ongoing,
/// )
/// ```
class TaskChip extends StatelessWidget {
  final String title;
  final Color categoryColor;
  final TaskStatus status;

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
    this.continuesLeft  = false,
    this.continuesRight = false,
    this.isSpanning     = false,
    this.onTap,
  });

  Color get _statusDotColor {
    return switch (status) {
      TaskStatus.pending  => const Color(0xFFFFA726),
      TaskStatus.ongoing  => const Color(0xFF42A5F5),
      TaskStatus.done     => const Color(0xFF66BB6A),
      TaskStatus.overdue  => const Color(0xFFEF5350),
    };
  }

  @override
  Widget build(BuildContext context) {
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
          color: categoryColor.withOpacity(0.20),
          borderRadius: radius,
          border: Border.all(
            color: categoryColor.withOpacity(0.50),
            width: 1.5,
          ),
        ),
        child: Row(
          mainAxisSize: isSpanning ? MainAxisSize.max : MainAxisSize.min,
          children: [
            if (continuesLeft) ...[
              Icon(Icons.chevron_left, size: 12, color: categoryColor),
              const SizedBox(width: 2),
            ] else ...[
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
            Flexible(
              child: Text(
                title,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: categoryColor,
                ),
              ),
            ),
            if (continuesRight) ...[
              const SizedBox(width: 2),
              Icon(Icons.chevron_right, size: 12, color: categoryColor),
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