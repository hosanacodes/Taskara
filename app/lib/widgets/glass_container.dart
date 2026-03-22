// Re-exports the core GlassContainer from the theme layer and adds a
// GlassCard convenience widget used throughout the app.

export '../theme/glass_theme.dart' show GlassContainer, GlassTheme, AppSpacing;

import 'package:flutter/material.dart';
import '../theme/glass_theme.dart';

/// A glass card with a standard 16dp padding and radiusLG corners.
/// Use this for all dashboard sections, detail cards, and form sections.
///
/// If you need custom padding or radius, use [GlassContainer] directly.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius? borderRadius;
  final double? width;

  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.spaceMD),
    this.borderRadius,
    this.width,
  });

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      padding: padding,
      borderRadius: borderRadius,
      width: width,
      child: child,
    );
  }
}