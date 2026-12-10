import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/auth_providers.dart';
import '../../providers/notification_providers.dart';
import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_text.dart';
import '../../theme/taskara_tokens.dart';
import '../../widgets/taskara/frosted_card.dart';
import '../../widgets/taskara/sheet/sheet_pieces.dart';
import '../../widgets/taskara/sheet/taskara_sheet.dart';
import '../task/task_form_pickers.dart' show TimeWheel, reminderCellLabel;

// The sheets the Settings rows open: a card of choices for the theme and for
// the default reminder, and a time wheel for the start of the day and the
// morning summary. No mockup draws them. Each is laid out as the delete sheet
// of a repeating task is: a short sheet with its flat fill, a title, a card of
// choices and, where one is needed, the primary button. The sign-out question
// is not a picker: it is laid out as the delete-category confirmation is.

/// What the default reminder is called: "None" for 0, else how long before.
String defaultReminderLabel(int mins) =>
    reminderCellLabel(mins > 0 ? mins : null);

/// Opens the Theme sheet. A choice is applied at once and closes the sheet.
Future<void> showThemeSheet(BuildContext context) {
  return showTaskaraSheet<void>(context, builder: (_) => const _ThemeSheet());
}

/// Opens the sheet that sets the reminder a new task takes. A choice is saved
/// at once and closes the sheet.
Future<void> showReminderDefaultSheet(BuildContext context) {
  return showTaskaraSheet<void>(
    context,
    builder: (_) => const _ReminderDefaultSheet(),
  );
}

/// Opens a sheet with a time wheel, starting at [initial]. Returns the time
/// chosen when "Done" is pressed, and null when the sheet is closed any other
/// way.
Future<TimeOfDay?> showTimeSheet(
  BuildContext context, {
  required String title,
  required String explanation,
  required TimeOfDay initial,
}) {
  return showTaskaraSheet<TimeOfDay>(
    context,
    builder: (_) => _TimeSheet(
      title: title,
      explanation: explanation,
      initial: initial,
    ),
  );
}

/// Opens the "Sign out?" sheet. "Sign out" closes it and signs out; "Stay
/// signed in", a tap outside and system back close it and change nothing.
Future<void> showSignOutSheet(BuildContext context) {
  return showTaskaraSheet<void>(
    context,
    builder: (_) => const _SignOutSheet(),
  );
}

/// Opens the "Delete your account?" sheet. "Keep my account", a tap outside and
/// system back close it and change nothing. "Delete account" deletes the
/// account: the sheet stays open, and cannot be closed, until that is done.
Future<void> showDeleteAccountSheet(BuildContext context) {
  return showTaskaraSheet<void>(
    context,
    builder: (_) => const _DeleteAccountSheet(),
  );
}

/// The title, the line under it, what the sheet is for and its button: the
/// layout and the flat fill of the repeating task's delete sheet.
class _PickerSheet extends StatelessWidget {
  const _PickerSheet({
    required this.title,
    this.line,
    required this.body,
    this.action,
  });

  final String title;

  /// Under the title; null for a sheet that says nothing more.
  final String? line;

  final Widget body;

  /// Under [body]; null for a sheet that closes on a choice.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<TaskaraTokens>()!;
    const inset = EdgeInsets.symmetric(horizontal: TaskaraMetrics.detailInset);
    final line = this.line;
    final action = this.action;

