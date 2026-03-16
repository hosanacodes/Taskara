import 'package:flutter/material.dart';

/// All colour constants for Taskara.
/// Single source of truth — never hardcode colours elsewhere.
abstract class AppColors {
  // ── Background Gradients ──────────────────────────────────────────────────

  static const LinearGradient lightBackground = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFE8F4FD), Color(0xFFF0E8FD)],
  );

  static const LinearGradient darkBackground = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0F0F1A), Color(0xFF1A0F2E)],
  );

  // ── App Accent ────────────────────────────────────────────────────────────

  static const Color accent = Color(0xFF7C4DFF); // Purple

  // ── Status Colours ────────────────────────────────────────────────────────

  static const Color statusPending = Color(0xFFFFA726); // Amber
  static const Color statusOngoing = Color(0xFF42A5F5); // Blue
  static const Color statusDone    = Color(0xFF66BB6A); // Green
  static const Color statusOverdue = Color(0xFFEF5350); // Red

  // ── Priority Colours ──────────────────────────────────────────────────────

  static const Color priorityLow    = Color(0xFF9E9E9E); // Grey
  static const Color priorityMedium = Color(0xFF42A5F5); // Blue
  static const Color priorityHigh   = Color(0xFFFF7043); // Orange
  static const Color priorityUrgent = Color(0xFFEF5350); // Red

  // ── Glassmorphism — Light ─────────────────────────────────────────────────

  static const Color glassFillLight   = Color(0x40FFFFFF); // white 25%
  static const Color glassBorderLight = Color(0x66FFFFFF); // white 40%
  static const Color glassShadowLight = Color(0x14000000); // black 8%

  // ── Glassmorphism — Dark ──────────────────────────────────────────────────

  static const Color glassFillDark   = Color(0x14FFFFFF); // white 8%
  static const Color glassBorderDark = Color(0x26FFFFFF); // white 15%
  static const Color glassShadowDark = Color(0x4D000000); // black 30%

  // ── Text ──────────────────────────────────────────────────────────────────

  static const Color textPrimaryLight   = Color(0xFF1A1A2E);
  static const Color textSecondaryLight = Color(0xFF6B7280);
  static const Color textPrimaryDark    = Color(0xFFF5F5F5);
  static const Color textSecondaryDark  = Color(0xFF9CA3AF);

  // ── Nav Bar ───────────────────────────────────────────────────────────────

  static const Color navActiveLight   = Color(0xFF7C4DFF);
  static const Color navInactiveLight = Color(0xFF9CA3AF);
  static const Color navActiveDark    = Color(0xFF7C4DFF);
  static const Color navInactiveDark  = Color(0xFF6B7280);
}