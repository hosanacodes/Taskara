// The parts the Settings page is built from, drawn from the settings mockups.

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../theme/taskara_metrics.dart';
import '../../../theme/taskara_text.dart';
import '../../../theme/taskara_tokens.dart';
import '../frosted_card.dart';
import '../motion/taskara_motion.dart';
import '../taskara_auth_widgets.dart' show taskaraCssTextHeight;
import '../taskara_shadow.dart';

/// Sizes and spacing that only the Settings page uses, in logical pixels on
/// the mockups' 390 x 844 frame.
abstract class SettingsMetrics {
  // ── Page ──────────────────────────────────────────────────────────────────

  /// The title's own height, which centres it.
  static const double titleHeight = 42;

  /// Between the title and the profile card.
  static const double titleToCard = 14;

  /// How far the last row scrolls clear of the bottom nav.
  static const double bottomClear = 20;

  // ── Screen header ─────────────────────────────────────────────────────────

  /// The back chevron's tap area, which is also the header's height. It is the
  /// size of the square the mockup draws behind the chevron: 42 and its 1 px
  /// border on each side. The chevron sits in the middle.
  static const double backTapSize = 44;

  /// From the screen's edge to the back square, and from the square to the
  /// title.
  static const double headerSide = TaskaraMetrics.screenMarginCard;
  static const double headerTitleGap = 12;

  /// From the bottom of the header to the card under it.
  static const double headerToCard = 18;

  // ── Rows of a list of things, such as the categories ──────────────────────

  static const double listRowHeight = 52;
  static const double listPaddingLeft = 12;

  /// The width the row's picture is centred in, and the picture's own size.
  static const double listIconBox = 28;
  static const double listArtWidth = 26;
  static const double listArtHeight = 23;

  /// Where such a row's hairline starts, from the card's inner left edge.
  static const double listHairlineInset =
      listPaddingLeft + listIconBox + iconToText;

  // ── Group heading ─────────────────────────────────────────────────────────

  static const double headingTop = 18;
  static const double headingSide = 6;
  static const double headingBottom = 8;

  /// The heading's line box, as the mockup lays it out: 13 px text with CSS
  /// `line-height: normal` is 15 tall. [TaskaraText]'s 1.2 would make it 15.6,
  /// and the six headings would push the last card down by about 7.
  static const double headingFontSize = 13;
  static const double headingLineHeight = 15;

  // ── Cards ─────────────────────────────────────────────────────────────────

  static const double cardRadius = 24;

  /// Above the first row and below the last of a group's card.
  static const double cardPaddingY = 2;

  // ── Rows ──────────────────────────────────────────────────────────────────

  static const double rowPaddingLeft = 14;
  static const double rowPaddingRight = 16;
  static const double rowHeight = 50;
  static const double rowHeightWithLine = 64;
  static const double iconBox = 24;
  static const double iconToText = 14;
  static const double textToValue = 10;
  static const double valueToChevron = 6;
  static const double explanationGap = 2;
  static const double hairlineHeight = 1;
  static const double chevronOpacity = 0.8;

  /// Where a row's hairline starts, from the card's inner left edge.
  static const double hairlineInset = rowPaddingLeft + iconBox + iconToText;

  // ── Profile card ──────────────────────────────────────────────────────────

  static const double profilePaddingX = 16;
  static const double profileTop = 14;
  static const double profileBottom = 13;
  static const double avatarSize = 46;
  /// Between the avatar, the name and the link at the row's end.
  static const double profileGap = 13;
  static const double avatarFontSize = 19;
  static const double emailGap = 1;
  static const double editGap = 2;
  static const double statusTop = 11;
  static const double statusBottom = 12;
  static const double statusIconGap = 8;
  static const double pillHeight = 32;
  static const double pillPaddingX = 13;
  static const double pillRadius = 16;
  static const double pillIconGap = 6;

  // ── Switch ────────────────────────────────────────────────────────────────

  static const double switchWidth = 44;
  static const double switchHeight = 26;
  static const double switchKnob = 20;
  static const double switchInset = 3;

  /// The off track is the secondary text colour at this opacity. The mockups
  /// only draw a switch that is on.
  static const double switchOffOpacity = 0.35;
  static const Duration switchDuration = Duration(milliseconds: 180);

  // ── Edit profile form ─────────────────────────────────────────────────────
  //
  // The field's height, radius, the error gap and the button's size are the
  // form screens' own, in [TaskaraMetrics].

