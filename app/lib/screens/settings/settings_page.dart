import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../providers/auth_providers.dart';
import '../../providers/category_providers.dart';
import '../../providers/notification_permission_providers.dart';
import '../../providers/notification_providers.dart';
import '../../providers/sync_providers.dart';
import '../../router/app_router.dart' show AppRoutes;
import '../../services/export_service.dart';
import '../../services/reminder_scheduler.dart'
    show morningSummarySchedulerProvider;
import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_text.dart';
import '../../theme/taskara_tokens.dart';
import '../../widgets/taskara/frosted_card.dart';
import '../../widgets/taskara/settings/settings_pieces.dart';
import '../../widgets/taskara/status_bar_strip.dart';
import '../../widgets/taskara/taskara_background.dart';
import '../dashboard/dashboard_screen.dart' show headerTopSpace;
import 'settings_pickers.dart';

/// How often the "Backed up 2 min ago" line is worked out again.
const Duration _statusRefresh = Duration(seconds: 30);

/// What an account with no name and no email is called by
/// [AuthState.displayLabel].
const String _noName = '—';

/// The Settings tab, at `/settings`: the profile and backup card, then the
/// preferences in groups.
///
/// The profile card, Sync now, the switch and the rows for the theme, the start
/// of the day, the categories, the default reminder, Export my tasks, Sign out
/// and Delete account work; the other rows show their real value and open
/// nothing yet.
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final auth = ref.watch(authProvider);
    final prefs = ref.watch(notificationPreferencesProvider);
    final permissions = ref.watch(notificationPermissionProvider);
    final themeMode = ref.watch(themeModeProvider);
    final categoryCount = ref.watch(categoriesProvider).value?.length;

    Future<void> setDigest(bool on) async {
      // Both are read now: the awaits below can outlive this widget.
      final notifier = ref.read(notificationPreferencesProvider.notifier);
      final summaries = ref.read(morningSummarySchedulerProvider);
      await notifier.setDigestEnabled(on);
      await summaries.reschedule();
    }

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: TaskaraMetrics.minTextScale,
      maxScaleFactor: TaskaraMetrics.maxTextScale,
      child: TaskaraBackground(
        child: Material(
          type: MaterialType.transparency,
          child: StatusBarStrip(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                TaskaraMetrics.screenMarginCard,
                headerTopSpace(context),
                TaskaraMetrics.screenMarginCard,
                // The shell reports the nav bar as bottom padding.
                MediaQuery.paddingOf(context).bottom +
                    SettingsMetrics.bottomClear,
              ),
              children: [
                // The title sits at the header margin, the cards at theirs.
                Semantics(
                  header: true,
                  child: SizedBox(
                    height: SettingsMetrics.titleHeight,
                    child: Padding(
                      padding: const EdgeInsets.only(
                        left: TaskaraMetrics.screenMarginHeader -
                            TaskaraMetrics.screenMarginCard,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Settings',
                          style:
                              TaskaraText.greeting.copyWith(color: tokens.ink),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: SettingsMetrics.titleToCard),
                const _ProfileCard(),
                const SettingsGroupHeading('General'),
                SettingsCard(
                  rows: [
                    SettingsRow(
                      icon: SettingsIconKind.theme,
                      label: 'Theme',
                      value: _themeLabel(themeMode),
                      chevron: true,
                      onTap: () => showThemeSheet(context),
                    ),
                    SettingsRow(
                      icon: SettingsIconKind.startOfDay,
                      label: 'Start of my day',
                      explanation: 'When your morning summary arrives',
                      value: _time(prefs.wakeUpHour, prefs.wakeUpMinute),
                      chevron: true,
                      onTap: () => _pickStartOfDay(context, ref),
                    ),
                  ],
                ),
                const SettingsGroupHeading('Tasks'),
                SettingsCard(
                  rows: [
                    SettingsRow(
                      icon: SettingsIconKind.categories,
                      label: 'Categories',
                      value: categoryCount?.toString(),
                      chevron: true,
                      onTap: () => context.push(AppRoutes.settingsCategories),
                    ),
                    SettingsRow(
                      icon: SettingsIconKind.reminder,
                      label: 'Reminder for new tasks',
                      value: defaultReminderLabel(prefs.defaultReminderMins),
                      chevron: true,
                      onTap: () => showReminderDefaultSheet(context),
                    ),
                  ],
                ),
                const SettingsGroupHeading('Notifications'),
                SettingsCard(
                  rows: [
                    if (!permissions.notificationsOn)
                      SettingsRow(
                        icon: SettingsIconKind.overdue,
                        label: 'Notifications are off',
                        explanation:
                            "Reminders and alerts can't reach you",
                        chevron: true,
                        onTap: () => ref
                            .read(notificationPermissionProvider.notifier)
                            .turnOnNotifications(),
                      )
                    else if (!permissions.exactAlarmsOn)
                      SettingsRow(
                        icon: SettingsIconKind.overdue,
                        label: 'Reminders may arrive late',
                        explanation: 'Allow alarms so they arrive on time',
                        chevron: true,
                        onTap: () => ref
                            .read(notificationPermissionProvider.notifier)
                            .allowExactAlarms(),
                      ),
                    SettingsRow(
                      icon: SettingsIconKind.morning,
                      label: 'Morning summary',
                      explanation: "Today's and overdue tasks",
                      trailing: TaskaraSwitch(
                        value: prefs.digestEnabled,
                        onChanged: setDigest,
                      ),
                    ),
                    const SettingsRow(
                      icon: SettingsIconKind.overdue,
                      label: 'Overdue alerts',
                      explanation: 'When a task passes its due time',
                      value: 'Always on',
                    ),
                  ],
                ),
                const SettingsGroupHeading('Your data'),
                const _ExportCard(),
                const SettingsGroupHeading('About'),
                const SettingsCard(
                  rows: [
                    SettingsRow(
                      icon: SettingsIconKind.version,
                      label: 'Version',
                      value: '1.0.0',
                    ),
                  ],
                ),
                if (auth.isAuthenticated) ...[
                  const SettingsGroupHeading('Account'),
                  SettingsCard(
                    rows: [
                      SettingsRow(
                        icon: SettingsIconKind.signOut,
                        label: 'Sign out',
                        explanation: 'Your tasks stay on this phone',
                        onTap: () => showSignOutSheet(context),
                      ),
                      SettingsRow(
                        icon: SettingsIconKind.bin,
                        label: 'Delete account',
                        explanation: 'Remove your account and synced tasks',
                        chevron: true,
                        destructive: true,
                        onTap: () => showDeleteAccountSheet(context),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Asks for the start of the day and, if "Done" is pressed, keeps it and
  /// moves the morning summaries to it at once.
  Future<void> _pickStartOfDay(BuildContext context, WidgetRef ref) async {
    final prefs = ref.read(notificationPreferencesProvider);
    final time = await showTimeSheet(
      context,
      title: 'Start of my day',
      explanation: 'Your morning summary arrives at this time.',
      initial: TimeOfDay(hour: prefs.wakeUpHour, minute: prefs.wakeUpMinute),
    );
    if (time == null || !context.mounted) return;
    // Both are read now: the awaits below can outlive this widget.
    final notifier = ref.read(notificationPreferencesProvider.notifier);
    final summaries = ref.read(morningSummarySchedulerProvider);
    await notifier.setWakeUpTime(time.hour, time.minute);
    await summaries.reschedule();
  }

  static String _themeLabel(ThemeMode mode) => switch (mode) {
        ThemeMode.system => 'Same as phone',
        ThemeMode.light => 'Light',
        ThemeMode.dark => 'Dark',
      };

  static String _time(int hour, int minute) =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}

/// What the backup line says for [sync], at [now].
///
/// Syncing, offline, unreachable and failed say so whatever was backed up
/// before, and offline also counts the changes waiting. When idle it says how
/// many changes the server refused; with none, how many are waiting; and with
/// none of those either, how long ago the last backup was.
String backupStatusText(SyncState sync, {DateTime? now}) {
  String counted(int n) => n == 1 ? '1 change' : '$n changes';
  final waiting = sync.pendingCount;
  final changes = counted(waiting);
  switch (sync.status) {
    case SyncStatus.syncing:
      return 'Backing up...';
    case SyncStatus.offline:
      return waiting > 0
          ? 'You are offline. $changes waiting.'
          : 'You are offline';
    case SyncStatus.unreachable:
      return "Can't reach the server. Trying again soon.";
    case SyncStatus.error:
      return 'Backup failed. Try again';
    case SyncStatus.idle:
      if (sync.refusedCount > 0) {
        return '${counted(sync.refusedCount)} could not be backed up.';
      }
      if (waiting > 0) return '$changes waiting to back up.';
      final at = sync.lastSyncedAt;
      if (at == null) return 'Not backed up yet';
      final ago = (now ?? DateTime.now()).difference(at);
      if (ago.inMinutes < 1) return 'Backed up just now';
      if (ago.inHours < 1) return 'Backed up ${ago.inMinutes} min ago';
      if (ago.inHours < 24) return 'Backed up ${ago.inHours} h ago';
      return 'Backed up on ${DateFormat('d MMM').format(at)}';
  }
}

/// The card at the top: who is signed in, and how well their tasks are backed
/// up. For a guest it says the tasks stay on the phone, and offers to sign in.
class _ProfileCard extends ConsumerStatefulWidget {
  const _ProfileCard();

  @override
  ConsumerState<_ProfileCard> createState() => _ProfileCardState();
}

class _ProfileCardState extends ConsumerState<_ProfileCard> {
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    // The line counts minutes since the last backup, so it moves on its own.
    _clock = Timer.periodic(_statusRefresh, (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  void _openSignIn() => context.push(AppRoutes.login);

  void _openEditProfile() => context.push(AppRoutes.settingsProfile);

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final auth = ref.watch(authProvider);
    final sync = ref.watch(syncStatusProvider);
    final signedIn = auth.isAuthenticated;

    final name = signedIn ? auth.displayLabel : 'Guest';
    final email = auth.email;
    // With no name the label is the email, which the line must not repeat.
    final secondLine = signedIn
        ? (email != null && email.isNotEmpty && email != name ? email : null)
        : 'Tasks are saved on this phone only';
    final initial = !signedIn
        ? 'G'
        : name == _noName
            ? '?'
            : String.fromCharCode(name.runes.first).toUpperCase();

    final (statusIcon, statusColour) = signedIn
        ? _statusIcon(tokens, sync)
        : (SettingsIconKind.cloud, tokens.mut2);
    final statusText = signedIn ? backupStatusText(sync) : 'Not backed up';

    return FrostedCard(
      radius: SettingsMetrics.cardRadius,
      padding: const EdgeInsets.symmetric(
        horizontal: SettingsMetrics.profilePaddingX,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(
              top: SettingsMetrics.profileTop,
              bottom: SettingsMetrics.profileBottom,
            ),
            child: Row(
              children: [
                Container(
                  width: SettingsMetrics.avatarSize,
                  height: SettingsMetrics.avatarSize,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: tokens.chipind,
                    shape: BoxShape.circle,
                  ),
                  child: ExcludeSemantics(
                    child: Text(
                      initial,
                      style: TaskaraText.calendarDayNumberSelected.copyWith(
                        color: tokens.indt,
                        fontSize: SettingsMetrics.avatarFontSize,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: SettingsMetrics.profileGap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TaskaraText.rowTitle.copyWith(color: tokens.ink),
                      ),
                      if (secondLine != null)
                        Padding(
                          padding: const EdgeInsets.only(
                            top: SettingsMetrics.emailGap,
                          ),
                          child: Text(
                            secondLine,
                            // An email stays on one line. The guest's line is a
                            // sentence, which has room for a second one.
                            maxLines: signedIn ? 1 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: TaskaraText.meta.copyWith(color: tokens.mut2),
                          ),
                        ),
                    ],
                  ),
                ),
                _ProfileLink(
                  label: signedIn ? 'Edit' : 'Sign in',
                  onTap: signedIn ? _openEditProfile : _openSignIn,
                ),
              ],
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: tokens.btnline,
                  width: SettingsMetrics.hairlineHeight,
                ),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.only(
                top: SettingsMetrics.statusTop,
                bottom: SettingsMetrics.statusBottom,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        SettingsIcon(statusIcon, color: statusColour),
                        const SizedBox(width: SettingsMetrics.statusIconGap),
                        Flexible(
                          child: Text(
                            statusText,
                            // The longer sentences take a second line.
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TaskaraText.authDivider
                                .copyWith(color: tokens.mut),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _SyncPill(
                    label: signedIn ? 'Sync now' : 'Sign in to sync',
                    spinning: signedIn && sync.status == SyncStatus.syncing,
                    onTap: !signedIn
                        ? _openSignIn
                        : sync.status == SyncStatus.syncing
                            ? null
                            : () => ref
                                .read(syncStatusProvider.notifier)
                                .sync(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The cloud for [sync]'s state, and its colour.
  (SettingsIconKind, Color) _statusIcon(TaskaraTokens tokens, SyncState sync) {
    return switch (sync.status) {
      SyncStatus.syncing => (SettingsIconKind.cloudSyncing, tokens.indt),
      SyncStatus.offline => (SettingsIconKind.cloudOffline, tokens.mut2),
      SyncStatus.unreachable ||
      SyncStatus.error =>
        (SettingsIconKind.cloudError, tokens.red),
      SyncStatus.idle when sync.refusedCount > 0 => (
          SettingsIconKind.cloudError,
          tokens.red,
        ),
      SyncStatus.idle when sync.pendingCount > 0 => (
          SettingsIconKind.cloudWaiting,
          tokens.mut2,
        ),
      SyncStatus.idle when sync.lastSyncedAt == null => (
          SettingsIconKind.cloud,
          tokens.mut2,
        ),
      SyncStatus.idle => (SettingsIconKind.cloudDone, tokens.green),
    };
  }
}

/// The "Your data" card: its one row writes the user's tasks to a file and
/// opens the phone's share sheet with it.
class _ExportCard extends ConsumerStatefulWidget {
  const _ExportCard();

  @override
  ConsumerState<_ExportCard> createState() => _ExportCardState();
}

class _ExportCardState extends ConsumerState<_ExportCard> {
  /// True from the tap until the share sheet closes, so that a second tap does
  /// nothing and a second sheet never opens over the first.
  bool _busy = false;

  Future<void> _export() async {
    if (_busy) return;
    _busy = true;
    // Taken now: the awaits below can outlive this widget.
    final messenger = ScaffoldMessenger.of(context);
    try {
      final file = await ref.read(exportServiceProvider).exportTasks();
      if (file == null) {
        _say(messenger, 'You have no tasks to export yet.');
        return;
      }
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/json')],
          subject: 'Taskara tasks',
        ),
      );
    } catch (error) {
      debugPrint('Exporting tasks failed: $error');
      _say(messenger, 'Could not export your tasks. Try again.');
    } finally {
      _busy = false;
    }
  }

  void _say(ScaffoldMessengerState messenger, String message) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return SettingsCard(
      rows: [
        SettingsRow(
          icon: SettingsIconKind.export,
          label: 'Export my tasks',
          explanation: 'Save a copy as a file',
          chevron: true,
          onTap: _export,
        ),
      ],
    );
  }
}

/// "Edit" or "Sign in" at the end of the profile row: indigo text and a
/// chevron. With no [onTap] it is inert.
class _ProfileLink extends StatelessWidget {
  const _ProfileLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TaskaraText.authSwitchAction.copyWith(color: tokens.indt),
        ),
        const SizedBox(width: SettingsMetrics.editGap),
        SettingsIcon(SettingsIconKind.chevron, color: tokens.indt),
      ],
    );

    final onTap = this.onTap;
    if (onTap == null) {
      return Padding(
        padding: const EdgeInsets.only(left: SettingsMetrics.profileGap),
        child: content,
      );
    }

    // The touch area covers the gap before the link and the space above and
    // below it, so that the link stays where the mockup puts it.
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SettingsMetrics.pillRadius),
        child: Padding(
          padding: const EdgeInsets.only(
            left: SettingsMetrics.profileGap,
            top: SettingsMetrics.profileTop / 2,
            bottom: SettingsMetrics.profileTop / 2,
          ),
          child: content,
        ),
      ),
    );
  }
}

/// The indigo pill under the profile: the sync arrows, which turn while
/// [spinning], and [label]. It takes no touch when [onTap] is null.
class _SyncPill extends StatefulWidget {
  const _SyncPill({
    required this.label,
    required this.spinning,
    required this.onTap,
  });

  final String label;
  final bool spinning;
  final VoidCallback? onTap;

  @override
  State<_SyncPill> createState() => _SyncPillState();
}

class _SyncPillState extends State<_SyncPill>
    with SingleTickerProviderStateMixin {
  static const Duration _turn = Duration(milliseconds: 900);

  late final AnimationController _spin =
      AnimationController(vsync: this, duration: _turn);

  @override
  void initState() {
    super.initState();
    if (widget.spinning) _spin.repeat();
  }

  @override
  void didUpdateWidget(_SyncPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.spinning == oldWidget.spinning) return;
    if (widget.spinning) {
      _spin.repeat();
    } else {
      // Finish the turn it is in rather than stopping mid-way.
      _spin.animateTo(1).whenComplete(() {
        if (mounted && !widget.spinning) _spin.value = 0;
      });
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Semantics(
      button: true,
      enabled: widget.onTap != null,
      excludeSemantics: true,
      label: widget.label,
      child: SizedBox(
        height: SettingsMetrics.pillHeight,
        child: Material(
          color: tokens.chipind,
          borderRadius: BorderRadius.circular(SettingsMetrics.pillRadius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: SettingsMetrics.pillPaddingX,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RotationTransition(
                    turns: _spin,
                    child: SettingsIcon(
                      SettingsIconKind.sync,
                      color: tokens.indt,
                    ),
                  ),
                  const SizedBox(width: SettingsMetrics.pillIconGap),
                  Text(
                    widget.label,
                    style: TaskaraText.fieldLabel.copyWith(color: tokens.indt),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
