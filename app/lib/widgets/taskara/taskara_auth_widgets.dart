import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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

/// How the photo is drawn: as welcome's card, as the band, or between the two.
class _PhotoShape {
  const _PhotoShape({
    required this.height,
    required this.radius,
    required this.imageTop,
    required this.imageHeight,
    required this.imageAlignment,
  });

  /// Welcome's card, [height] high, which the image fills.
  const _PhotoShape.card(this.height)
      : radius = TaskaraMetrics.radiusLoginPhotoCard,
        imageTop = 0,
        imageHeight = height,
        imageAlignment = TaskaraMetrics.welcomePhotoAlignment;

  /// The band of a form screen.
  static const _PhotoShape band = _PhotoShape(
    height: TaskaraMetrics.photoBandHeight,
    radius: TaskaraMetrics.radiusAuthPhotoBand,
    imageTop: TaskaraMetrics.photoBandImageTop,
    imageHeight: TaskaraMetrics.photoBandImageHeight,
    imageAlignment: Alignment.center,
  );

  static _PhotoShape lerp(_PhotoShape a, _PhotoShape b, double t) {
    return _PhotoShape(
      height: ui.lerpDouble(a.height, b.height, t)!,
      radius: ui.lerpDouble(a.radius, b.radius, t)!,
      imageTop: ui.lerpDouble(a.imageTop, b.imageTop, t)!,
      imageHeight: ui.lerpDouble(a.imageHeight, b.imageHeight, t)!,
      imageAlignment: Alignment.lerp(a.imageAlignment, b.imageAlignment, t)!,
    );
  }

  final double height;
  final double radius;

  /// The box the image covers: its top, measured from the photo's, and height.
  final double imageTop;
  final double imageHeight;

  /// Which part of the image shows where its box is not its shape.
  final Alignment imageAlignment;
}

/// The photo with its rounded corners and shadow, drawn as [shape].
///
/// The photo is the one for the current theme, as wide as the space it is
/// given. [fade] is how strong the indigo fade along its bottom edge is, and
/// [button] sits [TaskaraMetrics.photoButtonInset] from its top left corner.
class _AuthPhoto extends StatelessWidget {
  const _AuthPhoto({required this.shape, this.fade = 0, this.button});

  final _PhotoShape shape;
  final double fade;
  final Widget? button;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final auth = theme.extension<TaskaraTokens>()!.auth;
    final corners = BorderRadius.circular(shape.radius);