  /// A form card's padding inside its border. The password card has more under
  /// its last field.
  static const double formCardPaddingX = 18;
  static const double formCardBottom = 16;
  static const double formCardBottomPassword = 18;

  /// Above each field's label, in a card.
  static const double fieldTop = 14;

  /// A field's label, as the mockup lays it out: 13 px text with CSS
  /// `line-height: normal`, which is 15 tall.
  static const double fieldLabelFontSize = 13;
  static const double fieldLabelLineHeight = 15;
  static const double fieldLabelGap = 7;

  /// The box's sides: padding, and the gap from its icon to its text.
  static const double fieldPaddingX = 15;
  static const double fieldIconGap = 11;

  /// The eye's tap area, which reaches past its icon on every side.
  static const double fieldEyeTap = 40;

  /// The helper under a field: 12 px text, 14 tall.
  static const double fieldHelperTop = 6;
  static const double fieldHelperFontSize = 12;
  static const double fieldHelperLineHeight = 14;

  /// From the last card to the Save button.
  static const double saveTop = 20;
}

/// The line icons of the Settings page, as SVG elements in a 24 x 24 view box,
/// copied from the settings mockups. [size] and [stroke] are how the mockups
/// draw each one.
enum SettingsIconKind {
  theme(
    '<circle cx="12" cy="12" r="8.5"/><path d="M12 3.5v17"/>'
    '<path d="M12 7.5a4.5 4.5 0 010 9" fill="currentColor" stroke="none"/>',
  ),
  startOfDay(
    '<circle cx="12" cy="13" r="7.5"/>'
    '<path d="M12 9v4l2.5 1.5M5 4L3 6M19 4l2 2"/>',
  ),
  categories(
    '<rect x="4" y="4" width="7" height="7" rx="2"/>'
    '<rect x="13" y="4" width="7" height="7" rx="2"/>'
    '<rect x="4" y="13" width="7" height="7" rx="2"/>'
    '<rect x="13" y="13" width="7" height="7" rx="2"/>',
  ),
  reminder(
    '<circle cx="12" cy="12" r="8.5"/><path d="M12 7.5V12l3 2"/>',
  ),
  morning(
    '<circle cx="12" cy="12" r="4"/>'
    '<path d="M12 3v2M12 19v2M3 12h2M19 12h2M5.6 5.6l1.4 1.4M17 17l1.4 1.4'
    'M18.4 5.6L17 7M7 17l-1.4 1.4"/>',
  ),
  overdue(
    '<circle cx="12" cy="12" r="8.5"/><path d="M12 7.5v5M12 16v.2"/>',
  ),
  nudge(
    '<rect x="4" y="5" width="16" height="15" rx="3.5"/>'
    '<path d="M4 10h16M9 3v4M15 3v4"/>',
  ),
  export(
    '<path d="M12 4v11M7.5 10.5L12 15l4.5-4.5M5 19.5h14"/>',
  ),
  version(
    '<circle cx="12" cy="12" r="8.5"/><path d="M12 11v5M12 7.8v.2"/>',
  ),
  signOut(
    '<path d="M14 4h3a3 3 0 013 3v10a3 3 0 01-3 3h-3"/>'
    '<path d="M4 12h11M11 8l4 4-4 4" transform="translate(-1 0)"/>',
  ),
  bin(
    '<path d="M5 7h14M10 7V5h4v2M7 7l.8 11a2 2 0 002 2h4.4a2 2 0 002-2L17 7'
    'M10.5 11v5M13.5 11v5"/>',
  ),
  chevron(
    '<path d="M9 6l6 6-6 6"/>',
    size: 14,
    stroke: 2.4,
  ),

  /// The back chevron of a screen's header.
  back(
    '<path d="M15 5l-7 7 7 7"/>',
    stroke: 2.4,
  ),

  // The icons of the Edit profile fields.
  person(
    '<circle cx="12" cy="9" r="3.5"/><path d="M5.5 19.5a6.5 6.5 0 0113 0"/>',
    size: 19,
  ),
  mail(
    '<rect x="3.5" y="5.5" width="17" height="13" rx="3"/>'
    '<path d="M4 8l8 5.5L20 8"/>',
    size: 19,
  ),
  lock(
    '<rect x="5" y="10.5" width="14" height="9.5" rx="3"/>'
    '<path d="M8.5 10.5V8a3.5 3.5 0 017 0v2.5"/>',
    size: 19,
  ),
  eye(_eyeShape, size: 19),

