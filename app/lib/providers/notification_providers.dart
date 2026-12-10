import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ── Shared preferences provider ───────────────────────────────────────────────

/// SharedPreferences instance — used for notification settings and theme.
/// Must be initialised before the app starts in main.dart:
///   final prefs = await SharedPreferences.getInstance();
///   runApp(ProviderScope(overrides: [
///     sharedPreferencesProvider.overrideWithValue(prefs),
///   ], child: const App()));
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be overridden in main.dart');
});

// ── Theme mode provider ───────────────────────────────────────────────────────

const _kThemeMode = 'theme_mode'; // 'system' | 'light' | 'dark'

/// Persists the user's theme preference across restarts.
/// Defaults to system (follows Android setting).
class ThemeModeNotifier extends Notifier<ThemeMode> {
  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  ThemeMode build() {
    final stored = ref.read(sharedPreferencesProvider).getString(_kThemeMode);
    return switch (stored) {
      'light'  => ThemeMode.light,
      'dark'   => ThemeMode.dark,
      _        => ThemeMode.system, // default
    };
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final value = switch (mode) {
      ThemeMode.light  => 'light',
      ThemeMode.dark   => 'dark',
      ThemeMode.system => 'system',
    };
    await _prefs.setString(_kThemeMode, value);
    state = mode;
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

// ── Notification preferences ──────────────────────────────────────────────────

/// Keys for SharedPreferences
///
/// The start of the day is kept under the keys the rollover reads.
const _kWakeUpHour          = 'wake_up_hour';
const _kWakeUpMinute        = 'wake_up_minute';

/// Where Settings kept the start of the day before it used the keys above. The
/// rollover never read these. They are read once, to move the time across.
const _kOldWakeUpHour       = 'wakeup_hour';
const _kOldWakeUpMinute     = 'wakeup_minute';
const _kDigestHour          = 'digest_hour';
const _kDigestMinute        = 'digest_minute';
const _kDigestEnabled       = 'digest_enabled';
const _kDefaultReminderMins = 'default_reminder_mins';

/// Holds all user notification preferences.
/// These are persisted in SharedPreferences and read on app start.
class NotificationPreferences {
  /// Time of day the rollover runs — tasks roll over at this time.
  final int wakeUpHour;
  final int wakeUpMinute;

  /// Time of day the morning digest notification fires.
  final int digestHour;
  final int digestMinute;

  /// Whether the morning digest notification is enabled.
  final bool digestEnabled;

  /// Default reminder offset in minutes before task start time.
  /// Matches SRS default of 60 minutes (1 hour before). 0 means none: a new
  /// task is given no reminder.
  final int defaultReminderMins;

  const NotificationPreferences({
    this.wakeUpHour         = 7,
    this.wakeUpMinute       = 0,
    this.digestHour         = 7,
    this.digestMinute       = 0,
    this.digestEnabled      = true,
    this.defaultReminderMins = 60,
  });

  NotificationPreferences copyWith({
    int? wakeUpHour,
    int? wakeUpMinute,
    int? digestHour,
    int? digestMinute,
    bool? digestEnabled,
    int? defaultReminderMins,
  }) {
    return NotificationPreferences(
      wakeUpHour:          wakeUpHour          ?? this.wakeUpHour,
      wakeUpMinute:        wakeUpMinute        ?? this.wakeUpMinute,
      digestHour:          digestHour          ?? this.digestHour,
      digestMinute:        digestMinute        ?? this.digestMinute,
      digestEnabled:       digestEnabled       ?? this.digestEnabled,
      defaultReminderMins: defaultReminderMins ?? this.defaultReminderMins,
    );
  }
}

// ── Notification notifier ─────────────────────────────────────────────────────

/// Reads and writes notification preferences to SharedPreferences.
/// The Settings page uses this to update wake-up time, digest time, etc.
class NotificationPreferencesNotifier extends Notifier<NotificationPreferences> {
  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  NotificationPreferences build() {
    final prefs = ref.read(sharedPreferencesProvider);
    final wakeUp = _wakeUpTime(prefs);
    return NotificationPreferences(
      wakeUpHour:          wakeUp.hour,
      wakeUpMinute:        wakeUp.minute,
      digestHour:          prefs.getInt(_kDigestHour)          ?? 7,
      digestMinute:        prefs.getInt(_kDigestMinute)        ?? 0,
      digestEnabled:       prefs.getBool(_kDigestEnabled)      ?? true,
      defaultReminderMins: prefs.getInt(_kDefaultReminderMins) ?? 60,
    );
  }

  /// The start of the day, as the rollover reads it.
  ///
  /// When neither of its keys is stored yet and the old ones are, their values
  /// are copied across, once: from then on the new keys are there. The old keys
  /// are left as they are.
  static ({int hour, int minute}) _wakeUpTime(SharedPreferences prefs) {
    var hour = prefs.getInt(_kWakeUpHour);
    var minute = prefs.getInt(_kWakeUpMinute);
    if (hour == null && minute == null) {
      hour = prefs.getInt(_kOldWakeUpHour);
      minute = prefs.getInt(_kOldWakeUpMinute);
      if (hour != null) unawaited(prefs.setInt(_kWakeUpHour, hour));
      if (minute != null) unawaited(prefs.setInt(_kWakeUpMinute, minute));
    }
    return (hour: hour ?? 7, minute: minute ?? 0);
  }

  Future<void> setWakeUpTime(int hour, int minute) async {
    await _prefs.setInt(_kWakeUpHour, hour);
    await _prefs.setInt(_kWakeUpMinute, minute);
    state = state.copyWith(wakeUpHour: hour, wakeUpMinute: minute);
  }

  Future<void> setDigestTime(int hour, int minute) async {
    await _prefs.setInt(_kDigestHour, hour);
    await _prefs.setInt(_kDigestMinute, minute);
    state = state.copyWith(digestHour: hour, digestMinute: minute);
  }

  Future<void> setDigestEnabled(bool enabled) async {
    await _prefs.setBool(_kDigestEnabled, enabled);
    state = state.copyWith(digestEnabled: enabled);
  }

  /// [mins] before a task starts; 0 for none.
  Future<void> setDefaultReminderMins(int mins) async {
    await _prefs.setInt(_kDefaultReminderMins, mins);
    state = state.copyWith(defaultReminderMins: mins);
  }
}

/// The notification preferences provider — watched by the Settings page
/// and used by NotificationService to schedule notifications.
final notificationPreferencesProvider =
    NotifierProvider<NotificationPreferencesNotifier, NotificationPreferences>(
        NotificationPreferencesNotifier.new);