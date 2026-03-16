import 'dart:ui';
import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Glassmorphism helpers for Taskara.
/// Use [GlassTheme.of(context)] to get the right recipe for the current theme.
class GlassTheme {
  final BoxDecoration decoration;
  final double blurSigma;

  const GlassTheme._({
    required this.decoration,
    required this.blurSigma,
  });

  // ── Light glass ───────────────────────────────────────────────────────────

  static const GlassTheme light = GlassTheme._(
    blurSigma: 12,
    decoration: BoxDecoration(
      color: AppColors.glassFillLight,
      borderRadius: BorderRadius.all(Radius.circular(AppSpacing.radiusLG)),
      border: Border.fromBorderSide(
        BorderSide(color: AppColors.glassBorderLight, width: 1.5),
      ),
      boxShadow: [
        BoxShadow(
          color: AppColors.glassShadowLight,
          blurRadius: 20,
          spreadRadius: 0,
          offset: Offset(0, 4),
        ),
      ],
    ),
  );

  // ── Dark glass ────────────────────────────────────────────────────────────

  static const GlassTheme dark = GlassTheme._(
    blurSigma: 12,
    decoration: BoxDecoration(
      color: AppColors.glassFillDark,
      borderRadius: BorderRadius.all(Radius.circular(AppSpacing.radiusLG)),
      border: Border.fromBorderSide(
        BorderSide(color: AppColors.glassBorderDark, width: 1.5),
      ),
      boxShadow: [
        BoxShadow(
          color: AppColors.glassShadowDark,
          blurRadius: 20,
          spreadRadius: 0,
          offset: Offset(0, 4),
        ),
      ],
    ),
  );

  /// Returns the correct glass theme based on current [BuildContext] brightness.
  static GlassTheme of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }
}

/// A ready-to-use glass container widget.
/// Wraps [child] in a [BackdropFilter] + [Container] with glassmorphism styling.
class GlassContainer extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final BorderRadius? borderRadius;
  final double? width;
  final double? height;

  const GlassContainer({
    super.key,
    required this.child,
    this.padding,
    this.borderRadius,
    this.width,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    final glass = GlassTheme.of(context);
    final radius = borderRadius ??
        const BorderRadius.all(Radius.circular(AppSpacing.radiusLG));

    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: glass.blurSigma,
          sigmaY: glass.blurSigma,
        ),
        child: Container(
          width: width,
          height: height,
          padding: padding ?? const EdgeInsets.all(AppSpacing.spaceMD),
          decoration: glass.decoration.copyWith(borderRadius: radius),
          child: child,
        ),
      ),
    );
  }
}

/// Spacing and radius constants — used throughout the app.
abstract class AppSpacing {
  static const double spaceXS  = 4.0;
  static const double spaceSM  = 8.0;
  static const double spaceMD  = 16.0;
  static const double spaceLG  = 24.0;
  static const double spaceXL  = 32.0;
  static const double spaceXXL = 48.0;

  static const double radiusSM   = 8.0;
  static const double radiusMD   = 12.0;
  static const double radiusLG   = 20.0;
  static const double radiusXL   = 28.0;
  static const double radiusFull = 999.0;

  static const double screenPadding = 20.0;
}