  /// The eye with a slash over it, while a password shows. Not in the mockups.
  eyeOff('$_eyeShape<path d="M4 4l16 16"/>', size: 19),
  plus(
    '<path d="M12 5v14M5 12h14"/>',
    size: 16,
    stroke: 2.6,
  ),

  // The backup line's cloud: bare, then with a mark for each state.
  cloud(_cloudShape, size: 18),
  cloudDone(
    '$_cloudShape<path d="M9.5 13.5l2 2 3.5-3.6"/>',
    size: 18,
  ),
  cloudWaiting(
    '$_cloudShape<path d="M12 15.5v-4M10 13.5l2-2 2 2"/>',
    size: 18,
  ),
  cloudSyncing(
    // Thinner than the cloud, so the two arrows stay apart.
    '$_cloudShape<path stroke-width="1.5" d="M10 15.4v-4M8.6 12.8l1.4-1.4 '
    '1.4 1.4M14 11.4v4M12.6 14l1.4 1.4 1.4-1.4"/>',
    size: 18,
  ),
  cloudOffline('$_cloudShape<path d="M4 4l16 16"/>', size: 18),
  cloudError(
    '$_cloudShape<path d="M12 10.5V14M12 16.1v.01"/>',
    size: 18,
  ),

  /// The two arrows on the Sync now pill.
  sync(
    '<path d="M20 11a8 8 0 00-14.3-4.3L4 8.5"/><path d="M4 4v4.5h4.5"/>'
    '<path d="M4 13a8 8 0 0014.3 4.3L20 15.5"/><path d="M20 20v-4.5h-4.5"/>',
    size: 15,
    stroke: 2.3,
  );

  const SettingsIconKind(
    this.shapes, {
    this.size = 20,
    this.stroke = 1.9,
  });

  final String shapes;
  final double size;
  final double stroke;
}

const String _eyeShape =
    '<path d="M2.5 12s3.5-6.5 9.5-6.5 9.5 6.5 9.5 6.5-3.5 6.5-9.5 6.5S2.5 '
    '12 2.5 12z"/><circle cx="12" cy="12" r="2.8"/>';

const String _cloudShape =
    '<path d="M7 18.5a4.5 4.5 0 01-.6-8.96 6 6 0 0111.7 1.5A3.75 3.75 0 0117.5 '
    '18.5z"/>';

/// A mockup line icon, stroked in [color], or the surrounding [IconTheme]'s.
/// Decoration only: the row it sits in says what it is.
class SettingsIcon extends StatelessWidget {
  const SettingsIcon(this.kind, {super.key, this.color});

  final SettingsIconKind kind;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.string(
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" '
      'stroke-width="${kind.stroke}" stroke-linecap="round" '
      'stroke-linejoin="round">${kind.shapes}</svg>',
      width: kind.size,
      height: kind.size,
      theme: SvgTheme(currentColor: color ?? IconTheme.of(context).color!),
      excludeFromSemantics: true,
    );
  }
}

/// The small indigo heading above a group's card.
class SettingsGroupHeading extends StatelessWidget {
  const SettingsGroupHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        SettingsMetrics.headingSide,
        SettingsMetrics.headingTop,
        SettingsMetrics.headingSide,
        SettingsMetrics.headingBottom,
      ),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: TaskaraText.fieldLabel.copyWith(
            color: tokens.indt,
            height: SettingsMetrics.headingLineHeight /
                SettingsMetrics.headingFontSize,
          ),
        ),
      ),
    );
  }
}

/// The top of a screen opened from Settings: a bare back chevron and the
/// [title], placed as the Categories mockup places them. The mockup's square
/// behind the chevron is left out.
///
/// It spans the screen's width, so a screen gives it no side padding of its
/// own, and is [SettingsMetrics.backTapSize] high: the chevron's tap area is
/// the square the mockup draws, in the same place.
class SettingsScreenHeader extends StatelessWidget {
  const SettingsScreenHeader({
    super.key,
    required this.title,
    required this.onBack,
  });

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return SizedBox(
      height: SettingsMetrics.backTapSize,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: SettingsMetrics.headerSide,
        ),
        child: Row(
          children: [
            Semantics(
              button: true,
              label: 'Back',
              child: SizedBox.square(
                dimension: SettingsMetrics.backTapSize,
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: onBack,
                    customBorder: const CircleBorder(),
                    child: Center(
                      child: SettingsIcon(
                        SettingsIconKind.back,
                        color: tokens.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: SettingsMetrics.headerTitleGap),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TaskaraText.greeting.copyWith(color: tokens.ink),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A frosted card that holds a group's [rows], with a hairline between them.
class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    return FrostedCard(
      radius: SettingsMetrics.cardRadius,
      padding: const EdgeInsets.symmetric(vertical: SettingsMetrics.cardPaddingY),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, row) in rows.indexed)
            _RowSlot(topLine: index > 0, child: row),
        ],
      ),
    );
  }
}

