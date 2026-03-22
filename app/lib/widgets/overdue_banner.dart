import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/glass_theme.dart';

/// A slim warning banner shown at the top of the Day View when
/// the selected day has overdue tasks.
///
/// Tapping the arrow navigates to the full overdue list.
///
/// Usage:
/// ```dart
/// OverdueBanner(
///   count: 3,
///   onTap: () => context.go(AppRoutes.dashboard), // scrolls to overdue card
/// )
/// ```
class OverdueBanner extends StatelessWidget {
  final int count;
  final VoidCallback? onTap;

  const OverdueBanner({
    super.key,
    required this.count,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(
          horizontal: AppSpacing.screenPadding,
          vertical: AppSpacing.spaceSM,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.spaceMD,
          vertical: 10,
        ),
        decoration: BoxDecoration(
          color: AppColors.statusOverdue.withOpacity(isDark ? 0.20 : 0.10),
          borderRadius: BorderRadius.circular(AppSpacing.radiusMD),
          border: Border.all(
            color: AppColors.statusOverdue.withOpacity(0.45),
            width: 1.5,
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: AppColors.statusOverdue,
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                count == 1
                    ? '1 overdue task'
                    : '$count overdue tasks',
                style: const TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.statusOverdue,
                ),
              ),
            ),
            Icon(
              Icons.arrow_forward_ios,
              color: AppColors.statusOverdue,
              size: 13,
            ),
          ],
        ),
      ),
    );
  }
}