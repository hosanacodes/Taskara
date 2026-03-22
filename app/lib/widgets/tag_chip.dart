import 'package:flutter/material.dart';
import '../theme/glass_theme.dart';

/// A compact pill chip for a tag label.
///
/// Shows "#tagname" with a grey outlined pill.
///
/// Usage:
/// ```dart
/// TagChip(name: 'work')
/// TagChip(name: 'q2-planning')
/// ```
class TagChip extends StatelessWidget {
  final String name;

  const TagChip({super.key, required this.name});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final labelColor = isDark
        ? const Color(0xFF9CA3AF) // textSecondaryDark
        : const Color(0xFF6B7280); // textSecondaryLight

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
        border: Border.all(
          color: labelColor.withOpacity(0.40),
          width: 1.5,
        ),
      ),
      child: Text(
        '#$name',
        style: TextStyle(
          fontFamily: 'Nunito',
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: labelColor,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}