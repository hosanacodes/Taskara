import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../theme/glass_theme.dart';
import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_text.dart';
import '../../theme/taskara_tokens.dart';
import '../../providers/auth_providers.dart';
import '../../router/app_router.dart';
import '../../widgets/taskara/taskara_auth_widgets.dart';
import '../../widgets/taskara/taskara_background.dart';
import 'auth_actions.dart' show accountRestoredMessage, showAuthNotice;

const String _title = 'Welcome to Taskara';
const String _line =
    'Sign in to keep your tasks backed up and in sync on every device.';

/// The welcome screen: the first sign-in choice.
///
/// Reached from the splash for someone who is signed out, where it is the first
/// screen. A guest can also open it, from Settings or from the sync button,
/// and then it has a back arrow.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  bool _isLoading = false;

  // ── Auth actions ──────────────────────────────────────────────────────────

  Future<void> _signInWithGoogle() async {
    setState(() => _isLoading = true);
    // Taken now: the dashboard takes this screen's place.
    final messenger = ScaffoldMessenger.of(context);
    try {
      final restored =
          await ref.read(authStateProvider.notifier).signInWithGoogle();
      // It returns without signing in when the person closes Google's account
      // chooser; then there is nowhere to go.
      if (mounted && ref.read(authStateProvider).isAuthenticated) {
        if (restored) showAuthNotice(messenger, accountRestoredMessage);
        context.go(AppRoutes.dashboard);
      }
    } catch (e) {
      if (mounted) _showError('Google sign-in failed. Please try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _continueAsGuest() async {
    if (ref.read(authStateProvider).isGuest) {
      // Already a guest, here from Settings or the sync button. Starting guest
      // mode again would restart its clock, so just go back.
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(AppRoutes.dashboard);
      }
      return;
    }
    await ref.read(authStateProvider.notifier).continueAsGuest();
    if (mounted) context.go(AppRoutes.dashboard);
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

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: TaskaraMetrics.minTextScale,
      maxScaleFactor: TaskaraMetrics.maxTextScale,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: TaskaraBackground(
          child: Material(
            type: MaterialType.transparency,
            child: LayoutBuilder(
              builder: (context, constraints) =>
                  _page(context, tokens, constraints.biggest),
            ),
          ),
        ),
      ),
    );
  }

  /// The page for a screen of [screen] size: the photo as tall as it can be,
  /// the terms line at the bottom, and a scroll when they do not fit.
  Widget _page(BuildContext context, TaskaraTokens tokens, Size screen) {
    final top = TaskaraMetrics.authTopSpace(context);
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final textScaler = MediaQuery.textScalerOf(context);
    final textWidth = screen.width - 2 * TaskaraMetrics.screenMarginAuth;

    // Flutter rounds each line of text up to a whole pixel, which a browser
    // does not, so the title and the line sit in boxes as tall as the mockup
    // makes them (34.5 and 2 x 21.75), and what follows stays in place.
    int linesOf(InlineSpan text, double width, [TextAlign? align]) {
      final painter = TextPainter(
        text: text,
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
        textAlign: align ?? TextAlign.start,
      )..layout(maxWidth: width);
      final lines = painter.computeLineMetrics().length;
      painter.dispose();
      return lines;
    }

    final titleHeight = taskaraCssTextHeight(
      textScaler,
      TaskaraText.authTitleWelcome,
      linesOf(
        const TextSpan(text: _title, style: TaskaraText.authTitleWelcome),
        textWidth,
      ),
    );
    final lineHeight = taskaraCssTextHeight(
      textScaler,
      TaskaraText.authLine,
      linesOf(
        const TextSpan(text: _line, style: TaskaraText.authLine),
        textWidth,
      ),
    );
    final termsHeight = taskaraCssTextHeight(
      textScaler,
      TaskaraText.authTerms,
      linesOf(
        TaskaraTermsLine.span(tokens),
        screen.width - 2 * TaskaraMetrics.authTermsSideInset,
        TextAlign.center,
      ),
    );

    // What the photo has to leave room for: everything under it, and the
    // terms line at the bottom.
    final underPhoto = TaskaraMetrics.welcomeTitleTop +
        titleHeight +
        TaskaraMetrics.welcomeLineGap +
        lineHeight +
        TaskaraMetrics.welcomeButtonsTop +
        TaskaraMetrics.primaryButtonHeight +
        2 * TaskaraMetrics.authDividerMargin +
        taskaraCssTextHeight(textScaler, TaskaraText.authDivider) +
        TaskaraMetrics.emailSecondaryButtonHeight +
        TaskaraMetrics.authLinkGap +
        taskaraCssTextHeight(textScaler, TaskaraText.authLink) +
        TaskaraMetrics.authLinkTapPadding;
    final termsBlock = TaskaraMetrics.authTermsMinGap +
        termsHeight +
        TaskaraMetrics.authTermsBottom +
        bottomInset;
    final photoHeight = (screen.height - top - underPhoto - termsBlock).clamp(
      TaskaraMetrics.welcomePhotoMinHeight,
      TaskaraMetrics.welcomePhotoHeight,
    );

    final busy = _isLoading;

    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: screen.height),
        child: IntrinsicHeight(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: top),

              // Photo card, with a back arrow when there is somewhere to go back to.
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: TaskaraMetrics.screenMarginCard,
                ),
                child: TaskaraAuthPhotoCard(
                  height: photoHeight,
                  // Asked of this screen's own route. GoRouter's canPop would
                  // also count a screen over this one, and a rebuild while
                  // covered would leave an arrow here with nowhere to go.
                  topLeft: (ModalRoute.canPopOf(context) ?? false)
                      ? TaskaraPhotoBackButton(onTap: () => context.pop())
                      : null,
                ),
              ),

              // Heading and line.
              TaskaraAuthContent(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    TaskaraMetrics.screenMarginAuth,
                    TaskaraMetrics.welcomeTitleTop,
                    TaskaraMetrics.screenMarginAuth,
                    0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        height: titleHeight,
                        child: Text(
                          _title,
                          style: TaskaraText.authTitleWelcome.copyWith(
                            color: tokens.ink,
                          ),
                        ),
                      ),
                      const SizedBox(height: TaskaraMetrics.welcomeLineGap),
                      SizedBox(
                        height: lineHeight,
                        child: Text(
                          _line,
                          style: TaskaraText.authLine.copyWith(
                            color: tokens.auth.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // The three ways in.
              TaskaraAuthContent(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    TaskaraMetrics.screenMarginAuth,
                    TaskaraMetrics.welcomeButtonsTop,
                    TaskaraMetrics.screenMarginAuth,
                    0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TaskaraGoogleButton(
                        onTap: busy ? null : _signInWithGoogle,
                        loading: busy,
                      ),
                      const TaskaraOrDivider(),
                      TaskaraFrostedButton.email(
                        onTap: busy
                            ? null
                            : () => context.push(AppRoutes.loginEmail),
                      ),
                      // The link's tap area reaches past its text, so it
                      // starts that much sooner.
                      const SizedBox(
                        height: TaskaraMetrics.authLinkGap -
                            TaskaraMetrics.authLinkTapPadding,
                      ),
                      TaskaraTextLink(
                        label: 'Continue as guest',
                        onTap: busy ? null : _continueAsGuest,
                      ),
                    ],
                  ),
                ),
              ),

              const Spacer(),

              // The terms line, a set distance above the bottom edge.
              TaskaraAuthContent(
                child: Padding(
                  padding: EdgeInsets.only(
                    top: TaskaraMetrics.authTermsMinGap,
                    bottom: TaskaraMetrics.authTermsBottom + bottomInset,
                  ),
                  child: const TaskaraTermsLine(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
