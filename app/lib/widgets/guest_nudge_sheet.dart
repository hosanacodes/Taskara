// lib/widgets/guest_nudge_sheet.dart
//
// Reusable bottom sheet shown when a guest taps the lock icon (dashboard app bar)
// or tries to access a locked feature (export, sync). Also used by settings screen.
//
// Usage:
//   GuestNudgeSheet.show(context);

import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:taskara/theme/app_colors.dart';
import 'package:taskara/router/app_router.dart';

class GuestNudgeSheet extends StatelessWidget {
  const GuestNudgeSheet({super.key});

  /// Show the sheet from any screen.
  static void show(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => const GuestNudgeSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark     = Theme.of(context).brightness == Brightness.dark;
    final primary    = isDark ? AppColors.textPrimaryDark   : AppColors.textPrimaryLight;
    final secondary  = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final bottomPad  = MediaQuery.of(context).padding.bottom;

    final fillOpacity   = isDark ? 0.10 : 0.30;
    final borderOpacity = isDark ? 0.15 : 0.40;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(fillOpacity),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(
              top:  BorderSide(color: Colors.white.withOpacity(borderOpacity), width: 1.5),
              left: BorderSide(color: Colors.white.withOpacity(borderOpacity), width: 1.5),
              right:BorderSide(color: Colors.white.withOpacity(borderOpacity), width: 1.5),
            ),
          ),
          padding: EdgeInsets.fromLTRB(24, 16, 24, bottomPad + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Drag handle ─────────────────────────────────────────────
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 24),
                decoration: BoxDecoration(
                  color: primary.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),

              // ── Icon ────────────────────────────────────────────────────
              Container(
                width: 56,
                height: 56,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: AppColors.accent.withOpacity(0.12),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.accent.withOpacity(0.3),
                    width: 1.5,
                  ),
                ),
                child: const Icon(
                  Icons.cloud_upload_outlined,
                  color: AppColors.accent,
                  size: 26,
                ),
              ),

              // ── Title ───────────────────────────────────────────────────
              Text(
                'Back up your tasks',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: primary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),

              // ── Subtitle ─────────────────────────────────────────────
              Text(
                'You\'re using guest mode — your tasks are saved locally only. '
                'Create a free account to back them up to the cloud and access '
                'them from any device.',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                  color: secondary,
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),

              // ── Sign up button ───────────────────────────────────────
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    context.push(AppRoutes.register);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Create a free account',
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // ── Maybe later ──────────────────────────────────────────
              SizedBox(
                width: double.infinity,
                height: 48,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: TextButton.styleFrom(
                    foregroundColor: secondary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Maybe later',
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}