/// Tells a row whether the card has a row above it, which it draws its
/// hairline for.
class _RowSlot extends InheritedWidget {
  const _RowSlot({required this.topLine, required super.child});

  final bool topLine;

  static bool topLineOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<_RowSlot>()?.topLine ??
        false;
  }

  @override
  bool updateShouldNotify(_RowSlot oldWidget) => topLine != oldWidget.topLine;
}

/// One row of a [SettingsCard]: an icon, a label with an optional line under
/// it, and at the end a value, a chevron or a [trailing] widget.
///
/// With no [onTap] the row is inert: it looks the same and has no ripple.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.icon,
    required this.label,
    this.explanation,
    this.value,
    this.chevron = false,
    this.trailing,
    this.destructive = false,
    this.onTap,
  });

  final SettingsIconKind icon;
  final String label;

  /// The line under the label.
  final String? explanation;

  /// The text at the row's end.
  final String? value;

  /// The chevron at the row's end, after the [value].
  final bool chevron;

  /// A widget at the row's end, after the value and the chevron.
  final Widget? trailing;

  /// The red icon and label of an action that cannot be undone.
  final bool destructive;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final topLine = _RowSlot.topLineOf(context);
    final value = this.value;
    final explanation = this.explanation;
    final trailing = this.trailing;

    final row = ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: explanation == null
            ? SettingsMetrics.rowHeight
            : SettingsMetrics.rowHeightWithLine,
      ),
      child: Stack(
        // The row's own constraints reach the content, so it can centre in
        // the row's height.
        fit: StackFit.passthrough,
        children: [
          Padding(
            padding: const EdgeInsets.only(
              left: SettingsMetrics.rowPaddingLeft,
              right: SettingsMetrics.rowPaddingRight,
            ),
            child: Row(
              children: [
                SizedBox(
                  width: SettingsMetrics.iconBox,
                  child: Center(
                    child: SettingsIcon(
                      icon,
                      color: destructive ? tokens.red : tokens.indt,
                    ),
                  ),
                ),
                const SizedBox(width: SettingsMetrics.iconToText),
                Expanded(
                  // CSS draws the hairline as the text part's top border, which
                  // moves what is inside it down by its width.
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: topLine ? SettingsMetrics.hairlineHeight : 0,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                label,
                                style: _labelStyle.copyWith(
                                  color: destructive ? tokens.red : tokens.ink,
                                ),
                              ),
                              if (explanation != null)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: SettingsMetrics.explanationGap,
                                  ),
                                  child: Text(
                                    explanation,
                                    style: TaskaraText.meta
                                        .copyWith(color: tokens.mut2),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: SettingsMetrics.textToValue),
                        if (value != null)
                          Text(
                            value,
                            maxLines: 1,
                            softWrap: false,
                            style: _valueStyle.copyWith(color: tokens.mut2),
                          ),
                        if (value != null && (chevron || trailing != null))
                          const SizedBox(width: SettingsMetrics.valueToChevron),
                        if (chevron)
                          SettingsIcon(
                            SettingsIconKind.chevron,
                            color: tokens.mut2.withValues(
                              alpha: SettingsMetrics.chevronOpacity,
                            ),
                          ),
                        if (chevron && trailing != null)
                          const SizedBox(width: SettingsMetrics.valueToChevron),
                        if (trailing != null) trailing,
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (topLine)
            Positioned(
              left: SettingsMetrics.hairlineInset,
              right: SettingsMetrics.rowPaddingRight,
              top: 0,
              height: SettingsMetrics.hairlineHeight,
              child: ColoredBox(color: tokens.btnline),
            ),
        ],
      ),
    );

    final onTap = this.onTap;
    if (onTap == null) return row;

    // Its own Material, so that the ripple is drawn over the card's frost.
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        splashColor: tokens.chipind,
        highlightColor: tokens.btnline,
        child: row,
      ),
    );
  }

  /// 15 / 600: the body size, heavier.
  static final TextStyle _labelStyle =
      TaskaraText.body.copyWith(fontWeight: FontWeight.w600);

  /// 14 / 600.
  static final TextStyle _valueStyle =
      TaskaraText.authSwitch.copyWith(fontWeight: FontWeight.w600);
}

