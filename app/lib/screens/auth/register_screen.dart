import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../router/app_router.dart';
import '../../theme/taskara_metrics.dart';
import '../../widgets/taskara/taskara_auth_widgets.dart';
import 'auth_actions.dart';

/// Create account, at `/register`.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen>
    with AuthFormActions {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _nameFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _nameFocus.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _createAccount() async {
    if (busy || !(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    await submitForm(
      (auth) => auth.register(
        name: _name.text.trim(),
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
        title: 'Create your account',
        line: 'Back up your tasks and sync them everywhere.',
        onBack: goBack,
        form: [
          const SizedBox(height: TaskaraMetrics.fieldTop),
          TaskaraAuthField(
            label: 'Name',
            icon: TaskaraFieldIcons.person,
            hint: 'Your name',
            controller: _name,
            focusNode: _nameFocus,
            keyboardType: TextInputType.name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            onEditingComplete: _emailFocus.requestFocus,
            validator: validateName,
          ),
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
            hint: 'At least 8 characters',
            password: true,
            controller: _password,
            focusNode: _passwordFocus,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _createAccount(),
            validator: validateNewPassword,
          ),
          const SizedBox(height: TaskaraMetrics.primaryAfterFieldTop),
          TaskaraPrimaryButton(
            label: 'Create account',
            loading: pending == AuthTask.form,
            onTap: busy ? null : _createAccount,
          ),
        ],
        switchLink: TaskaraSwitchLink(
          prompt: 'Already have an account?',
          action: 'Sign in',
          // In place of this screen, so back still leads to where it came from.
          onTap: busy
              ? null
              : () => leaveScreen(
                    () => context.pushReplacement(AppRoutes.loginEmail),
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
