import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/auth_providers.dart';
import '../../router/app_router.dart' show AppRoutes;
import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_tokens.dart';
import '../../widgets/taskara/settings/settings_pieces.dart';
import '../../widgets/taskara/status_bar_strip.dart';
import '../../widgets/taskara/taskara_background.dart';
import '../dashboard/dashboard_screen.dart' show headerTopSpace;

/// The Edit profile screen, at `/settings/profile`: the name, the email (which
/// cannot change) and, for an account that has a password, a card to change
/// it. One "Save changes" button saves whatever was changed.
class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  static const _updatedMessage = 'Your profile was updated.';
  static const _currentMissing = 'Enter your current password.';
  static const _newMissing = 'Enter a new password.';

  /// What the server says, and the screen says before asking, about a short
  /// password. It belongs under New password, whoever said it.
  static const _newTooShort = 'Your new password must be at least 8 characters.';
  static const _minPasswordLength = 8;

  late final TextEditingController _name;
  final _current = TextEditingController();
  final _next = TextEditingController();

  /// True once the person has typed in the name: from then on what the server
  /// says the name is no longer replaces it.
  bool _nameEdited = false;

  bool _saving = false;
  String? _nameError;
  String? _currentError;
  String? _nextError;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: ref.read(authProvider).displayName ?? '');
    // Whatever is stored is shown at once; this brings the server's word on
    // the name, the email and the password, and nothing waits for it.
    Future.microtask(() {
      if (mounted) ref.read(authProvider.notifier).loadProfile();
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _current.dispose();
    _next.dispose();
    super.dispose();
  }

  /// The name as the account has it now, trimmed: what "changed" compares to.
  String get _storedName => (ref.read(authProvider).displayName ?? '').trim();

  /// A name worth saving: not empty, and not the one the account has.
  bool get _nameChanged {
    final name = _name.text.trim();
    return name.isNotEmpty && name != _storedName;
  }

  bool get _canSave =>
      _nameChanged || _current.text.isNotEmpty || _next.text.isNotEmpty;

  /// Back to Settings: one step back when there is one, else to the tab.
  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.settings);
    }
  }

  /// What is wrong with the password fields before the server is asked, as the
  /// errors for each field, or none.
  ({String? current, String? next}) _passwordProblems() {
    final current = _current.text;
    final next = _next.text;
    if (current.isEmpty && next.isEmpty) return (current: null, next: null);
    if (current.isEmpty) return (current: _currentMissing, next: null);
    if (next.isEmpty) return (current: null, next: _newMissing);
    // The server counts characters, not the 16-bit units a string holds.
    if (next.runes.length < _minPasswordLength) {
      return (current: null, next: _newTooShort);
    }
    return (current: null, next: null);
  }

  Future<void> _save() async {
    if (_saving || !_canSave) return;
    FocusManager.instance.primaryFocus?.unfocus();

    final problems = _passwordProblems();
    if (problems.current != null || problems.next != null) {
      setState(() {
        _nameError = null;
        _currentError = problems.current;
        _nextError = problems.next;
      });
      return;
    }

    // Taken now: the awaits below can outlive this screen.
    final messenger = ScaffoldMessenger.of(context);
    final auth = ref.read(authProvider.notifier);
    final name = _name.text.trim();
    final saveName = _nameChanged;
    final current = _current.text;
    final next = _next.text;
    final savePassword = current.isNotEmpty;

    setState(() {
      _saving = true;
      _nameError = null;
      _currentError = null;
      _nextError = null;
    });

    if (saveName) {
      try {
        await auth.updateName(name);
      } on AuthFailure catch (failure) {
        _failed(name: failure.message);
        return;
      }
      // Shown as it was saved, with nothing round it. The password below may
      // still fail, and the screen then stays.
      if (mounted) _name.text = name;
    }

    if (savePassword) {
      try {
        await auth.changePassword(current, next);
      } on AuthFailure catch (failure) {
        // A short password is the new password's fault; any other refusal is
        // about the one that was typed to prove who is asking.
        if (failure.message == _newTooShort) {
          _failed(next: failure.message);
        } else {
          _failed(current: failure.message);
        }
        return;
      }
    }

    // The screen may have gone while the server answered.
    if (mounted) {
      setState(() => _saving = false);
      _back();
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(_updatedMessage),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  /// Ends a save that did not finish, with the line to show under a field.
  void _failed({String? name, String? current, String? next}) {
    if (!mounted) return;
    setState(() {
      _saving = false;
      _nameError = name;
      _currentError = current;
      _nextError = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final auth = ref.watch(authProvider);

    // The server's name replaces the shown one until the person types their
    // own. Only the text changes, so nothing here is rebuilt for it.
    ref.listen(authProvider, (previous, next) {
      if (_nameEdited) return;
      final name = next.displayName ?? '';
      if (_name.text != name) _name.text = name;
    });

    // Unknown counts as having one: the card is only hidden once the server
    // has said the account signs in some other way.
    final showPassword = auth.hasPassword != false;

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: TaskaraMetrics.minTextScale,
      maxScaleFactor: TaskaraMetrics.maxTextScale,
      child: TaskaraBackground(
        child: Scaffold(
          // The page's own background shows through. The body ends where the
          // keyboard starts, so the field being typed in stays in sight and
          // the rest scrolls above the keyboard.
          backgroundColor: tokens.pageTop.withValues(alpha: 0),
          resizeToAvoidBottomInset: true,
          body: StatusBarStrip(
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              // The header spans the screen; the cards bring their own margin.
              padding: EdgeInsets.fromLTRB(
                0,
                headerTopSpace(context),
                0,
                MediaQuery.paddingOf(context).bottom +
                    SettingsMetrics.bottomClear,
              ),
              children: [
                SettingsScreenHeader(title: 'Edit profile', onBack: _back),
                Padding(
                  padding: const EdgeInsets.only(
                    top: SettingsMetrics.headerToCard,
                    left: TaskaraMetrics.screenMarginCard,
                    right: TaskaraMetrics.screenMarginCard,
                  ),
                  child: SettingsFormCard(
                    children: [
                      SettingsField(
                        label: 'Name',
                        icon: SettingsIconKind.person,
                        controller: _name,
                        error: _nameError,
                        textInputAction: TextInputAction.next,
                        textCapitalization: TextCapitalization.words,
                        onChanged: (_) => setState(() {
                          _nameEdited = true;
                          _nameError = null;
                        }),
                      ),
                      SettingsField(
                        label: 'Email',
                        icon: SettingsIconKind.mail,
                        value: auth.email ?? '',
                        helper: 'Your email cannot be changed',
                      ),
                    ],
                  ),
                ),
                if (showPassword) ...[
                  const Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: TaskaraMetrics.screenMarginCard,
                    ),
                    child: SettingsGroupHeading('Change password'),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: TaskaraMetrics.screenMarginCard,
                    ),
                    child: SettingsFormCard(
                      password: true,
                      children: [
                        SettingsField(
                          label: 'Current password',
                          icon: SettingsIconKind.lock,
                          controller: _current,
                          hint: 'Enter your current password',
                          password: true,
                          error: _currentError,
                          textInputAction: TextInputAction.next,
                          onChanged: (_) => setState(() => _currentError = null),
                        ),
                        SettingsField(
                          label: 'New password',
                          icon: SettingsIconKind.lock,
                          controller: _next,
                          hint: 'At least 8 characters',
                          password: true,
                          error: _nextError,
                          textInputAction: TextInputAction.done,
                          onChanged: (_) => setState(() => _nextError = null),
                        ),
                      ],
                    ),
                  ),
                ],
                Padding(
                  padding: const EdgeInsets.only(
                    top: SettingsMetrics.saveTop,
                    left: TaskaraMetrics.screenMarginCard,
                    right: TaskaraMetrics.screenMarginCard,
                  ),
                  child: SettingsPrimaryButton(
                    label: 'Save changes',
                    busy: _saving,
                    onTap: _canSave ? _save : null,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
