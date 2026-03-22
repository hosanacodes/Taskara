import 'package:flutter/material.dart';
import '../theme/glass_theme.dart';

/// A pill chip showing a category's colour dot and name.
///
/// Background: category colour at 15% opacity
/// Border: category colour at 40% opacity
/// Text: category colour at full opacity
///
/// Usage:
/// ```dart
/// CategoryChip(name: 'Work', color: Color(0xFF4CAF50))
/// CategoryChip(name: 'Health', color: Color(0xFFE91E63), compact: true)
/// ```
class CategoryChip extends StatelessWidget {
  final String name;
  final Color color;

  /// When true, omits the label and shows only the coloured dot.
  /// Useful in very tight spaces like the week view task chip.
  final bool dotOnly;

  const CategoryChip({
    super.key,
    required this.name,
    required this.color,
    this.dotOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    if (dotOnly) {
      return Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
        border: Border.all(
          color: color.withOpacity(0.40),
          width: 1.5,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            name,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}