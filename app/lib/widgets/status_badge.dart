import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/glass_theme.dart';

/// The status values a task can hold.
enum TaskStatus { pending, ongoing, done, overdue }

/// A compact pill badge showing a task's status.
///
/// Usage:
/// ```dart
/// StatusBadge(status: TaskStatus.pending)
/// StatusBadge.fromString('ongoing')
/// ```
class StatusBadge extends StatelessWidget {
  final TaskStatus status;

  const StatusBadge({super.key, required this.status});

  /// Convenience constructor — parses a raw status string from the data layer.
  factory StatusBadge.fromString(String value) {
    final s = switch (value.toLowerCase()) {
      'ongoing'  => TaskStatus.ongoing,
      'done'     => TaskStatus.done,
      'overdue'  => TaskStatus.overdue,
      _          => TaskStatus.pending,
    };
    return StatusBadge(status: s);
  }

  @override
  Widget build(BuildContext context) {
    final config = _config(status);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: config.color,
        borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
      ),
      child: Text(
        config.label,
        style: const TextStyle(
          fontFamily: 'Nunito',
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  static _BadgeConfig _config(TaskStatus status) {
    return switch (status) {
      TaskStatus.pending  => _BadgeConfig(AppColors.statusPending,  'Pending'),
      TaskStatus.ongoing  => _BadgeConfig(AppColors.statusOngoing,  'Ongoing'),
      TaskStatus.done     => _BadgeConfig(AppColors.statusDone,     'Done'),
      TaskStatus.overdue  => _BadgeConfig(AppColors.statusOverdue,  'Overdue'),
    };
  }
}

class _BadgeConfig {
  final Color color;
  final String label;
  const _BadgeConfig(this.color, this.label);
}