    // This sheet's fill is flat, where the usual short sheet's shades.
    return Theme(
      data: theme.copyWith(
        extensions: {
          ...theme.extensions,
          TaskaraTokens: tokens.copyWith(
            sheetFillTop: tokens.sheetChoiceFill,
            sheetFillBottom: tokens.sheetChoiceFill,
          ),
        }.values,
      ),
      child: TaskaraSheet.short(
        child: Padding(
          padding: TaskaraMetrics.deleteChoicePadding +
              EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: inset,
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: TaskaraText.sheetChoiceHeading.copyWith(
                      color: tokens.ink,
                    ),
                  ),
                ),
              ),
              if (line != null) ...[
                const SizedBox(height: TaskaraMetrics.deleteChoiceBodyTop),
                Padding(
                  padding: inset,
                  child: Text(
                    line,
                    style: TaskaraText.sheetChoiceBody.copyWith(
                      color: tokens.mut,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: TaskaraMetrics.deleteChoiceCardTop),
              body,
              if (action != null) ...[
                const SizedBox(height: TaskaraMetrics.deleteChoiceActionsTop),
                action,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A frosted card of choices, one of them chosen, with a circle on the right of
/// each and a hairline between two. It is [SheetChoiceCard]'s card, whose rows
/// each carry a second line; these have a title alone.
class _ChoiceRows extends StatelessWidget {
  const _ChoiceRows({
    required this.titles,
    required this.selected,
    required this.onSelect,
  });

  final List<String> titles;

  /// The place in [titles] of the chosen one; null when none is.
  final int? selected;

  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return FrostedCard(
      radius: TaskaraMetrics.detailCardRadius,
      blurSigma: TaskaraMetrics.sheetChoiceBlurSigma,
      padding: const EdgeInsets.symmetric(
        vertical: TaskaraMetrics.sheetChoiceCardEnds,
      ),
      // Over the card's fill, so that the press feedback shows.
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, title) in titles.indexed) ...[
              if (index > 0)
                Container(
                  height: TaskaraMetrics.detailHairline,
                  margin: EdgeInsets.symmetric(
                    horizontal: TaskaraMetrics.sheetChoicePadding.left,
                  ),
                  color: tokens.btnline,
                ),
              _row(tokens, index, title),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(TaskaraTokens tokens, int index, String title) {
    return MergeSemantics(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: index == selected,
        child: InkWell(
          onTap: () => onSelect(index),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: TaskaraMetrics.deleteSheetRowHeight,
            ),
            child: Center(
              child: Padding(
                padding: TaskaraMetrics.sheetChoicePadding,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TaskaraText.sheetChoiceTitle.copyWith(
                          color: tokens.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: TaskaraMetrics.sheetChoiceGap),
                    SheetRadio(selected: index == selected),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemeSheet extends ConsumerWidget {
  const _ThemeSheet();

  static const List<(ThemeMode, String)> _choices = [
    (ThemeMode.system, 'Same as phone'),
    (ThemeMode.light, 'Light'),
    (ThemeMode.dark, 'Dark'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final current = _choices.indexWhere((choice) => choice.$1 == mode);

    return _PickerSheet(
      title: 'Theme',
      body: _ChoiceRows(
        titles: [for (final choice in _choices) choice.$2],
        selected: current < 0 ? null : current,
        onSelect: (index) {
          unawaited(
            ref.read(themeModeProvider.notifier).setThemeMode(
                  _choices[index].$1,
                ),
          );
          Navigator.pop(context);
        },
      ),
    );
  }
}

class _ReminderDefaultSheet extends ConsumerWidget {
  const _ReminderDefaultSheet();

  /// Minutes before a task starts; 0 is none.
  static const List<int> _choices = [0, 15, 30, 60, 120, 1440];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mins = ref.watch(notificationPreferencesProvider).defaultReminderMins;
    final current = _choices.indexOf(mins);

    return _PickerSheet(
      title: 'Reminder for new tasks',
      line: 'Used when you add a task with a date.',
      body: _ChoiceRows(
        titles: [for (final choice in _choices) defaultReminderLabel(choice)],
        // A saved lead that is none of these shows none chosen.
        selected: current < 0 ? null : current,
        onSelect: (index) {
          unawaited(
            ref
                .read(notificationPreferencesProvider.notifier)
                .setDefaultReminderMins(_choices[index]),
          );
          Navigator.pop(context);
        },
      ),
    );
  }
}

/// The times the wheel offers, a quarter hour apart from midnight to 23:45, as
/// the task form's wheels do. A stored time between two of them is added to the
/// wheel by [TimeWheel].
final List<int> _quarterHours = [
  for (var minutes = 0; minutes < 24 * 60; minutes += 15) minutes,
];

class _TimeSheet extends StatefulWidget {
  const _TimeSheet({
    required this.title,
    required this.explanation,
    required this.initial,
  });

  final String title;
  final String explanation;
  final TimeOfDay initial;

  @override
  State<_TimeSheet> createState() => _TimeSheetState();
}

class _TimeSheetState extends State<_TimeSheet> {
  /// The time on the wheel, in minutes after midnight.
  late int _minutes = widget.initial.hour * 60 + widget.initial.minute;

  @override
  Widget build(BuildContext context) {
    return _PickerSheet(
      title: widget.title,
      line: widget.explanation,
      // One wheel as wide as one of the form's two.
      body: FractionallySizedBox(
        widthFactor: 0.5,
        child: TimeWheel(
          label: 'Time',
          values: _quarterHours,
          value: _minutes,
          onChanged: (minutes) => setState(() => _minutes = minutes),
        ),
      ),
      action: SheetActionButton.primary(
        label: 'Done',
        onTap: () => Navigator.pop(
          context,
          TimeOfDay(hour: _minutes ~/ 60, minute: _minutes % 60),
        ),
      ),
    );
  }
}

/// "Sign out?", laid out as the delete-category confirmation is: the primary
/// button, and under it a quiet text button.
class _SignOutSheet extends ConsumerStatefulWidget {
  const _SignOutSheet();

  @override
  ConsumerState<_SignOutSheet> createState() => _SignOutSheetState();
}

class _SignOutSheetState extends ConsumerState<_SignOutSheet> {
  /// Set once a button has been pressed, so that a second press can neither
  /// close whatever is under the sheet nor start a second sign-out.
  bool _pressed = false;

  void _stay() {
    if (_pressed) return;
    _pressed = true;
    Navigator.of(context).pop();
  }

  /// Closes the sheet, then waits for the sign-out, which takes the signed-in
  /// screens' place with the welcome screen.
  Future<void> _signOut() async {
    if (_pressed) return;
    _pressed = true;
    // Read before the sheet goes, which takes its ref with it.
    final auth = ref.read(authProvider.notifier);
    Navigator.of(context).pop();
    try {
      await auth.signOut();
    } catch (error) {
      debugPrint('Signing out failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return TaskaraSheet.short(
      child: Padding(
        padding: TaskaraMetrics.deleteSheetPadding +
            EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Sign out?',
                style: TaskaraText.sheetTitle.copyWith(color: tokens.ink),
              ),
            ),
            const SizedBox(height: TaskaraMetrics.deleteSheetBodyTop),
            Text(
              'Your tasks stay on this phone. Sign in again to back them up.',
              style: TaskaraText.sheetBody.copyWith(color: tokens.mut),
            ),
            const SizedBox(height: TaskaraMetrics.deleteSheetActionsTop),
            SheetActionButton.primary(label: 'Sign out', onTap: _signOut),
            const SizedBox(height: TaskaraMetrics.deleteSheetActionGap),
            _QuietTextButton(label: 'Stay signed in', onTap: _stay),
          ],
        ),
      ),
    );
  }
}

/// Said on the welcome screen once the account has been deleted.
const String _accountDeletedMessage =
    'Your account will be removed in 30 days. Sign in before then to keep it.';

/// "Delete your account?", laid out as the delete-account mockup's sheet is,
/// and as the delete-category confirmation is.
class _DeleteAccountSheet extends ConsumerStatefulWidget {
  const _DeleteAccountSheet();

  @override
  ConsumerState<_DeleteAccountSheet> createState() =>
      _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends ConsumerState<_DeleteAccountSheet> {
  /// True from the press of "Delete account" until the delete has failed or
  /// the sheet has gone. Both buttons do nothing meanwhile, and so does every
  /// way of closing the sheet.
  bool _deleting = false;

  /// Set once "Keep my account" has been pressed, so that a second press can
  /// neither close whatever is under the sheet nor start a delete.
  bool _closing = false;

  /// Why the last delete failed, shown above the buttons; null before one has.
  String? _failure;

  void _keep() {
    if (_deleting || _closing) return;
    _closing = true;
    Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    if (_deleting || _closing) return;
    setState(() {
      _deleting = true;
      _failure = null;
    });
    // Taken now: the sheet, and the page under it, are gone by the time the
    // delete is done.
    final auth = ref.read(authProvider.notifier);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await auth.deleteAccount();
    } catch (error) {
      debugPrint('Deleting the account failed: $error');
      if (!mounted) return;
      setState(() {
        _deleting = false;
        _failure = error is AuthFailure
            ? error.message
            : 'Could not delete your account. Try again.';
      });
      return;
    }
    // The router takes the signed-in screens' place with the welcome screen,
    // which shows the message: it belongs to the app's messenger, not to this
    // sheet or the page under it.
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(_accountDeletedMessage),
          behavior: SnackBarBehavior.floating,
        ),
      );
    // The router may have taken the sheet away already.
    if (mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final failure = _failure;

    return PopScope(
      canPop: !_deleting,
      child: TaskaraSheet.short(
        child: Padding(
          padding: TaskaraMetrics.deleteSheetPadding +
              EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Delete your account?',
                  style: TaskaraText.sheetTitle.copyWith(color: tokens.ink),
                ),
              ),
              const SizedBox(height: TaskaraMetrics.deleteSheetBodyTop),
              Text(
                'Your account and everything synced to it will be permanently '
                'removed after a 30-day grace period. This cannot be undone '
                'after that.',
                style: TaskaraText.sheetBody.copyWith(color: tokens.mut),
              ),
              if (failure != null) ...[
                const SizedBox(height: TaskaraMetrics.deleteSheetBodyTop),
                // The line the category sheet shows under a name that needs
                // fixing.
                Semantics(
                  liveRegion: true,
                  child: Text(
                    failure,
                    style: TaskaraText.fieldError.copyWith(color: tokens.red),
                  ),
                ),
              ],
              const SizedBox(height: TaskaraMetrics.deleteSheetActionsTop),
              SheetActionButton.primary(label: 'Keep my account', onTap: _keep),
              const SizedBox(height: TaskaraMetrics.deleteSheetActionGap),
              _RedTextButton(
                label: _deleting ? 'Deleting...' : 'Delete account',
                onTap: _delete,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A red text button under a sheet's main one, as "Delete account" is drawn on
/// the delete-account mockup's sheet: the delete-category sheet's.
class _RedTextButton extends StatelessWidget {
  const _RedTextButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Semantics(
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(TaskaraMetrics.sheetActionRadius),
          child: SizedBox(
            height: TaskaraMetrics.deleteSheetRowHeight,
            child: Center(
              child: Text(
                label,
                style: TaskaraText.sheetTextAction.copyWith(color: tokens.red),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A text button under a sheet's main one, in the muted text colour: the
/// delete-category sheet's red one, for an answer that is not a warning.
class _QuietTextButton extends StatelessWidget {
  const _QuietTextButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Semantics(
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(TaskaraMetrics.sheetActionRadius),
          child: SizedBox(
            height: TaskaraMetrics.deleteSheetRowHeight,
            child: Center(
              child: Text(
                label,
                style: TaskaraText.sheetTextAction.copyWith(color: tokens.mut),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