    return DecoratedBox(
      // What shows until the photo is drawn, and the shadow round it.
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
        height: shape.height,
        child: ClipRRect(
          borderRadius: corners,
          child: Stack(
            children: [
              Positioned(
                top: shape.imageTop,
                left: 0,
                right: 0,
                height: shape.imageHeight,
                // A still photo has nothing for remove animations to stop,
                // and with that setting on [Image] lets go of its picture once
                // it has it. After the phone trims memory, the next screen's
                // photo then shows only when it has loaded again.
                child: MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    disableAnimations: false,
                  ),
                  child: Image.asset(
                    theme.brightness == Brightness.dark
                        ? _photoDark
                        : _photoLight,
                    fit: BoxFit.cover,
                    alignment: shape.imageAlignment,
                    semanticLabel: _photoDescription,
                  ),
                ),
              ),
              if (fade > 0)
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
                          auth.photoFade.withValues(
                            alpha: auth.photoFade.a * fade,
                          ),
                          auth.photoFade.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              if (button != null)
                Positioned(
                  left: TaskaraMetrics.photoButtonInset,
                  top: TaskaraMetrics.photoButtonInset,
                  child: button!,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The photo card at the top of the welcome screen: a hand holding a phone with
/// the dashboard on it, the city at dusk behind, indigo rising from the bottom.
///
/// It is [height] high. [topLeft], such as a back button, sits over its top
/// left corner. While a form screen takes welcome's place, or leaves it, that
/// screen draws the photo and this one is hidden.
class TaskaraAuthPhotoCard extends StatelessWidget {
  const TaskaraAuthPhotoCard({super.key, required this.height, this.topLeft});

  final double height;
  final Widget? topLeft;

  @override
  Widget build(BuildContext context) {
    // Where the screen above starts its photo from, and ends it.
    final route = ModalRoute.of(context);
    if (route is _AuthRoute) {
      route._card = context;
      route._cardHasButton = topLeft != null;
    }

    return _AuthMoving(
      builder: (context, motion, child) => Visibility(
        visible: !(motion != null &&
            motion.move == _AuthMove.morph &&
            !motion.isUpper &&
            motion.t > 0),
        maintainSize: true,
        maintainAnimation: true,
        maintainState: true,
        child: child!,
      ),
      child: _AuthPhoto(shape: _PhotoShape.card(height), button: topLeft),
    );
  }
}

/// The photo band at the top of email sign-in and create account: the same
/// photo as the welcome card, showing the top of the phone and the skyline,
/// with an indigo fade along its bottom edge and a back button.
///
/// Coming from welcome it starts as that screen's card, and going back it ends
/// as it. Its own place in the layout never changes.
class TaskaraAuthPhotoBand extends StatefulWidget {
  const TaskaraAuthPhotoBand({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  State<TaskaraAuthPhotoBand> createState() => _TaskaraAuthPhotoBandState();
}

class _TaskaraAuthPhotoBandState extends State<TaskaraAuthPhotoBand> {
  final _slot = GlobalKey();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: _slot,
      height: TaskaraMetrics.photoBandHeight,
      child: _AuthMoving(builder: (context, motion, _) => _photo(motion)),
    );
  }

  Widget _photo(_AuthMotion? motion) {
    var shape = _PhotoShape.band;
    var fade = 1.0;
    var button = 1.0;
    var drop = 0.0;
    var shown = true;

    final upper = motion != null && motion.isUpper;
    if (upper && motion.move == _AuthMove.morph) {
      final card = motion.cardRect;
      final progress = TaskaraMetrics.authCurve.transform(motion.t);
      shape = _PhotoShape.lerp(
        _PhotoShape.card(card?.height ?? TaskaraMetrics.welcomePhotoHeight),
        _PhotoShape.band,
        progress,
      );
      fade = TaskaraMetrics.authBandChromeInterval.transform(motion.t);
      // A card with a back button of its own already has it where the band's is.
      button = motion.cardHasButton ? 1 : fade;
      // Welcome may be scrolled, so its card may not be level with the band.
      final slot = _slot.currentContext?.findRenderObject();
      if (card != null && slot is RenderBox && slot.hasSize) {
        drop = (card.top - slot.localToGlobal(Offset.zero).dy) * (1 - progress);
      }
      // Until the move starts, the card below is the one that shows.
      shown = motion.t > 0;
    } else if (upper && motion.move == _AuthMove.swap) {
      // The screen below shows its band until the two have changed places.
      shown = false;
    }

    return Visibility(
      visible: shown,
      maintainSize: true,
      maintainAnimation: true,
      maintainState: true,
      child: IgnorePointer(
        ignoring: motion?.move != null,
        // The photo reaches below the band's place while it is taller.
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              top: drop,
              left: 0,
              right: 0,
              height: shape.height,
              child: _AuthPhoto(
                shape: shape,
                fade: fade,
                button: button > 0
                    ? TaskaraPhotoBackButton(
                        onTap: widget.onBack,
                        visibility: button,
                      )
                    : null,
              ),
            ),
          ],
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
  const TaskaraPhotoBackButton({
    super.key,
    required this.onTap,
    this.visibility = 1,
  });

  final VoidCallback onTap;

  /// How far the button has faded in, 0 to 1.
  final double visibility;

  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(TaskaraMetrics.radiusHeaderIconButton);
    final blur = ui.ImageFilter.blur(
      sigmaX: TaskaraMetrics.photoButtonBlurSigma,
      sigmaY: TaskaraMetrics.photoButtonBlurSigma,
      tileMode: TileMode.mirror,
    );

    return Semantics(
      button: true,
      label: 'Back',
      onTap: onTap,
      excludeSemantics: true,
      child: ClipRRect(
        borderRadius: corners,
        child: BackdropFilter(
          // Part way in, the blurred backdrop is laid faintly over the sharp
          // one: the blur itself is not animated.
          filter: visibility < 1
              ? ui.ImageFilter.compose(
                  outer: ColorFilter.matrix([
                    1, 0, 0, 0, 0, //
                    0, 1, 0, 0, 0, //
                    0, 0, 1, 0, 0, //
                    0, 0, 0, visibility, 0,
                  ]),
                  inner: blur,
                )
              : blur,
          child: _Faded(
            opacity: visibility,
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
      child: Stack(
        fit: StackFit.expand,
        children: [
          const _AuthBackdrop(),
          Scaffold(
            backgroundColor: Colors.transparent,
            body: LayoutBuilder(
              builder: (context, constraints) =>
                  _page(context, constraints.biggest, keyboardOpen),
            ),
          ),
        ],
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
                TaskaraAuthContent(
                  child: Padding(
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
                ),
                TaskaraAuthContent(
                  child: Padding(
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
                ),
                // The switch line's tap area reaches above its text.
                const SizedBox(
                  height: TaskaraMetrics.switchLinkTop -
                      TaskaraMetrics.authLinkTapPadding,
                ),
                TaskaraAuthContent(child: switchLink),
                const Spacer(),
                if (keyboardOpen)
                  const SizedBox(height: TaskaraMetrics.footerMinGap)
                else
                  TaskaraAuthContent.pinned(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        TaskaraMetrics.screenMarginAuth,
                        TaskaraMetrics.footerMinGap,
                        TaskaraMetrics.screenMarginAuth,
                        TaskaraMetrics.footerBottom + bottomInset,
                      ),
                      child: footer,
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

// ── Screen transitions ──────────────────────────────────────────────────────
//
// One auth screen does not slide over another. The route on top drives one
// animation and both screens draw their share of it: the upper screen draws the
// photo, from welcome's card to its own band; each screen fades and moves its
// own content; and only one of them shows the page background, which so stands
// still. At rest a screen is drawn as if none of this were here.

/// Which auth screen a [TaskaraAuthPage] shows.
enum TaskaraAuthScreen { welcome, signIn, createAccount }

/// How one auth screen takes another's place.
enum _AuthMove {
  /// Welcome's photo card becomes a form screen's band, or back.
  morph,

  /// Email sign-in and create account change places under a still band.
  swap,

  /// A plain cross-fade, when the system asks for no animations.
  fade,
}

/// The move between the screen [below] and the one [above] it, or null when the
/// screen above moves in its own way.
_AuthMove? _moveBetween(TaskaraAuthScreen below, TaskaraAuthScreen above) {
  if (above == TaskaraAuthScreen.welcome || above == below) return null;
  if (SemanticsBinding.instance.disableAnimations) return _AuthMove.fade;
  return below == TaskaraAuthScreen.welcome ? _AuthMove.morph : _AuthMove.swap;
}

/// The page of an auth route.
///
/// Between two auth screens it moves as described above. Over any other screen,
/// and back to one, it moves as [transitionsBuilder] says.
class TaskaraAuthPage extends Page<Object?> {
  const TaskaraAuthPage({
    super.key,
    required this.screen,
    required this.child,
    required this.transitionDuration,
    required this.reverseTransitionDuration,
    required this.transitionsBuilder,
    this.fullscreenDialog = false,
  });

  final TaskaraAuthScreen screen;
  final Widget child;
  final Duration transitionDuration;
  final Duration reverseTransitionDuration;
  final RouteTransitionsBuilder transitionsBuilder;
  final bool fullscreenDialog;

  @override
  Route<Object?> createRoute(BuildContext context) => _AuthRoute(this);
}

class _AuthRoute extends PageRoute<Object?> {
  _AuthRoute(TaskaraAuthPage page) : super(settings: page);

  TaskaraAuthPage get _page => settings as TaskaraAuthPage;

  /// Every auth route there is, to find the one a new route covers.
  static final List<_AuthRoute> _routes = [];

  /// Whether nothing is over this route.
  bool _onTop = false;

  /// The route under this one, as the navigator last said.
  Route<dynamic>? _below;

  /// How this route came, or is going: null for its own transition.
  _AuthMove? _move;

  /// The screen under the move this route is running.
  _AuthRoute? _runningOver;

  /// This screen's share of a running morph or swap.
  final _AuthMotion motion = _AuthMotion();

  /// Welcome's photo card, noted as it is built.
  BuildContext? _card;
  bool _cardHasButton = false;

  /// Where welcome's photo card is on the screen.
  Rect? get cardRect {
    final card = _card;
    if (card == null || !card.mounted) return null;
    final box = card.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  Duration get transitionDuration => _page.transitionDuration;

  @override
  Duration get reverseTransitionDuration => _page.reverseTransitionDuration;

  @override
  bool get fullscreenDialog => _page.fullscreenDialog;

  @override
  bool get maintainState => true;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  /// The usual controller, but one the system's remove animations setting does
  /// not speed up, so that the cross-fade lasts as long as it should.
  @override
  AnimationController createAnimationController() {
    return AnimationController(
      duration: transitionDuration,
      reverseDuration: reverseTransitionDuration,
      debugLabel: debugLabel,
      animationBehavior: AnimationBehavior.preserve,
      vsync: navigator!,
    );
  }

  /// How long [move] takes, or the route's own transition of length [own].
  static Duration _lasts(_AuthMove? move, Duration own) {
    return switch (move) {
      _AuthMove.morph => TaskaraMetrics.authMorphDuration,
      _AuthMove.swap => TaskaraMetrics.authSwitchDuration,
      _AuthMove.fade => TaskaraMetrics.authReducedDuration,
      // As Flutter runs it with animations removed: in a twentieth of the time.
      null => SemanticsBinding.instance.disableAnimations ? own * 0.05 : own,
    };
  }

  /// Hands a morph or swap over [lower] to the two screens to draw.
  void _run(_AuthRoute lower) {
    final move = _move;
    if (move != _AuthMove.morph && move != _AuthMove.swap) return;
    _stopRun();
    _runningOver = lower;
    final animation = controller!..addStatusListener(_onRunStatus);
    motion.run(move!, animation, lower, isUpper: true);
    lower.motion.run(move, animation, lower, isUpper: false);
  }

  void _onRunStatus(AnimationStatus status) {
    if (status.isAnimating) return;
    final lower = _runningOver;
    _stopRun();
    if (lower != null && _routes.contains(lower)) lower.motion.rest();
    // A screen that has left stays as it ended until it is disposed.
    if (status.isCompleted) motion.rest();
  }

  void _stopRun() {
    _runningOver = null;
    controller?.removeStatusListener(_onRunStatus);
  }

  @override
  void install() {
    super.install();
    _routes.add(this);
  }

  @override
  void didAdd() {
    _onTop = true;
    super.didAdd();
  }

  @override
  TickerFuture didPush() {
    // The route this one covers has not heard of it yet, so is still on top.
    _AuthRoute? covered;
    for (final route in _routes) {
      if (route != this && route._onTop && route.navigator == navigator) {
        covered = route;
      }
    }
    _onTop = true;
    _move = covered == null
        ? null
        : _moveBetween(covered._page.screen, _page.screen);
    controller!.duration = _lasts(_move, transitionDuration);
    if (covered != null) _run(covered);
    return super.didPush();
  }

  @override
  bool didPop(Object? result) {
    _onTop = false;
    final under = _below;
    _move = under is _AuthRoute
        ? _moveBetween(under._page.screen, _page.screen)
        : null;
    controller!.reverseDuration = _lasts(_move, reverseTransitionDuration);
    if (under is _AuthRoute) _run(under);
    return super.didPop(result);
  }

  @override
  void didPopNext(Route<dynamic> nextRoute) {
    _onTop = true;
    super.didPopNext(nextRoute);
  }

  @override
  void didChangeNext(Route<dynamic>? nextRoute) {
    _onTop = nextRoute == null;
    super.didChangeNext(nextRoute);
  }

  @override
  void didChangePrevious(Route<dynamic>? previousRoute) {
    _below = previousRoute;
    super.didChangePrevious(previousRoute);
  }

  @override
  void dispose() {
    final lower = _runningOver;
    if (lower != null) {
      // Gone in mid-move: the screen below must not stay half drawn.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_routes.contains(lower)) lower.motion.rest();
      });
    }
    _stopRun();
    _routes.remove(this);
    motion
      ..stop()
      ..dispose();
    super.dispose();
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      child: _page.child,
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // Both stay in the tree whatever the move, so the screen keeps its state.
    // For a morph or a swap neither moves: the screens draw those themselves.
    // This is built again on every tick of [animation].
    return _Faded(
      opacity: _move == _AuthMove.fade ? animation.value : 1,
      child: _page.transitionsBuilder(
        context,
        _move == null ? animation : kAlwaysCompleteAnimation,
        secondaryAnimation,
        child,
      ),
    );
  }
}

/// A screen's share of a running morph or swap. Notifies on every frame of it,
/// and when it ends.
class _AuthMotion extends ChangeNotifier {
  _AuthMove? _move;
  Animation<double>? _animation;
  _AuthRoute? _lower;
  bool _isUpper = false;

  /// The running move, or null at rest.
  _AuthMove? get move => _move;

  /// Whether this is the screen on top.
  bool get isUpper => _isUpper;

  /// How far in the screen on top is: 0 not at all, 1 fully. Back runs it from
  /// 1 to 0, so that everything drawn from it plays in reverse.
  double get t => _animation?.value ?? 1;

  /// Welcome's photo card, on the screen below.
  Rect? get cardRect => _lower?.cardRect;
  bool get cardHasButton => _lower?._cardHasButton ?? false;

  void run(
    _AuthMove move,
    Animation<double> animation,
    _AuthRoute lower, {
    required bool isUpper,
  }) {
    stop();
    _move = move;
    _lower = lower;
    _isUpper = isUpper;
    _animation = animation..addListener(notifyListeners);
  }

  /// Back to rest without telling anyone.
  void stop() {
    _animation?.removeListener(notifyListeners);
    _animation = null;
    _lower = null;
    _move = null;
  }

  void rest() {
    stop();
    notifyListeners();
  }
}

/// Rebuilds on every frame of this screen's share of a morph or swap. On a
/// screen that is not on an auth route, [builder] gets null.
class _AuthMoving extends StatelessWidget {
  const _AuthMoving({required this.builder, this.child});

  final Widget Function(
    BuildContext context,
    _AuthMotion? motion,
    Widget? child,
  ) builder;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context);
    final motion = route is _AuthRoute ? route.motion : null;
    return ListenableBuilder(
      listenable: motion ?? kAlwaysDismissedAnimation,
      builder: (context, child) => builder(context, motion, child),
      child: child,
    );
  }
}

/// A block of an auth screen that the next one does not share. It fades out as
/// its screen is left for another, and fades in, rising into place, as its
/// screen arrives. It takes no taps meanwhile.
class TaskaraAuthContent extends StatelessWidget {
  const TaskaraAuthContent({super.key, required this.child}) : _pinned = false;

  /// The block pinned to the bottom of a form screen. Both form screens have
  /// it, so it stays put while they change places.
  const TaskaraAuthContent.pinned({super.key, required this.child})
      : _pinned = true;

  final Widget child;
  final bool _pinned;

  @override
  Widget build(BuildContext context) {
    return _AuthMoving(
      child: child,
      builder: (context, motion, child) {
        var opacity = 1.0;
        var drop = 0.0;
        if (motion != null && motion.move == _AuthMove.morph) {
          if (motion.isUpper) {
            final arrived =
                TaskaraMetrics.authEnterInterval.transform(motion.t);
            opacity = arrived;
            drop = TaskaraMetrics.authEnterRise * (1 - arrived);
          } else {
            final left = TaskaraMetrics.authLeaveInterval.transform(motion.t);
            opacity = 1 - left;
            drop = -TaskaraMetrics.authLeaveRise * left;
          }
        } else if (motion != null && motion.move == _AuthMove.swap) {
          final arrived = TaskaraMetrics.authCurve.transform(motion.t);
          if (_pinned) {
            // The screen below goes on drawing it.
            opacity = motion.isUpper ? 0 : 1;
          } else if (motion.isUpper) {
            opacity = arrived;
            drop = TaskaraMetrics.authSwitchRise * (1 - arrived);
          } else {
            opacity = 1 - arrived;
          }
        }
        return IgnorePointer(
          ignoring: motion?.move != null,
          child: _Faded(opacity: opacity, drop: drop, child: child!),
        );
      },
    );
  }
}

/// [child] at [opacity], [drop] below its place. At full opacity and no drop it
/// is painted as if this were not there, so that a screen at rest is pixel for
/// pixel what it is without it. [Opacity] and [FadeTransition] keep a layer of
/// their own even at 1, which moves the odd anti-aliased pixel.
class _Faded extends SingleChildRenderObjectWidget {
  const _Faded({required this.opacity, this.drop = 0, required super.child});

  final double opacity;
  final double drop;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderFaded(opacity, drop);
  }

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderFaded)
      ..opacity = opacity
      ..drop = drop;
  }
}

class _RenderFaded extends RenderProxyBox {
  _RenderFaded(this._opacity, this._drop);

  double _opacity;
  set opacity(double value) {
    if (_opacity == value) return;
    final composited = alwaysNeedsCompositing;
    final visible = _opacity > 0;
    _opacity = value;
    if (composited != alwaysNeedsCompositing) markNeedsCompositingBitsUpdate();
    if (visible != _opacity > 0) markNeedsSemanticsUpdate();
    markNeedsPaint();
  }

  double _drop;
  set drop(double value) {
    if (_drop == value) return;
    _drop = value;
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  @override
  bool get alwaysNeedsCompositing =>
      child != null && _opacity > 0 && _opacity < 1;

  @override
  bool paintsChild(RenderBox child) => _opacity > 0;

  // The cached card textures ask where they are.
  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.translateByDouble(0, _drop, 0, 1);
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (_opacity > 0) super.visitChildrenForSemantics(visitor);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null || _opacity <= 0) {
      layer = null;
    } else if (_opacity >= 1) {
      layer = null;
      context.paintChild(child, offset.translate(0, _drop));
    } else {
      layer = context.pushOpacity(
        offset,
        ui.Color.getAlphaFromOpacity(_opacity),
        (context, origin) =>
            context.paintChild(child, origin.translate(0, _drop)),
        oldLayer: layer as OpacityLayer?,
      );
    }
  }
}

/// The page background of a form screen. While the screen arrives over another
/// auth screen, or leaves it, that one's background shows in its place.
class _AuthBackdrop extends StatelessWidget {
  const _AuthBackdrop();

  @override
  Widget build(BuildContext context) {
    return _AuthMoving(
      builder: (context, motion, child) {
        var shown = true;
        if (motion != null && motion.isUpper) {
          if (motion.move == _AuthMove.morph) {
            // The screen below shows its content under this one until that
            // content has gone.
            shown = motion.t >= TaskaraMetrics.authLeaveInterval.end;
          } else if (motion.move == _AuthMove.swap) {
            shown = false;
          }
        }
        return Visibility(
          visible: shown,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: child!,
        );
      },
      child: const TaskaraBackground(child: SizedBox.shrink()),
    );
  }
}

// ── Keyboard ────────────────────────────────────────────────────────────────

/// Closes the keyboard and waits until it is gone, so that a transition does
/// not start while the screen is still changing size.
Future<void> taskaraCloseKeyboard(BuildContext context) async {
  final view = View.of(context);
  FocusManager.instance.primaryFocus?.unfocus();
  final waited = Stopwatch()..start();
  while (view.viewInsets.bottom > 0 &&
      waited.elapsed < TaskaraMetrics.authKeyboardWait) {
    await WidgetsBinding.instance.endOfFrame;
  }
}
