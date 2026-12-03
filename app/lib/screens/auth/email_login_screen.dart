import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../router/app_router.dart';
import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_text.dart';
import '../../widgets/taskara/taskara_auth_widgets.dart';
import 'auth_actions.dart';

/// Email sign-in, at `/login/email`.
class EmailLoginScreen extends ConsumerStatefulWidget {
  const EmailLoginScreen({super.key});

  @override
  ConsumerState<EmailLoginScreen> createState() => _EmailLoginScreenState();
}

class _EmailLoginScreenState extends ConsumerState<EmailLoginScreen>
    with AuthFormActions {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (busy || !(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    await submitForm(
      (auth) => auth.signInWithEmail(
        email: _email.text.trim(),
        password: _password.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: TaskaraAuthFormPage(
        title: 'Sign in with email',
        line: 'Welcome back. Enter your details below.',
        onBack: goBack,
        form: [
          const SizedBox(height: TaskaraMetrics.fieldTop),
          TaskaraAuthField(
            label: 'Email',
            icon: TaskaraFieldIcons.mail,
            hint: 'you@example.com',
            controller: _email,
            focusNode: _emailFocus,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            onEditingComplete: _passwordFocus.requestFocus,
            validator: validateEmail,
          ),
          const SizedBox(height: TaskaraMetrics.fieldTop),
          TaskaraAuthField(
            label: 'Password',
            icon: TaskaraFieldIcons.lock,
            hint: 'Enter your password',
            password: true,
            controller: _password,
            focusNode: _passwordFocus,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _signIn(),
            validator: validatePassword,
          ),
          // The link's tap area reaches above and below its text.
          const SizedBox(
            height: TaskaraMetrics.forgotTop -
                TaskaraMetrics.authLinkTapPadding,
          ),
          TaskaraTextLink(
            label: 'Forgot password?',
            style: TaskaraText.authSmallLink,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(
              left: TaskaraMetrics.authLinkTapPadding,
              top: TaskaraMetrics.authLinkTapPadding,
              bottom: TaskaraMetrics.authLinkTapPadding,
            ),
            onTap: () => context.push(AppRoutes.forgotPassword),
          ),
          const SizedBox(
            height: TaskaraMetrics.primaryAfterLinkTop -
                TaskaraMetrics.authLinkTapPadding,
          ),
          TaskaraPrimaryButton(
            label: 'Sign in',
            loading: pending == AuthTask.form,
            onTap: busy ? null : _signIn,
          ),
        ],
        switchLink: TaskaraSwitchLink(
          prompt: 'New to Taskara?',
          action: 'Create an account',
          // In place of this screen, so back still leads to where it came from.
          onTap: busy
              ? null
              : () => leaveScreen(
                    () => context.pushReplacement(AppRoutes.register),
                  ),
        ),
        footer: TaskaraAuthFooter(
          loading: pending == AuthTask.google,
          onGoogle: busy ? null : continueWithGoogle,
        ),
      ),
    );
  }
}
