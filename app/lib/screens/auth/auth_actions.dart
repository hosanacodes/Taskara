import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../providers/auth_providers.dart';
import '../../router/app_router.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../theme/glass_theme.dart';
import '../../widgets/taskara/taskara_auth_widgets.dart';

/// What a form screen is waiting for.
enum AuthTask { form, google }

/// Said after a sign-in that brought back an account deleted within its grace
/// period.
const String accountRestoredMessage = 'Welcome back. Your account was restored.';

/// Shows [message] in the app's themed floating snackbar. It belongs to
/// [messenger], the app's, so it is still there once the screen that asked for
/// it has been left.
void showAuthNotice(ScaffoldMessengerState messenger, String message) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
}

/// What email sign-in and create account share: running a sign-in, what the
/// buttons show meanwhile, the error snackbar and the back button.
mixin AuthFormActions<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  AuthTask? _pending;

  /// What is in progress, or null. The buttons are disabled while it is set.
  AuthTask? get pending => _pending;
  bool get busy => _pending != null;

  /// Signs in or registers with what is in the form. An [action] that returns
  /// true has brought back a deleted account, which is said once the dashboard
  /// is open.
  Future<void> submitForm(Future<Object?> Function(AuthNotifier auth) action) {
    return _run(
      AuthTask.form,
      action,
      (error) => error is AuthFailure
          ? error.message
          : 'Something went wrong. Please try again.',
    );
  }

  Future<void> continueWithGoogle() {
    return _run(
      AuthTask.google,
      (auth) => auth.signInWithGoogle(),
      (_) => 'Google sign-in failed. Please try again.',
    );
  }

  /// Back to where this screen was opened from, or to the welcome screen.
  void goBack() {
    leaveScreen(() {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(AppRoutes.login);
      }
    });
  }

  bool _leaving = false;

  /// Closes the keyboard, then runs [go], so that the transition does not start
  /// with the keyboard still up. It does nothing if this screen has been left
  /// meanwhile, or is already waiting to be.
  Future<void> leaveScreen(VoidCallback go) async {
    if (_leaving) return;
    _leaving = true;
    await taskaraCloseKeyboard(context);
    _leaving = false;
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) go();
  }

  Future<void> _run(
    AuthTask task,
    Future<Object?> Function(AuthNotifier auth) action,
    String Function(Object error) message,
  ) async {
    if (busy) return;
    setState(() => _pending = task);
    // Taken now: the dashboard takes this screen's place.
    final messenger = ScaffoldMessenger.of(context);
    try {
      final restored = await action(ref.read(authStateProvider.notifier));
      // Google returns without signing in when its chooser is closed.
      if (mounted && ref.read(authStateProvider).isAuthenticated) {
        if (restored == true) showAuthNotice(messenger, accountRestoredMessage);
        context.go(AppRoutes.dashboard);
      }
    } catch (error) {
      if (mounted) _showError(message(error));
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message, style: AppTheme.bodyMedium.copyWith(color: Colors.white)),
      backgroundColor: AppColors.statusOverdue,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMD),
      ),
      margin: const EdgeInsets.all(AppSpacing.spaceMD),
    ));
  }
}

// ── Field rules ─────────────────────────────────────────────────────────────

/// The server's limit on a display name.
const int nameMaxLength = 80;

String? validateName(String value) {
  final name = value.trim();
  if (name.isEmpty) return 'Name is required';
  // Counted as the server counts: by character, not by UTF-16 unit.
  if (name.runes.length > nameMaxLength) {
    return 'Use $nameMaxLength characters or fewer';
  }
  return null;
}

String? validateEmail(String value) {
  if (value.trim().isEmpty) return 'Email is required';
  if (!value.contains('@')) return 'Enter a valid email';
  return null;
}

/// The password typed to sign in.
String? validatePassword(String value) {
  return value.isEmpty ? 'Password is required' : null;
}

/// The password chosen for a new account.
String? validateNewPassword(String value) {
  if (value.isEmpty) return 'Password is required';
  if (value.length < 8) return 'At least 8 characters required';
  return null;
}
