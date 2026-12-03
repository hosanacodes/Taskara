import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_text.dart';
import '../../theme/taskara_tokens.dart';
import 'frosted_card.dart';
import 'hero/hero_carousel.dart' show heroGradientLine;
import 'status_bar_strip.dart';
import 'taskara_background.dart';
import 'taskara_shadow.dart';

// ── Artwork ─────────────────────────────────────────────────────────────────

const String _photoLight = 'assets/images/auth/city-light-grad.jpg';
const String _photoDark = 'assets/images/auth/city-dark-grad.jpg';
const String _photoDescription =
    'A hand holding a phone showing the Taskara dashboard, with a city at '
    'dusk behind';

/// The Google mark, from the login mockup (48 x 48 view box).
const String _googleMark = '<svg viewBox="0 0 48 48">'
    '<path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 '
    '2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 '
    '17.74 9.5 24 9.5z"/>'
    '<path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94'
    'c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z"/>'
    '<path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14'
    '.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97'
    '-6.19z"/>'
    '<path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 '
    '1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 '
    '14.62 48 24 48z"/>'
    '</svg>';

String _lineIcon(String shapes, double strokeWidth) =>
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" '
    'stroke-width="$strokeWidth" stroke-linecap="round" '
    'stroke-linejoin="round">$shapes</svg>';

// The envelope, the back arrow and the eye, from the mockups.
const String _mailShapes =
    '<rect x="3" y="5" width="18" height="14" rx="3"/><path d="M4 8l8 5.5L20 8"/>';
const String _backShapes = '<path d="M19 12H5M11 6l-6 6 6 6"/>';
const String _eyeShapes =
    '<path d="M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z"/>'
    '<circle cx="12" cy="12" r="3"/>';

/// The slash drawn over the eye while a password shows. Not in the mockups.
const String _eyeSlash = '<path d="M4 4l16 16"/>';

/// The icons at the start of a field, from the mockups (24 x 24 view box).
abstract class TaskaraFieldIcons {
  static const String mail = _mailShapes;
  static const String lock =
      '<rect x="5" y="10.5" width="14" height="10" rx="3"/>'
      '<path d="M8 10.5V8a4 4 0 018 0v2.5"/>';
  static const String person = '<circle cx="12" cy="8" r="4"/>'
      '<path d="M4.5 20a7.5 7.5 0 0115 0"/>';
}

// ── Photo card ──────────────────────────────────────────────────────────────

/// The photo card at the top of the welcome screen: a hand holding a phone with
/// the dashboard on it, the city at dusk behind, indigo rising from the bottom.
///
/// The photo is the one for the current theme. It is [height] high and as wide
/// as the space it is given. [topLeft], such as a back button, sits
/// [TaskaraMetrics.photoButtonInset] from the card's top left corner.
class TaskaraAuthPhotoCard extends StatelessWidget {
  const TaskaraAuthPhotoCard({super.key, required this.height, this.topLeft});

  final double height;
  final Widget? topLeft;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final auth = theme.extension<TaskaraTokens>()!.auth;
    final corners = BorderRadius.circular(TaskaraMetrics.radiusLoginPhotoCard);

