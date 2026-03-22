import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/glass_theme.dart';

/// The priority levels a task can carry.
enum TaskPriority { low, medium, high, urgent }

/// Displays a task's priority either as a compact dot (in lists)
/// or as a full pill with a label (in Task Detail).
///
/// Usage:
/// ```dart
/// PriorityBadge(priority: TaskPriority.high)                 // dot (default)
/// PriorityBadge(priority: TaskPriority.urgent, showLabel: true) // pill
/// PriorityBadge.fromString('medium')
/// ```
class PriorityBadge extends StatefulWidget {
  final TaskPriority priority;

  /// When true, renders as a labelled pill. When false, renders as a dot.
  /// Defaults to false (dot) — use dots in lists, pills in Task Detail.
  final bool showLabel;

  const PriorityBadge({
    super.key,
    required this.priority,
    this.showLabel = false,
  });

  /// Convenience constructor — parses a raw priority string from the data layer.
  factory PriorityBadge.fromString(String value, {bool showLabel = false}) {
    final p = switch (value.toLowerCase()) {
      'medium' => TaskPriority.medium,
      'high'   => TaskPriority.high,
      'urgent' => TaskPriority.urgent,
      _        => TaskPriority.low,
    };
    return PriorityBadge(priority: p, showLabel: showLabel);
  }

  @override
  State<PriorityBadge> createState() => _PriorityBadgeState();
}

class _PriorityBadgeState extends State<PriorityBadge>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _pulseAnimation = Tween<double>(begin: 0.7, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    if (widget.priority == TaskPriority.urgent) {
      _pulseController.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(PriorityBadge old) {
    super.didUpdateWidget(old);
    if (widget.priority == TaskPriority.urgent) {
      _pulseController.repeat(reverse: true);
    } else {
      _pulseController.stop();
      _pulseController.value = 1.0;
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final config = _config(widget.priority);

    if (widget.priority == TaskPriority.urgent) {
      return FadeTransition(
        opacity: _pulseAnimation,
        child: _badge(config),
      );
    }

    return _badge(config);
  }

  Widget _badge(_PriorityConfig config) {
    if (!widget.showLabel) {
      // Dot-only mode — used in task lists
      return Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: config.color,
          shape: BoxShape.circle,
        ),
      );
    }

    // Pill mode — used in Task Detail
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: config.color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
        border: Border.all(color: config.color.withOpacity(0.5), width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: config.color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            config.label,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: config.color,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }

  static _PriorityConfig _config(TaskPriority priority) {
    return switch (priority) {
      TaskPriority.low    => _PriorityConfig(AppColors.priorityLow,    'Low'),
      TaskPriority.medium => _PriorityConfig(AppColors.priorityMedium, 'Medium'),
      TaskPriority.high   => _PriorityConfig(AppColors.priorityHigh,   'High'),
      TaskPriority.urgent => _PriorityConfig(AppColors.priorityUrgent, 'Urgent'),
    };
  }
}

class _PriorityConfig {
  final Color color;
  final String label;
  const _PriorityConfig(this.color, this.label);
}