/// The toggle drawn on the Morning summary row: a pill track and a white knob
/// that slides, in the indigo of the sheet's action button when on.
///
/// With a null [onChanged] it is disabled and dimmed.
class TaskaraSwitch extends StatelessWidget {
  const TaskaraSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final onChanged = this.onChanged;
    final enabled = onChanged != null;

    return Semantics(
      toggled: value,
      enabled: enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => onChanged(!value) : null,
        child: Opacity(
          opacity: enabled ? 1 : TaskaraMetrics.taskFormDisabledOpacity,
          child: AnimatedContainer(
            duration: SettingsMetrics.switchDuration,
            curve: TaskaraMotion.entrance,
            width: SettingsMetrics.switchWidth,
            height: SettingsMetrics.switchHeight,
            padding: const EdgeInsets.all(SettingsMetrics.switchInset),
            decoration: BoxDecoration(
              color: value
                  ? tokens.sheetAction
                  : tokens.mut2.withValues(
                      alpha: SettingsMetrics.switchOffOpacity,
                    ),
              borderRadius: BorderRadius.circular(SettingsMetrics.switchHeight / 2),
            ),
            child: AnimatedAlign(
              duration: SettingsMetrics.switchDuration,
              curve: TaskaraMotion.entrance,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: SettingsMetrics.switchKnob,
                height: SettingsMetrics.switchKnob,
                decoration: BoxDecoration(
                  color: TaskaraAccents.primaryButtonText,
                  shape: BoxShape.circle,
                  boxShadow: [
                    taskaraShadow(
                      x: 0,
                      y: 1,
                      blur: 3,
                      color: TaskaraAccents.switchKnobShadow,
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

// ── Edit profile form ───────────────────────────────────────────────────────

/// A frosted card of form fields, as the Edit profile mockups draw it: each of
/// [children] has [SettingsMetrics.fieldTop] above it. The last card has more
/// room under its field when it is the [password] card.
class SettingsFormCard extends StatelessWidget {
  const SettingsFormCard({
    super.key,
    required this.children,
    this.password = false,
  });

  final List<Widget> children;
  final bool password;

  @override
  Widget build(BuildContext context) {
    return FrostedCard(
      radius: SettingsMetrics.cardRadius,
      padding: EdgeInsets.fromLTRB(
        SettingsMetrics.formCardPaddingX,
        SettingsMetrics.cardPaddingY,
        SettingsMetrics.formCardPaddingX,
        password
            ? SettingsMetrics.formCardBottomPassword
            : SettingsMetrics.formCardBottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final child in children)
            Padding(
              padding: const EdgeInsets.only(top: SettingsMetrics.fieldTop),
              child: child,
            ),
        ],
      ),
    );
  }
}

/// A labelled field of a [SettingsFormCard]: the label, a box with an icon at
/// its start, and under it a [helper] and the [error] when there is one.
///
/// With a [controller] the text can be typed. With none it is the read-only
/// [value], drawn in the muted colour. With [password] the text is hidden, and
/// an eye at the end shows or hides it.
class SettingsField extends StatefulWidget {
  const SettingsField({
    super.key,
    required this.label,
    required this.icon,
    this.controller,
    this.focusNode,
    this.value,
    this.hint,
    this.helper,
    this.error,
    this.password = false,
    this.onChanged,
    this.onSubmitted,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
  }) : assert(
          (controller == null) != (value == null),
          'Give a controller to type in, or a value to show.',
        );

  final String label;
  final SettingsIconKind icon;

  final TextEditingController? controller;
  final FocusNode? focusNode;

  /// The text of a field that cannot be edited.
  final String? value;

  final String? hint;
  final String? helper;
  final String? error;
  final bool password;

  /// Called as the person types or deletes, not when the text is set in code.
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;

  @override
  State<SettingsField> createState() => _SettingsFieldState();
}

class _SettingsFieldState extends State<SettingsField> {
  bool _hidden = true;
  FocusNode? _ownFocus;

  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());

  @override
  void dispose() {
    _ownFocus?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final scaler = MediaQuery.textScalerOf(context);
    final error = widget.error;
    final helper = widget.helper;

    // The eye's tap area reaches past its icon, so the padding round it is
    // less by that much.
    const eyeReach = (SettingsMetrics.fieldEyeTap - 19) / 2;

    // Lines as tall as the mockup makes them: see [taskaraCssTextHeight].
    final labelStyle = TaskaraText.fieldLabel.copyWith(
      color: tokens.mut,
      height: SettingsMetrics.fieldLabelLineHeight /
          SettingsMetrics.fieldLabelFontSize,
    );
    final helperStyle = TaskaraText.meta.copyWith(
      color: tokens.mut2,
      fontSize: SettingsMetrics.fieldHelperFontSize,
      height: SettingsMetrics.fieldHelperLineHeight /
          SettingsMetrics.fieldHelperFontSize,
    );

    final box = Container(
      height: TaskaraMetrics.inputHeight,
      padding: EdgeInsets.only(
        left: SettingsMetrics.fieldPaddingX,
        right: widget.password
            ? SettingsMetrics.fieldPaddingX - eyeReach
            : SettingsMetrics.fieldPaddingX,
      ),
      decoration: BoxDecoration(
        color: tokens.auth.fieldFill,
        borderRadius: BorderRadius.circular(TaskaraMetrics.radiusInput),
      ),
      child: Row(
        children: [
          SettingsIcon(widget.icon, color: tokens.mut2),
          const SizedBox(width: SettingsMetrics.fieldIconGap),
          Expanded(child: _text(tokens)),
          if (widget.password) ...[
            const SizedBox(width: SettingsMetrics.fieldIconGap - eyeReach),
            _eye(tokens),
          ],
        ],
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Read out as the field's own label, below.
        ExcludeSemantics(
          child: SizedBox(
            height: taskaraCssTextHeight(scaler, labelStyle),
            child: Text(widget.label, style: labelStyle),
          ),
        ),
        const SizedBox(height: SettingsMetrics.fieldLabelGap),
        widget.controller == null
            ? box
            : GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: _focus.requestFocus,
                child: box,
              ),
        if (helper != null) ...[
          const SizedBox(height: SettingsMetrics.fieldHelperTop),
          SizedBox(
            height: taskaraCssTextHeight(scaler, helperStyle),
            child: Text(helper, style: helperStyle),
          ),
        ],
        if (error != null) ...[
          const SizedBox(height: TaskaraMetrics.fieldErrorGap),
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: TaskaraText.fieldError.copyWith(color: tokens.red),
            ),
          ),
        ],
      ],
    );
  }

  Widget _text(TaskaraTokens tokens) {
    final controller = widget.controller;
    if (controller == null) {
      return Semantics(
        container: true,
        label: widget.label,
        value: widget.value,
        readOnly: true,
        excludeSemantics: true,
        child: Text(
          widget.value!,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TaskaraText.body.copyWith(color: tokens.mut2),
        ),
      );
    }

    return Semantics(
      label: widget.label,
      child: TextField(
        controller: controller,
        focusNode: _focus,
        obscureText: widget.password && _hidden,
        keyboardType: widget.password
            ? TextInputType.visiblePassword
            : TextInputType.name,
        textInputAction: widget.textInputAction,
        textCapitalization: widget.textCapitalization,
        autocorrect: false,
        enableSuggestions: !widget.password,
        onChanged: widget.onChanged,
        onSubmitted: widget.onSubmitted,
        style: TaskaraText.body.copyWith(color: tokens.ink),
        cursorColor: tokens.indt,
        decoration: InputDecoration(
          isCollapsed: true,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: EdgeInsets.zero,
          hintText: widget.hint,
          hintStyle: TaskaraText.body.copyWith(color: tokens.mut2),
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
          radius: SettingsMetrics.fieldEyeTap / 2,
          child: SizedBox.square(
            dimension: SettingsMetrics.fieldEyeTap,
            child: Center(
              child: SettingsIcon(
                _hidden ? SettingsIconKind.eye : SettingsIconKind.eyeOff,
                color: tokens.mut2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The indigo button under a form, such as Save changes. It looks the same
/// whether or not it can be tapped, as the mockup draws it; while [busy] a
/// spinner takes the label's place and taps do nothing.
class SettingsPrimaryButton extends StatelessWidget {
  const SettingsPrimaryButton({
    super.key,
    required this.label,
    required this.onTap,
    this.busy = false,
  });

  final String label;

  /// Null while there is nothing to save.
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final corners = BorderRadius.circular(TaskaraMetrics.radiusPrimaryButton);
    final enabled = onTap != null && !busy;

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      onTap: enabled ? onTap : null,
      excludeSemantics: true,
      child: Container(
        height: TaskaraMetrics.primaryButtonHeight,
        decoration: BoxDecoration(
          color: tokens.sheetAction,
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
              child: busy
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