    return DecoratedBox(
      // What shows until the photo is drawn, and the shadow round the card.
      decoration: BoxDecoration(
        borderRadius: corners,
        gradient: _CssAngleGradient(
          degrees: TaskaraTokens.heroGradientAngle,
          colors: [auth.photoTop, auth.photoBottom],
        ),
        boxShadow: [
          for (final shadow in auth.photoShadow)
            taskaraShadow(
              x: shadow.offset.dx,
              y: shadow.offset.dy,
              blur: shadow.blurRadius, // tokens hold the CSS blur value
              color: shadow.color,
            ),
        ],
      ),
      child: SizedBox(
        height: height,
        child: ClipRRect(
          borderRadius: corners,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                theme.brightness == Brightness.dark ? _photoDark : _photoLight,
                fit: BoxFit.cover,
                alignment: TaskaraMetrics.welcomePhotoAlignment,
                semanticLabel: _photoDescription,
              ),
              if (topLeft != null)
                Positioned(
                  left: TaskaraMetrics.photoButtonInset,
                  top: TaskaraMetrics.photoButtonInset,
                  child: topLeft!,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The photo band at the top of email sign-in and create account: the same
/// photo as the welcome card, showing the top of the phone and the skyline,
/// with an indigo fade along its bottom edge and a back button.
class TaskaraAuthPhotoBand extends StatelessWidget {
  const TaskaraAuthPhotoBand({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final auth = theme.extension<TaskaraTokens>()!.auth;
    final corners = BorderRadius.circular(TaskaraMetrics.radiusAuthPhotoBand);

    return DecoratedBox(
      // What shows until the photo is drawn, and the shadow round the band.
      decoration: BoxDecoration(
        borderRadius: corners,
        gradient: _CssAngleGradient(
          degrees: TaskaraTokens.heroGradientAngle,
          colors: [auth.photoTop, auth.photoBottom],
        ),
        boxShadow: [
          for (final shadow in auth.photoShadow)
            taskaraShadow(
              x: shadow.offset.dx,
              y: shadow.offset.dy,
              blur: shadow.blurRadius, // tokens hold the CSS blur value
              color: shadow.color,
            ),
        ],
      ),
      child: SizedBox(
        height: TaskaraMetrics.photoBandHeight,
        child: ClipRRect(
          borderRadius: corners,
          child: Stack(
            children: [
              Positioned(
                top: TaskaraMetrics.photoBandImageTop,
                left: 0,
                right: 0,
                height: TaskaraMetrics.photoBandImageHeight,
                child: Image.asset(
                  theme.brightness == Brightness.dark
                      ? _photoDark
                      : _photoLight,
                  fit: BoxFit.cover,
                  semanticLabel: _photoDescription,
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: TaskaraMetrics.photoBandFadeHeight,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        auth.photoFade,
                        auth.photoFade.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: TaskaraMetrics.photoButtonInset,
                top: TaskaraMetrics.photoButtonInset,
                child: TaskaraPhotoBackButton(onTap: onBack),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A linear gradient along a CSS angle, worked out for the box it is painted
/// in. The card's height follows the screen, so the line cannot be set ahead.
class _CssAngleGradient extends LinearGradient {
  const _CssAngleGradient({required this.degrees, required super.colors});

  final double degrees;

  @override
  Shader createShader(Rect rect, {TextDirection? textDirection}) {
    final (begin, end) = heroGradientLine(degrees, rect.size);
    return LinearGradient(begin: begin, end: end, colors: colors)
        .createShader(rect, textDirection: textDirection);
  }
}

/// The frosted back button over a photo.
class TaskaraPhotoBackButton extends StatelessWidget {
  const TaskaraPhotoBackButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(TaskaraMetrics.radiusHeaderIconButton);

    return Semantics(
      button: true,
      label: 'Back',
      onTap: onTap,
      excludeSemantics: true,
      child: ClipRRect(
        borderRadius: corners,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(
            sigmaX: TaskaraMetrics.photoButtonBlurSigma,
            sigmaY: TaskaraMetrics.photoButtonBlurSigma,
            tileMode: TileMode.mirror,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: TaskaraAccents.photoButtonFill,
              borderRadius: corners,
              border: Border.all(
                color: TaskaraAccents.photoButtonBorder,
                width: TaskaraMetrics.buttonBorderWidth,
              ),
            ),
            child: SizedBox.square(
              dimension: TaskaraMetrics.headerIconButtonSize,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: onTap,
                  borderRadius: corners,
                  child: Center(
                    child: SvgPicture.string(
                      _lineIcon(
                        _backShapes,
                        TaskaraMetrics.photoButtonIconStroke,
                      ),
                      width: TaskaraMetrics.backIconSize,
                      height: TaskaraMetrics.backIconSize,
                      // White in both themes.
                      theme: const SvgTheme(
                        currentColor: TaskaraAccents.heroText,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Buttons ─────────────────────────────────────────────────────────────────

/// The white primary button, Continue with Google.
///
/// While [loading] it is disabled and a small spinner takes the Google mark's
/// place.
class TaskaraGoogleButton extends StatelessWidget {
  const TaskaraGoogleButton({
    super.key,
    required this.onTap,
    this.loading = false,
    this.label = 'Continue with Google',
  });

  final VoidCallback? onTap;
  final bool loading;
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final corners = BorderRadius.circular(TaskaraMetrics.radiusPrimaryButton);
    final enabled = onTap != null && !loading;

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      onTap: enabled ? onTap : null,
      excludeSemantics: true,
      child: Container(
        height: TaskaraMetrics.primaryButtonHeight,
        decoration: BoxDecoration(
          color: TaskaraAccents.googleButtonFill,
          borderRadius: corners,
          border: Border.all(
            color: tokens.auth.googleBorder,
            width: TaskaraMetrics.buttonBorderWidth,
          ),
          boxShadow: [
            for (final shadow in tokens.auth.googleShadow)
              taskaraShadow(
                x: shadow.offset.dx,
                y: shadow.offset.dy,
                blur: shadow.blurRadius, // tokens hold the CSS blur value
                color: shadow.color,
              ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: corners,
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (loading)
                    SizedBox.square(
                      dimension: TaskaraMetrics.authSpinnerSize,
                      child: CircularProgressIndicator(
                        strokeWidth: TaskaraMetrics.authSpinnerStroke,
                        color: tokens.indt,
                      ),
                    )
                  else
                    SvgPicture.string(
                      _googleMark,
                      width: TaskaraMetrics.authButtonIconSize,
                      height: TaskaraMetrics.authButtonIconSize,
                    ),
                  const SizedBox(width: TaskaraMetrics.authButtonIconGap),
                  Text(
                    label,
                    style: TaskaraText.rowTitle.copyWith(
                      color: TaskaraAccents.googleButtonText,
                    ),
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

/// The frosted secondary button, such as Continue with email.
class TaskaraFrostedButton extends StatelessWidget {
  const TaskaraFrostedButton({
    super.key,
    required this.shapes,
    required this.label,
    required this.onTap,
  });

  /// Continue with email.
  const TaskaraFrostedButton.email({
    super.key,
    required this.onTap,
    this.label = 'Continue with email',
  }) : shapes = _mailShapes;

  /// SVG elements in a 24 x 24 view box, stroked in the label's colour.
  final String shapes;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: SizedBox(
        height: TaskaraMetrics.emailSecondaryButtonHeight,
        child: FrostedCard.auth(
          radius: TaskaraMetrics.radiusPrimaryButton,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SvgPicture.string(
                      _lineIcon(shapes, 2),
                      width: TaskaraMetrics.authButtonIconSize,
                      height: TaskaraMetrics.authButtonIconSize,
                      theme: SvgTheme(currentColor: tokens.ink),
                    ),
                    const SizedBox(width: TaskaraMetrics.authButtonIconGap),
                    Text(
                      label,
                      style: TaskaraText.rowTitle.copyWith(color: tokens.ink),
                    ),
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

// ── Divider, link and terms ─────────────────────────────────────────────────

/// The height a browser gives [lines] lines of [style]: the lines times the
/// line height, as it is, with no rounding.
///
/// Flutter rounds each line up to a whole pixel, so a paragraph of 34.5 px, as
/// the mockup's title is, comes out 35 px and everything under it sits a bit
/// lower. A box of this height round the text keeps what follows where the
/// mockup puts it.
double taskaraCssTextHeight(TextScaler scaler, TextStyle style, [int lines = 1]) {
  return lines * scaler.scale(style.fontSize!) * style.height!;
}

/// How many lines [text] takes in [width], at the text size in force.
int taskaraLineCount(BuildContext context, InlineSpan text, double width) {
  final painter = TextPainter(
    text: text,
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
  )..layout(maxWidth: width);
  final lines = painter.computeLineMetrics().length;
  painter.dispose();
  return lines;
}

/// "or" between two hairlines.
class TaskaraOrDivider extends StatelessWidget {
  const TaskaraOrDivider({
    super.key,
    this.margin = const EdgeInsets.symmetric(
      vertical: TaskaraMetrics.authDividerMargin,
    ),
  });

  /// The space round the row: the welcome screen's, unless given.
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final auth = Theme.of(context).extension<TaskaraTokens>()!.auth;
    final textHeight = taskaraCssTextHeight(
      MediaQuery.textScalerOf(context),
      TaskaraText.authDivider,
    );
    final line = Expanded(
      child: SizedBox(
        height: TaskaraMetrics.authDividerThickness,
        child: ColoredBox(color: auth.divider),
      ),
    );

    return Padding(
      padding: margin,
      child: Row(
        children: [
          line,
          const SizedBox(width: TaskaraMetrics.authDividerGap),
          SizedBox(
            height: textHeight,
            child: Text(
              'or',
              style: TaskaraText.authDivider.copyWith(color: auth.caption),
            ),
          ),
          const SizedBox(width: TaskaraMetrics.authDividerGap),
          line,
        ],
      ),
    );
  }
}

/// A text link, such as Continue as guest or Forgot password.
///
/// The tap area reaches past the text by [padding], so the caller leaves that
/// much less space round it. By default it is centred, in
/// [TaskaraText.authLink].
class TaskaraTextLink extends StatelessWidget {
  const TaskaraTextLink({
    super.key,
    required this.label,
    required this.onTap,
    this.style = TaskaraText.authLink,
    this.alignment = Alignment.center,
    this.padding = const EdgeInsets.all(TaskaraMetrics.authLinkTapPadding),
  });

  final String label;
  final VoidCallback? onTap;
  final TextStyle style;
  final Alignment alignment;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Align(
      alignment: alignment,
      heightFactor: 1,
      child: Semantics(
        button: true,
        enabled: onTap != null,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(
              TaskaraMetrics.authLinkTapPadding + 2,
            ),
            child: Padding(
              padding: padding,
              child: SizedBox(
                height: taskaraCssTextHeight(
                  MediaQuery.textScalerOf(context),
                  style,
                ),
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: style.copyWith(color: tokens.indt),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The line under a form that switches between sign-in and create account,
/// such as "New to Taskara? Create an account". The whole line takes the tap.
class TaskaraSwitchLink extends StatelessWidget {
  const TaskaraSwitchLink({
    super.key,
    required this.prompt,
    required this.action,
    required this.onTap,
  });

  final String prompt;
  final String action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    const reach = TaskaraMetrics.authLinkTapPadding;

    return Center(
      heightFactor: 1,
      child: Semantics(
        button: true,
        enabled: onTap != null,
        label: '$prompt $action',
        onTap: onTap,
        excludeSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(reach + 2),
            child: Padding(
              padding: const EdgeInsets.all(reach),
              child: SizedBox(
                height: taskaraCssTextHeight(
                  MediaQuery.textScalerOf(context),
                  TaskaraText.authSwitch,
                ),
                // Kept to one line: it shrinks if the screen is too narrow.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text.rich(
                    TextSpan(
                      text: '$prompt ',
                      style: TaskaraText.authSwitch.copyWith(
                        color: tokens.auth.muted,
                      ),
                      children: [
                        TextSpan(
                          text: action,
                          style: TaskaraText.authSwitchAction.copyWith(
                            color: tokens.indt,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "By continuing you agree to the Terms and Privacy Policy". The two links are
/// styled but do nothing, as those pages do not exist yet.
class TaskaraTermsLine extends StatelessWidget {
  const TaskaraTermsLine({super.key});

  /// The line's text style and width, for working out its height.
  static TextSpan span(TaskaraTokens tokens) {
    final link = TaskaraText.authTermsLink.copyWith(color: tokens.indt);
    return TextSpan(
      style: TaskaraText.authTerms.copyWith(color: tokens.auth.caption),
      children: [
        const TextSpan(text: 'By continuing you agree to the '),
        TextSpan(text: 'Terms', style: link),
        const TextSpan(text: ' and '),
        TextSpan(text: 'Privacy Policy', style: link),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: TaskaraMetrics.authTermsSideInset,
      ),
      child: Text.rich(span(tokens), textAlign: TextAlign.center),
    );
  }
}

// ── Forms ───────────────────────────────────────────────────────────────────

/// The width a browser draws a [width] px border at: a whole number of device
/// pixels, rounded down.
///
/// A mockup box whose height does not include its border, such as a field, is
/// as tall as its height plus this twice.
double taskaraCssBorderWidth(
  BuildContext context, [
  double width = TaskaraMetrics.buttonBorderWidth,
]) {
  final ratio = MediaQuery.devicePixelRatioOf(context);
  return math.max(1, (width * ratio).floorToDouble()) / ratio;
}

/// A labelled field on a form card: the label, a box with an icon at its start,
/// and under it the message when what was typed needs fixing.
///
/// With [password] the text is hidden, and an eye at the end shows or hides
/// it. Put it inside a [Form]: [validator] runs when the form is validated.
class TaskaraAuthField extends StatefulWidget {
  const TaskaraAuthField({
    super.key,
    required this.label,
    required this.icon,
    required this.controller,
    required this.focusNode,
    required this.validator,
    this.hint,
    this.password = false,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.onEditingComplete,
    this.onSubmitted,
  });

  final String label;

  /// One of [TaskaraFieldIcons].
  final String icon;

  final TextEditingController controller;
  final FocusNode focusNode;

  /// The message to show for this text, or null when it is fine.
  final String? Function(String value) validator;

  final String? hint;
  final bool password;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final VoidCallback? onEditingComplete;
  final ValueChanged<String>? onSubmitted;

  @override
  State<TaskaraAuthField> createState() => _TaskaraAuthFieldState();
}

class _TaskaraAuthFieldState extends State<TaskaraAuthField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final scaler = MediaQuery.textScalerOf(context);

    // The mockup's height is inside the border, and the text sits in the
    // middle of it, as in the mockup's flex row.
    final border = taskaraCssBorderWidth(context);
    final verticalPadding = (TaskaraMetrics.inputHeight -
            taskaraCssTextHeight(scaler, TaskaraText.body)) /
        2;
    // The eye's tap area reaches past its icon on every side.
    const eyeReach =
        (TaskaraMetrics.fieldEyeTapSize - TaskaraMetrics.fieldIconSize) / 2;

    return FormField<String>(
      validator: (_) => widget.validator(widget.controller.text),
      builder: (field) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Read out as the field's own label, below.
          ExcludeSemantics(
            child: SizedBox(
              height: taskaraCssTextHeight(scaler, TaskaraText.fieldLabel),
              child: Text(
                widget.label,
                style: TaskaraText.fieldLabel.copyWith(color: tokens.ink),
              ),
            ),
          ),
          const SizedBox(height: TaskaraMetrics.fieldLabelGap),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: widget.focusNode.requestFocus,
            child: Container(
              height: TaskaraMetrics.inputHeight + 2 * border,
              padding: EdgeInsets.only(
                left: TaskaraMetrics.fieldSidePadding,
                right: widget.password
                    ? TaskaraMetrics.fieldSidePadding - eyeReach
                    : TaskaraMetrics.fieldSidePadding,
              ),
              decoration: BoxDecoration(
                color: tokens.auth.fieldFill,
                borderRadius:
                    BorderRadius.circular(TaskaraMetrics.radiusInput),
                border: Border.all(
                  color: tokens.auth.fieldBorder,
                  width: border,
                ),
              ),
              child: Row(
                children: [
                  SvgPicture.string(
                    _lineIcon(widget.icon, 2),
                    width: TaskaraMetrics.fieldIconSize,
                    height: TaskaraMetrics.fieldIconSize,
                    theme: SvgTheme(currentColor: tokens.auth.muted),
                  ),
                  const SizedBox(width: TaskaraMetrics.fieldIconGap),
                  Expanded(child: _input(tokens, verticalPadding)),
                  if (widget.password) ...[
                    const SizedBox(
                      width: TaskaraMetrics.fieldIconGap - eyeReach,
                    ),
                    _eye(tokens),
                  ],
                ],
              ),
            ),
          ),
          if (field.hasError) ...[
            const SizedBox(height: TaskaraMetrics.fieldErrorGap),
            Semantics(
              liveRegion: true,
              child: Text(
                field.errorText!,
                style: TaskaraText.fieldError.copyWith(color: tokens.red),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _input(TaskaraTokens tokens, double verticalPadding) {
    return Semantics(
      label: widget.label,
      child: TextField(
        controller: widget.controller,
        focusNode: widget.focusNode,
        obscureText: widget.password && _hidden,
        keyboardType: widget.keyboardType ??
            (widget.password ? TextInputType.visiblePassword : null),
        textInputAction: widget.textInputAction,
        textCapitalization: widget.textCapitalization,
        autocorrect: false,
        enableSuggestions: !widget.password,
        onEditingComplete: widget.onEditingComplete,
        onSubmitted: widget.onSubmitted,
        style: TaskaraText.body.copyWith(color: tokens.ink),
        cursorColor: tokens.indt,
        decoration: InputDecoration(
          isCollapsed: true,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(vertical: verticalPadding),
          hintText: widget.hint,
          hintStyle: TaskaraText.body.copyWith(color: tokens.auth.caption),
        ),
      ),
    );
  }

  Widget _eye(TaskaraTokens tokens) {
    void toggle() => setState(() => _hidden = !_hidden);

    return Semantics(
      button: true,
      label: _hidden ? 'Show password' : 'Hide password',
      onTap: toggle,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkResponse(
          onTap: toggle,
          // Next on the keyboard moves between fields, not onto the eye.
          canRequestFocus: false,
          radius: TaskaraMetrics.fieldEyeTapSize / 2,
          child: SizedBox.square(
            dimension: TaskaraMetrics.fieldEyeTapSize,
            child: Center(
              child: SvgPicture.string(
                _lineIcon(_hidden ? _eyeShapes : '$_eyeShapes$_eyeSlash', 2),
                width: TaskaraMetrics.fieldIconSize,
                height: TaskaraMetrics.fieldIconSize,
                theme: SvgTheme(currentColor: tokens.auth.muted),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The indigo primary button of a form, such as Sign in.
///
/// While [loading] it is disabled and a small spinner takes the label's place.
class TaskaraPrimaryButton extends StatelessWidget {
  const TaskaraPrimaryButton({
    super.key,
    required this.label,
    required this.onTap,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final corners = BorderRadius.circular(TaskaraMetrics.radiusPrimaryButton);
    final enabled = onTap != null && !loading;

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      onTap: enabled ? onTap : null,
      excludeSemantics: true,
      child: Container(
        height: TaskaraMetrics.primaryButtonHeight,
        decoration: BoxDecoration(
          color: tokens.auth.primaryFill,
          borderRadius: corners,
          boxShadow: [
            for (final shadow in tokens.auth.primaryShadow)
              taskaraShadow(
                x: shadow.offset.dx,
                y: shadow.offset.dy,
                blur: shadow.blurRadius, // tokens hold the CSS blur value
                color: shadow.color,
              ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: corners,
            child: Center(
              child: loading
                  ? const SizedBox.square(
                      dimension: TaskaraMetrics.authSpinnerSize,
                      child: CircularProgressIndicator(
                        strokeWidth: TaskaraMetrics.authSpinnerStroke,
                        color: TaskaraAccents.primaryButtonText,
                      ),
                    )
                  : Text(
                      label,
                      style: TaskaraText.rowTitle.copyWith(
                        color: TaskaraAccents.primaryButtonText,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The "or" and Continue with Google pinned to the bottom of a form screen.
class TaskaraAuthFooter extends StatelessWidget {
  const TaskaraAuthFooter({
    super.key,
    required this.onGoogle,
    this.loading = false,
  });

  final VoidCallback? onGoogle;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TaskaraOrDivider(
          margin: EdgeInsets.only(bottom: TaskaraMetrics.footerDividerGap),
        ),
        TaskaraGoogleButton(onTap: onGoogle, loading: loading),
      ],
    );
  }
}

/// The page email sign-in and create account share: the photo band, the title
/// and line, the frosted form card, the switch line, and the footer pinned to
/// the bottom.
///
/// It scrolls when it does not fit. While the keyboard is open the footer is
/// left out, and the focused field scrolls into view.
class TaskaraAuthFormPage extends StatelessWidget {
  const TaskaraAuthFormPage({
    super.key,
    required this.title,
    required this.line,
    required this.onBack,
    required this.form,
    required this.switchLink,
    required this.footer,
  });

  final String title;
  final String line;
  final VoidCallback onBack;

  /// What goes in the form card, top to bottom.
  final List<Widget> form;

  final Widget switchLink;
  final Widget footer;

  @override
  Widget build(BuildContext context) {
    // Read here, above the Scaffold, which takes the keyboard's inset out of
    // what is below it.
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: TaskaraMetrics.minTextScale,
      maxScaleFactor: TaskaraMetrics.maxTextScale,
      // The background is outside the Scaffold, so it does not move or
      // repaint as the keyboard comes and goes.
      child: TaskaraBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: LayoutBuilder(
            builder: (context, constraints) =>
                _page(context, constraints.biggest, keyboardOpen),
          ),
        ),
      ),
    );
  }

  Widget _page(BuildContext context, Size room, bool keyboardOpen) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final scaler = MediaQuery.textScalerOf(context);
    final textWidth = room.width - 2 * TaskaraMetrics.screenMarginAuth;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    // The card's border takes its 1 px here, but the browser's is thinner:
    // the difference comes out of the padding, so the card is as tall as the
    // mockup's.
    final cardPadding = TaskaraMetrics.formCardPadding -
        EdgeInsets.all(
          TaskaraFrost.borderWidth - taskaraCssBorderWidth(context),
        );

    // The boxes are as tall as the mockup makes them: see
    // [taskaraCssTextHeight].
    double heightOf(String text, TextStyle style) => taskaraCssTextHeight(
          scaler,
          style,
          taskaraLineCount(
            context,
            TextSpan(text: text, style: style),
            textWidth,
          ),
        );

    return StatusBarStrip(
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: room.height),
          child: IntrinsicHeight(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: TaskaraMetrics.authTopSpace(context)),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: TaskaraMetrics.screenMarginCard,
                  ),
                  child: TaskaraAuthPhotoBand(onBack: onBack),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    TaskaraMetrics.screenMarginAuth,
                    TaskaraMetrics.formTitleTop,
                    TaskaraMetrics.screenMarginAuth,
                    0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        height: heightOf(title, TaskaraText.authTitle),
                        child: Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: TaskaraText.authTitle.copyWith(
                              color: tokens.ink,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: TaskaraMetrics.formTitleLineGap),
                      SizedBox(
                        height: heightOf(line, TaskaraText.body),
                        child: Text(
                          line,
                          style: TaskaraText.body.copyWith(
                            color: tokens.auth.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    TaskaraMetrics.screenMarginCard,
                    TaskaraMetrics.formCardTop,
                    TaskaraMetrics.screenMarginCard,
                    0,
                  ),
                  child: FrostedCard.auth(
                    padding: cardPadding,
                    child: Material(
                      type: MaterialType.transparency,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: form,
                      ),
                    ),
                  ),
                ),
                // The switch line's tap area reaches above its text.
                const SizedBox(
                  height: TaskaraMetrics.switchLinkTop -
                      TaskaraMetrics.authLinkTapPadding,
                ),
                switchLink,
                const Spacer(),
                if (keyboardOpen)
                  const SizedBox(height: TaskaraMetrics.footerMinGap)
                else
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      TaskaraMetrics.screenMarginAuth,
                      TaskaraMetrics.footerMinGap,
                      TaskaraMetrics.screenMarginAuth,
                      TaskaraMetrics.footerBottom + bottomInset,
                    ),
                    child: footer,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
