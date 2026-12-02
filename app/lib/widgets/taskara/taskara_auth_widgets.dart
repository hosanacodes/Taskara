import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_text.dart';
import '../../theme/taskara_tokens.dart';
import 'frosted_card.dart';
import 'hero/hero_carousel.dart' show heroGradientLine;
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

// The envelope and the back arrow, from the mockups.
const String _mailShapes =
    '<rect x="3" y="5" width="18" height="14" rx="3"/><path d="M4 8l8 5.5L20 8"/>';
const String _backShapes = '<path d="M19 12H5M11 6l-6 6 6 6"/>';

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

/// "or" between two hairlines.
class TaskaraOrDivider extends StatelessWidget {
  const TaskaraOrDivider({super.key});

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
      padding: const EdgeInsets.symmetric(
        vertical: TaskaraMetrics.authDividerMargin,
      ),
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

/// A centred text link, such as Continue as guest.
///
/// Its text sits [TaskaraMetrics.authLinkGap] below what is above it. The tap
/// area reaches past the text by [TaskaraMetrics.authLinkTapPadding], so the
/// caller leaves that much less space above it.
class TaskaraTextLink extends StatelessWidget {
  const TaskaraTextLink({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    const reach = TaskaraMetrics.authLinkTapPadding;

    return Center(
      child: Semantics(
        button: true,
        enabled: onTap != null,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(reach + 2),
            child: Padding(
              padding: const EdgeInsets.all(reach),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TaskaraText.authLink.copyWith(color: tokens.indt),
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
