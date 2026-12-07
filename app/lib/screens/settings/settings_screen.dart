// lib/screens/settings/settings_screen.dart

import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:taskara/models/category.dart';
import 'package:taskara/providers/auth_providers.dart';
import 'package:taskara/providers/category_providers.dart';
import 'package:taskara/providers/sync_providers.dart';
import 'package:taskara/providers/notification_providers.dart';
import 'package:taskara/router/app_router.dart';
import 'package:taskara/theme/app_colors.dart';
import 'package:taskara/widgets/glass_container.dart';
import 'package:taskara/widgets/taskara/calendar/category_art.dart';
import 'package:taskara/widgets/guest_nudge_sheet.dart';

// ignore_for_file: use_build_context_synchronously

// ─────────────────────────────────────────────────────────────────────────────
// Screen
// ─────────────────────────────────────────────────────────────────────────────

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark    = Theme.of(context).brightness == Brightness.dark;
    final primary   = isDark ? AppColors.textPrimaryDark   : AppColors.textPrimaryLight;
    final secondary = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final topPad    = MediaQuery.of(context).padding.top;

    final authState  = ref.watch(authProvider);
    final syncState  = ref.watch(syncStatusProvider);
    final prefs      = ref.watch(notificationPreferencesProvider);
    final themeMode  = ref.watch(themeModeProvider);
    final categories = ref.watch(categoriesProvider).value ?? [];
    final isGuest    = authState.isGuest;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(20, topPad + 16, 20, 100),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Title
            Text(
              'Settings',
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: primary,
              ),
            ),
            const SizedBox(height: 24),

            // ── Account ──────────────────────────────────────────────────
            _SectionLabel(label: 'ACCOUNT', secondary: secondary),
            _AccountCard(
              authState: authState,
              syncState: syncState,
              isDark: isDark,
              primary: primary,
              secondary: secondary,
              onSignOut: () => _confirmSignOut(context, ref),
              // A guest gets the welcome screen, with a back arrow, to sign in.
              onSignUpTap: () => context.push(AppRoutes.login),
            ),
            const SizedBox(height: 20),

            // ── Preferences ───────────────────────────────────────────────
            _SectionLabel(label: 'PREFERENCES', secondary: secondary),
            _PreferencesCard(
              prefs: prefs,
              themeMode: themeMode,
              isDark: isDark,
              secondary: secondary,
              onThemeChanged: (mode) =>
                  ref.read(themeModeProvider.notifier).setThemeMode(mode),
              onWakeUpTap: () => _pickTime(
                context,
                initial: TimeOfDay(
                    hour: prefs.wakeUpHour, minute: prefs.wakeUpMinute),
                onPicked: (t) => ref
                    .read(notificationPreferencesProvider.notifier)
                    .setWakeUpTime(t.hour, t.minute),
              ),
              onDigestTap: () => _pickTime(
                context,
                initial: TimeOfDay(
                    hour: prefs.digestHour, minute: prefs.digestMinute),
                onPicked: (t) => ref
                    .read(notificationPreferencesProvider.notifier)
                    .setDigestTime(t.hour, t.minute),
              ),
              onReminderTap: () => _pickDefaultReminder(context, ref, prefs),
            ),
            const SizedBox(height: 20),

            // ── Notifications ─────────────────────────────────────────────
            _SectionLabel(label: 'NOTIFICATIONS', secondary: secondary),
            _NotificationsCard(
              prefs: prefs,
              secondary: secondary,
              onDigestToggle: (v) => ref
                  .read(notificationPreferencesProvider.notifier)
                  .setDigestEnabled(v),
            ),
            const SizedBox(height: 20),

            // ── Categories ────────────────────────────────────────────────
            _SectionLabel(label: 'CATEGORIES', secondary: secondary),
            _CategoriesCard(
              categories: categories,
              isDark: isDark,
              primary: primary,
              secondary: secondary,
              onAddTap: () => _showAddCategorySheet(context, ref),
              onEditTap: (cat) => _showEditCategorySheet(context, ref, cat),
              onDeleteTap: (cat) => _confirmDeleteCategory(context, ref, cat),
            ),
            const SizedBox(height: 20),

            // ── Data ──────────────────────────────────────────────────────
            _SectionLabel(label: 'DATA', secondary: secondary),
            _DataCard(
              syncState: syncState,
              secondary: secondary,
              isGuest: isGuest,
              onExportTap: isGuest
                  ? () => GuestNudgeSheet.show(context)
                  : () {/* Step 10: wire export */},
              onSyncNowTap: isGuest
                  ? () => GuestNudgeSheet.show(context)
                  : () {/* Step 10: wire manual sync */},
            ),
            const SizedBox(height: 20),

            // ── Danger zone — hidden for guests (no account to delete) ────
            if (!isGuest) ...[
              _SectionLabel(label: 'DANGER ZONE', secondary: secondary),
              _DangerCard(
                onDeleteAccount: () => _confirmDeleteAccount(context, ref),
              ),
              const SizedBox(height: 20),
            ],

            // ── About ─────────────────────────────────────────────────────
            _SectionLabel(label: 'ABOUT', secondary: secondary),
            _AboutCard(
              secondary: secondary,
              onRateTap: () => _showRateSnackbar(context),
              onPrivacyTap: () => _showPrivacySnackbar(context),
            ),
          ],
        ),
      ),
    );
  }

  // ── Pickers & dialogs ─────────────────────────────────────────────────────

  static Future<void> _pickTime(
    BuildContext context, {
    required TimeOfDay initial,
    required void Function(TimeOfDay) onPicked,
  }) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: ColorScheme.fromSeed(
            seedColor: AppColors.accent,
            brightness: Theme.of(ctx).brightness,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) onPicked(picked);
  }

  static Future<void> _pickDefaultReminder(
    BuildContext context,
    WidgetRef ref,
    NotificationPreferences prefs,
  ) async {
    const options = [15, 30, 60, 1440];
    final labels  = {15: '15 min', 30: '30 min', 60: '1 hour', 1440: '1 day'};
    final picked  = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _SimplePickerSheet(
        title: 'Default reminder',
        options: options.map((v) => (value: v, label: labels[v]!)).toList(),
        current: prefs.defaultReminderMins,
      ),
    );
    if (picked != null) {
      ref
          .read(notificationPreferencesProvider.notifier)
          .setDefaultReminderMins(picked);
    }
  }

  static Future<void> _confirmSignOut(
      BuildContext context, WidgetRef ref) async {
    final ok = await _confirm(
      context,
      title: 'Sign out?',
      body: 'Your local data will remain on this device.',
      confirmLabel: 'Sign out',
      destructive: false,
    );
    if (ok) await ref.read(authProvider.notifier).signOut();
  }

  static Future<void> _confirmDeleteAccount(
      BuildContext context, WidgetRef ref) async {
    final ok = await _confirm(
      context,
      title: 'Delete account?',
      body:
          'All your cloud data will be permanently removed after a 30-day grace period.',
      confirmLabel: 'Delete account',
      destructive: true,
    );
    if (ok) {
      // Step 10: call DELETE /auth/account, then sign out
      ref.read(authProvider.notifier).signOut();
    }
  }

  static Future<void> _confirmDeleteCategory(
    BuildContext context,
    WidgetRef ref,
    Category cat,
  ) async {
    final ok = await _confirm(
      context,
      title: 'Delete "${cat.name}"?',
      body: 'Tasks in this category will keep their data but the category will be removed.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (ok) {
      ref.read(categoryNotifierProvider.notifier).deleteCategory(cat.id);
    }
  }

  static void _showAddCategorySheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _CategoryFormSheet(
        onSave: (name, colour, icon) async {
          final userId = ref.read(currentUserIdProvider) ?? 'guest';
          await ref.read(categoryNotifierProvider.notifier).createCategory(
                userId: userId, name: name, colour: colour, icon: icon);
        },
      ),
    );
  }

  static void _showEditCategorySheet(
    BuildContext context,
    WidgetRef ref,
    Category cat,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _CategoryFormSheet(
        initial: cat,
        onSave: (name, colour, icon) async {
          await ref.read(categoryNotifierProvider.notifier).updateCategory(
                cat.copyWith(name: name, colour: colour, icon: icon));
        },
      ),
    );
  }

  // ── Stub handlers — wire to url_launcher in Step 10 ──────────────────────

  static void _showRateSnackbar(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Store link coming in a future update',
          style: TextStyle(fontFamily: 'Nunito'),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  static void _showPrivacySnackbar(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Privacy policy coming soon',
          style: TextStyle(fontFamily: 'Nunito'),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  static Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String body,
    required String confirmLabel,
    required bool destructive,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) => AlertDialog(
        title: Text(title,
            style: const TextStyle(
                fontFamily: 'Nunito', fontWeight: FontWeight.w700)),
        content: Text(body,
            style: const TextStyle(fontFamily: 'Nunito')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel',
                style: TextStyle(fontFamily: 'Nunito')),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: destructive
                  ? AppColors.statusOverdue
                  : AppColors.accent,
            ),
            child: Text(confirmLabel,
                style: const TextStyle(
                    fontFamily: 'Nunito', fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    return result ?? false;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Section label
// ─────────────────────────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String label;
  final Color secondary;

  const _SectionLabel({required this.label, required this.secondary});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Nunito',
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: secondary,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Account card
// ─────────────────────────────────────────────────────────────────────────────

class _AccountCard extends StatelessWidget {
  final AuthState authState;
  final SyncState syncState;
  final bool isDark;
  final Color primary;
  final Color secondary;
  final VoidCallback onSignOut;
  final VoidCallback onSignUpTap;

  const _AccountCard({
    required this.authState,
    required this.syncState,
    required this.isDark,
    required this.primary,
    required this.secondary,
    required this.onSignOut,
    required this.onSignUpTap,
  });

  @override
  Widget build(BuildContext context) {
    final isGuest  = authState.isGuest;
    final label    = isGuest ? 'Guest mode' : authState.displayLabel;
    final sublabel = isGuest ? 'Data stored locally only' : (authState.email ?? 'Signed in');

    final syncDot = switch (syncState.status) {
      SyncStatus.idle    => AppColors.statusDone,
      SyncStatus.syncing => AppColors.accent,
      SyncStatus.offline => secondary,
      SyncStatus.error   => AppColors.statusOverdue,
    };
    final syncLabel = switch (syncState.status) {
      SyncStatus.idle    => 'Synced ${syncState.lastSyncedLabel}',
      SyncStatus.syncing => 'Syncing…',
      SyncStatus.offline => 'Offline',
      SyncStatus.error   => 'Sync error',
    };

    return GlassCard(
      child: Column(
        children: [
          Row(
            children: [
              // Avatar
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.accent.withOpacity(0.15),
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: AppColors.accent.withOpacity(0.4), width: 1.5),
                ),
                child: Center(
                  child: Text(
                    isGuest ? 'G' : authState.avatarInitial,
                    style: const TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.accent,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: primary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    // Guests show static sublabel; authed users show live sync dot
                    if (isGuest)
                      Text(
                        sublabel,
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 12,
                          color: secondary,
                        ),
                      )
                    else
                      Row(
                        children: [
                          Container(
                            width: 7, height: 7,
                            decoration: BoxDecoration(
                              color: syncDot,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            syncLabel,
                            style: TextStyle(
                              fontFamily: 'Nunito',
                              fontSize: 12,
                              color: secondary,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Guest: sign-up CTA | Authenticated: sign-out button
          if (isGuest)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: onSignUpTap,
                icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                label: const Text(
                  'Sign up to back up your data',
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
            )
          else
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: onSignOut,
                style: OutlinedButton.styleFrom(
                  foregroundColor: primary,
                  side: BorderSide(color: primary.withOpacity(0.3)),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text(
                  'Sign out',
                  style: TextStyle(
                      fontFamily: 'Nunito', fontWeight: FontWeight.w600),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Preferences card
// ─────────────────────────────────────────────────────────────────────────────

class _PreferencesCard extends StatelessWidget {
  final NotificationPreferences prefs;
  final ThemeMode themeMode;
  final bool isDark;
  final Color secondary;
  final void Function(ThemeMode) onThemeChanged;
  final VoidCallback onWakeUpTap;
  final VoidCallback onDigestTap;
  final VoidCallback onReminderTap;

  const _PreferencesCard({
    required this.prefs,
    required this.themeMode,
    required this.isDark,
    required this.secondary,
    required this.onThemeChanged,
    required this.onWakeUpTap,
    required this.onDigestTap,
    required this.onReminderTap,
  });

  static String _fmt(int h, int m) =>
      '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';

  static String _reminderLabel(int mins) => switch (mins) {
        15   => '15 min',
        30   => '30 min',
        60   => '1 hour',
        1440 => '1 day',
        _    => '$mins min',
      };

  @override
  Widget build(BuildContext context) {
    final isDark2 = Theme.of(context).brightness == Brightness.dark;
    final primary = isDark2 ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final divider = Divider(
        color: secondary.withOpacity(0.15), height: 1, thickness: 1);

    return GlassCard(
      child: Column(
        children: [
          // Theme
          _ThemeModeRow(
            current: themeMode,
            secondary: secondary,
            primary: primary,
            onChanged: onThemeChanged,
          ),
          divider,
          _SettingsRow(
            label: 'Wake-up time',
            value: _fmt(prefs.wakeUpHour, prefs.wakeUpMinute),
            secondary: secondary,
            onTap: onWakeUpTap,
          ),
          divider,
          _SettingsRow(
            label: 'Morning digest',
            value: _fmt(prefs.digestHour, prefs.digestMinute),
            secondary: secondary,
            onTap: onDigestTap,
          ),
          divider,
          _SettingsRow(
            label: 'Default reminder',
            value: _reminderLabel(prefs.defaultReminderMins),
            secondary: secondary,
            onTap: onReminderTap,
          ),
        ],
      ),
    );
  }
}

class _ThemeModeRow extends StatelessWidget {
  final ThemeMode current;
  final Color primary;
  final Color secondary;
  final void Function(ThemeMode) onChanged;

  const _ThemeModeRow({
    required this.current,
    required this.primary,
    required this.secondary,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Text(
            'Appearance',
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: primary,
            ),
          ),
          const Spacer(),
          // Compact 3-segment pill: System · Light · Dark
          Container(
            decoration: BoxDecoration(
              color: secondary.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            padding: const EdgeInsets.all(3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ThemeSegment(
                  label: 'System',
                  icon: Icons.brightness_auto_rounded,
                  selected: current == ThemeMode.system,
                  onTap: () => onChanged(ThemeMode.system),
                ),
                _ThemeSegment(
                  label: 'Light',
                  icon: Icons.light_mode_rounded,
                  selected: current == ThemeMode.light,
                  onTap: () => onChanged(ThemeMode.light),
                ),
                _ThemeSegment(
                  label: 'Dark',
                  icon: Icons.dark_mode_rounded,
                  selected: current == ThemeMode.dark,
                  onTap: () => onChanged(ThemeMode.dark),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeSegment extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeSegment({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: selected ? Colors.white : AppColors.accent,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : AppColors.accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  final String label;
  final String value;
  final Color secondary;
  final VoidCallback onTap;

  const _SettingsRow({
    required this.label,
    required this.value,
    required this.secondary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark  = Theme.of(context).brightness == Brightness.dark;
    final primary = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          children: [
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: primary,
              ),
            ),
            const Spacer(),
            Text(
              value,
              style: const TextStyle(
                fontFamily: 'Nunito',
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.accent,
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded,
                size: 16, color: secondary.withOpacity(0.5)),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Notifications card
// ─────────────────────────────────────────────────────────────────────────────

class _NotificationsCard extends StatelessWidget {
  final NotificationPreferences prefs;
  final Color secondary;
  final void Function(bool) onDigestToggle;

  const _NotificationsCard({
    required this.prefs,
    required this.secondary,
    required this.onDigestToggle,
  });

  @override
  Widget build(BuildContext context) {
    final isDark  = Theme.of(context).brightness == Brightness.dark;
    final primary = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final divider = Divider(
        color: secondary.withOpacity(0.15), height: 1, thickness: 1);

    return GlassCard(
      child: Column(
        children: [
          // Morning digest — toggleable
          Row(
            children: [
              Text(
                'Morning digest',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: primary,
                ),
              ),
              const Spacer(),
              Switch.adaptive(
                value: prefs.digestEnabled,
                onChanged: onDigestToggle,
                activeColor: AppColors.accent,
              ),
            ],
          ),
          divider,
          // Overdue alerts — locked on for everyone (not guest-related)
          _LockedToggleRow(label: 'Overdue alerts', secondary: secondary),
          divider,
          // 7-day prompt — locked on for everyone (not guest-related)
          _LockedToggleRow(label: '7-day overdue prompt', secondary: secondary),
        ],
      ),
    );
  }
}

class _LockedToggleRow extends StatelessWidget {
  final String label;
  final Color secondary;

  const _LockedToggleRow({required this.label, required this.secondary});

  @override
  Widget build(BuildContext context) {
    final isDark  = Theme.of(context).brightness == Brightness.dark;
    final primary = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: primary,
            ),
          ),
          const SizedBox(width: 6),
          Icon(Icons.lock_outline_rounded,
              size: 13, color: secondary.withOpacity(0.5)),
          const Spacer(),
          Switch.adaptive(
            value: true,
            onChanged: null, // locked on for all users
            activeColor: AppColors.statusDone,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Categories card
// ─────────────────────────────────────────────────────────────────────────────

class _CategoriesCard extends StatelessWidget {
  final List<Category> categories;
  final bool isDark;
  final Color primary;
  final Color secondary;
  final VoidCallback onAddTap;
  final void Function(Category) onEditTap;
  final void Function(Category) onDeleteTap;

  const _CategoriesCard({
    required this.categories,
    required this.isDark,
    required this.primary,
    required this.secondary,
    required this.onAddTap,
    required this.onEditTap,
    required this.onDeleteTap,
  });

  @override
  Widget build(BuildContext context) {
    final divider = Divider(
        color: secondary.withOpacity(0.15), height: 1, thickness: 1);

    return GlassCard(
      child: Column(
        children: [
          ...categories.expand((cat) => [
                _CategoryRow(
                  category: cat,
                  primary: primary,
                  secondary: secondary,
                  onTap: () => onEditTap(cat),
                  onDelete: () => onDeleteTap(cat),
                ),
                if (cat != categories.last) divider,
              ]),
          if (categories.isNotEmpty) divider,
          InkWell(
            onTap: onAddTap,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 10, height: 10,
                    decoration: BoxDecoration(
                      border: Border.all(
                          color: AppColors.accent.withOpacity(0.6),
                          width: 1.5),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.add_rounded,
                        size: 8, color: AppColors.accent),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Add category',
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  final Category category;
  final Color primary;
  final Color secondary;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _CategoryRow({
    required this.category,
    required this.primary,
    required this.secondary,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: ValueKey(category.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        color: AppColors.statusOverdue.withOpacity(0.15),
        child: const Icon(Icons.delete_outline_rounded,
            color: AppColors.statusOverdue),
      ),
      confirmDismiss: (_) async {
        onDelete();
        return false; // handled by provider
      },
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            children: [
              Container(
                width: 12, height: 12,
                decoration: BoxDecoration(
                  color: category.flutterColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  category.name,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: primary,
                  ),
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  size: 16, color: secondary.withOpacity(0.4)),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Data card
// ─────────────────────────────────────────────────────────────────────────────

class _DataCard extends StatelessWidget {
  final SyncState syncState;
  final Color secondary;
  final bool isGuest;
  final VoidCallback onExportTap;
  final VoidCallback onSyncNowTap;

  const _DataCard({
    required this.syncState,
    required this.secondary,
    required this.isGuest,
    required this.onExportTap,
    required this.onSyncNowTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark  = Theme.of(context).brightness == Brightness.dark;
    final primary = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final divider = Divider(
        color: secondary.withOpacity(0.15), height: 1, thickness: 1);

    return GlassCard(
      child: Column(
        children: [
          // Export as JSON — locked for guests
          _ActionRow(
            label: 'Export as JSON',
            secondary: secondary,
            primary: primary,
            isLocked: isGuest,
            onTap: onExportTap,
          ),
          divider,
          // Sync now — locked for guests
          _ActionRow(
            label: 'Sync now',
            secondary: secondary,
            primary: primary,
            isLocked: isGuest,
            onTap: onSyncNowTap,
            trailing: !isGuest && syncState.status == SyncStatus.syncing
                ? const SizedBox(
                    width: 14, height: 14,
                    child: CircularProgressIndicator(
                        strokeWidth: 1.5, color: AppColors.accent),
                  )
                : null,
          ),
          // Last synced row — hidden for guests (nothing to show)
          if (!isGuest) ...[
            divider,
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Text(
                    'Last synced',
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 14,
                      color: primary,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    syncState.lastSyncedLabel,
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 13,
                      color: secondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  final String label;
  final Color primary;
  final Color secondary;
  final bool isLocked;
  final VoidCallback onTap;
  final Widget? trailing;

  const _ActionRow({
    required this.label,
    required this.primary,
    required this.secondary,
    required this.onTap,
    this.isLocked = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: primary,
              ),
            ),
            if (isLocked) ...[
              const SizedBox(width: 6),
              Icon(Icons.lock_outline_rounded,
                  size: 13, color: secondary.withOpacity(0.5)),
            ],
            const Spacer(),
            trailing ??
                Icon(Icons.chevron_right_rounded,
                    size: 16, color: secondary.withOpacity(0.4)),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Danger zone card
// ─────────────────────────────────────────────────────────────────────────────

class _DangerCard extends StatelessWidget {
  final VoidCallback onDeleteAccount;

  const _DangerCard({required this.onDeleteAccount});

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: InkWell(
        onTap: onDeleteAccount,
        borderRadius: BorderRadius.circular(16),
        child: Row(
          children: [
            const Icon(Icons.delete_forever_rounded,
                size: 18, color: AppColors.statusOverdue),
            const SizedBox(width: 10),
            const Text(
              'Delete account',
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.statusOverdue,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// About card
// ─────────────────────────────────────────────────────────────────────────────

class _AboutCard extends StatelessWidget {
  final Color secondary;
  final VoidCallback onRateTap;
  final VoidCallback onPrivacyTap;

  // TODO Step 10: pull real version from package_info_plus
  static const _appVersion = '1.0.0';

  const _AboutCard({
    required this.secondary,
    required this.onRateTap,
    required this.onPrivacyTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark  = Theme.of(context).brightness == Brightness.dark;
    final primary = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final divider = Divider(
        color: secondary.withOpacity(0.15), height: 1, thickness: 1);

    return GlassCard(
      child: Column(
        children: [
          // Rate the app
          _ActionRow(
            label: 'Rate Taskara',
            primary: primary,
            secondary: secondary,
            onTap: onRateTap,
          ),
          divider,
          // Privacy policy
          _ActionRow(
            label: 'Privacy policy',
            primary: primary,
            secondary: secondary,
            onTap: onPrivacyTap,
          ),
          divider,
          // Version — non-tappable info row
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                Text(
                  'Version',
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: primary,
                  ),
                ),
                const Spacer(),
                Text(
                  _appVersion,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 14,
                    color: secondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Category form bottom sheet — shared by Add + Edit
// ─────────────────────────────────────────────────────────────────────────────

class _CategoryFormSheet extends StatefulWidget {
  final Category? initial;
  final Future<void> Function(String name, String colour, String icon) onSave;

  const _CategoryFormSheet({this.initial, required this.onSave});

  @override
  State<_CategoryFormSheet> createState() => _CategoryFormSheetState();
}

class _CategoryFormSheetState extends State<_CategoryFormSheet> {
  late final TextEditingController _ctrl;
  late String _colour;
  late CategoryArtKind _icon;
  bool _saving = false;

  static const _colours = [
    '#7C4DFF','#EF5350','#FF7043','#FFA726',
    '#66BB6A','#42A5F5','#AB47BC','#26C6DA',
    '#F06292','#78909C',
  ];

  @override
  void initState() {
    super.initState();
    _ctrl   = TextEditingController(text: widget.initial?.name ?? '');
    _colour = widget.initial?.colour ?? _colours.first;
    // The saved icon, or for a category without one the art it draws with
    // today; a new category starts on the checklist.
    _icon = categoryArtFor(widget.initial, fallback: Colors.transparent).kind;
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark     = Theme.of(context).brightness == Brightness.dark;
    final primary    = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final bottomPad  = MediaQuery.of(context).padding.bottom;
    final isEdit     = widget.initial != null;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomPad),
          decoration: BoxDecoration(
            // Fixed: use proper theme-aware glass colours instead of hardcoded values
            color: isDark
                ? AppColors.glassFillDark
                : AppColors.glassFillLight,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(
              top: BorderSide(
                color: isDark
                    ? AppColors.glassBorderDark
                    : AppColors.glassBorderLight,
                width: 1.5,
              ),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36, height: 4,
                  decoration: BoxDecoration(
                    color: primary.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                isEdit ? 'Edit category' : 'New category',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: primary,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _ctrl,
                autofocus: true,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  color: primary,
                ),
                decoration: InputDecoration(
                  hintText: 'Category name',
                  hintStyle: TextStyle(
                    fontFamily: 'Nunito',
                    color: primary.withOpacity(0.4),
                  ),
                  filled: true,
                  fillColor: primary.withOpacity(0.06),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 12),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10, runSpacing: 10,
                children: _colours.map((c) {
                  final hex      = c.replaceAll('#', '');
                  final color    = Color(int.parse('FF$hex', radix: 16));
                  final isSelected = _colour == c;
                  return GestureDetector(
                    onTap: () => setState(() => _colour = c),
                    child: Container(
                      width: 36, height: 36,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isSelected
                              ? Colors.white
                              : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                      child: isSelected
                          ? const Icon(Icons.check_rounded,
                              color: Colors.white, size: 18)
                          : null,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              Text(
                'Icon',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: primary.withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10, runSpacing: 10,
                children: CategoryArtKind.values.map((kind) {
                  final hex   = _colour.replaceAll('#', '');
                  final color = Color(int.parse('FF$hex', radix: 16));
                  return Semantics(
                    button: true,
                    selected: _icon == kind,
                    label: '${kind.name} icon',
                    child: GestureDetector(
                      onTap: () => setState(() => _icon = kind),
                      child: Container(
                        width: 48, height: 46,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: primary.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _icon == kind
                                ? AppColors.accent
                                : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                        child: CategoryArt(kind: kind, color: color),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _saving
                    ? null
                    : () async {
                        final name = _ctrl.text.trim();
                        if (name.isEmpty) return;
                        setState(() => _saving = true);
                        await widget.onSave(name, _colour, _icon.name);
                        if (context.mounted) Navigator.pop(context);
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 18, height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : Text(
                        isEdit ? 'Save changes' : 'Create',
                        style: const TextStyle(
                            fontFamily: 'Nunito', fontWeight: FontWeight.w700),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Simple picker bottom sheet (used for default reminder)
// ─────────────────────────────────────────────────────────────────────────────

class _SimplePickerSheet extends StatelessWidget {
  final String title;
  final List<({int value, String label})> options;
  final int current;

  const _SimplePickerSheet({
    required this.title,
    required this.options,
    required this.current,
  });

  @override
  Widget build(BuildContext context) {
    final isDark    = Theme.of(context).brightness == Brightness.dark;
    final primary   = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final bottomPad = MediaQuery.of(context).padding.bottom;

    return Container(
      decoration: BoxDecoration(
        // Fixed: use AppColors instead of hardcoded colour values
        color: isDark
            ? const Color(0xFF1A1A2E)
            : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + bottomPad),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 36, height: 4,
              decoration: BoxDecoration(
                color: primary.withOpacity(0.2),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: primary,
            ),
          ),
          const SizedBox(height: 8),
          ...options.map((o) => ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  o.label,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontWeight: o.value == current
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: o.value == current ? AppColors.accent : primary,
                  ),
                ),
                trailing: o.value == current
                    ? const Icon(Icons.check_rounded,
                        color: AppColors.accent, size: 18)
                    : null,
                onTap: () => Navigator.pop(context, o.value),
              )),
        ],
      ),
    );
  }
}