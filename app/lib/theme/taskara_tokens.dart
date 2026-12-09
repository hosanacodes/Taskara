import 'dart:ui' show lerpDouble;

// ThemeExtension lives in the Material library, and the rest of the app has
// not moved to material_ui yet.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// One radial glow on the page background.
///
/// Mirrors CSS `radial-gradient(circle at X Y, color, transparent R%)`:
/// [radius] is a fraction of the distance from [center] to the farthest
/// corner (not of the width), and [color] fades to its own zero alpha.
@immutable
class TaskaraGlow {
  const TaskaraGlow({
    required this.color,
    required this.center,
    required this.radius,
  });

  final Color color;
  final FractionalOffset center;
  final double radius;

  static TaskaraGlow lerp(TaskaraGlow a, TaskaraGlow b, double t) {
    return TaskaraGlow(
      color: Color.lerp(a.color, b.color, t)!,
      center: FractionalOffset.lerp(a.center, b.center, t)!,
      radius: lerpDouble(a.radius, b.radius, t)!,
    );
  }
}

/// Frosted glass recipe: vertical fill, border, drop shadow, inner top
/// highlight and backdrop blur.
@immutable
class TaskaraFrost {
  const TaskaraFrost({
    required this.fillTop,
    required this.fillBottom,
    required this.border,
    required this.shadow,
    required this.highlight,
    required this.blur,
  });

  static const double borderWidth = 1;
  static const double highlightHeight = 1;

  final Color fillTop;
  final Color fillBottom;
  final Color border;
  final List<BoxShadow> shadow;

  /// Inner highlight along the top edge. [BoxShadow] has no inset mode, so
  /// the widget that uses this recipe has to paint it.
  final Color highlight;

  /// Backdrop blur as the CSS `blur()` value, which is the Gaussian sigma.
  final double blur;

  static TaskaraFrost lerp(TaskaraFrost a, TaskaraFrost b, double t) {
    return TaskaraFrost(
      fillTop: Color.lerp(a.fillTop, b.fillTop, t)!,
      fillBottom: Color.lerp(a.fillBottom, b.fillBottom, t)!,
      border: Color.lerp(a.border, b.border, t)!,
      shadow: BoxShadow.lerpList(a.shadow, b.shadow, t)!,
      highlight: Color.lerp(a.highlight, b.highlight, t)!,
      blur: lerpDouble(a.blur, b.blur, t)!,
    );
  }
}

/// Colours only the auth screens use: the splash, the welcome screen and the
/// sign-in forms.
///
/// The auth mockups carry a few values of their own, such as a lighter muted
/// text in dark, so they are kept apart from the shared colour table.
@immutable
class TaskaraAuth {
  const TaskaraAuth({
    required this.muted,
    required this.caption,
    required this.divider,
    required this.googleBorder,
    required this.googleShadow,
    required this.photoTop,
    required this.photoBottom,
    required this.photoShadow,
    required this.splashGlow,
    required this.photoFade,
    required this.fieldFill,
    required this.fieldBorder,
    required this.primaryFill,
    required this.primaryShadow,
  });

  /// The line under an auth title, and the icons in a field.
  final Color muted;

  /// The "or" between the buttons, the terms line and a field's hint.
  final Color caption;

  /// The hairlines either side of "or".
  final Color divider;

  /// The white Continue with Google button's border and shadow. The shadow's
  /// blur is the CSS value.
  final Color googleBorder;
  final List<BoxShadow> googleShadow;

  /// What shows behind the login photo until it is drawn, and its shadow. The
  /// shadow's blur is the CSS value.
  final Color photoTop;
  final Color photoBottom;
  final List<BoxShadow> photoShadow;

  /// The indigo glow behind the splash's tile.
  final Color splashGlow;

  /// The colour the photo band fades into at its bottom edge.
  final Color photoFade;

  /// A text field's fill and border.
  final Color fieldFill;
  final Color fieldBorder;

  /// The indigo primary button (Sign in, Create account) and its shadow. The
  /// shadow's blur is the CSS value.
  final Color primaryFill;
  final List<BoxShadow> primaryShadow;

  static TaskaraAuth lerp(TaskaraAuth a, TaskaraAuth b, double t) {
    return TaskaraAuth(
      muted: Color.lerp(a.muted, b.muted, t)!,
      caption: Color.lerp(a.caption, b.caption, t)!,
      divider: Color.lerp(a.divider, b.divider, t)!,
      googleBorder: Color.lerp(a.googleBorder, b.googleBorder, t)!,
      googleShadow: BoxShadow.lerpList(a.googleShadow, b.googleShadow, t)!,
      photoTop: Color.lerp(a.photoTop, b.photoTop, t)!,
      photoBottom: Color.lerp(a.photoBottom, b.photoBottom, t)!,
      photoShadow: BoxShadow.lerpList(a.photoShadow, b.photoShadow, t)!,
      splashGlow: Color.lerp(a.splashGlow, b.splashGlow, t)!,
      photoFade: Color.lerp(a.photoFade, b.photoFade, t)!,
      fieldFill: Color.lerp(a.fieldFill, b.fieldFill, t)!,
      fieldBorder: Color.lerp(a.fieldBorder, b.fieldBorder, t)!,
      primaryFill: Color.lerp(a.primaryFill, b.primaryFill, t)!,
      primaryShadow: BoxShadow.lerpList(a.primaryShadow, b.primaryShadow, t)!,
    );
  }
}

/// Accents and in-hero colours that are the same in light and dark.
abstract class TaskaraAccents {
  // ── Fixed accents (used inside art) ───────────────────────────────────────

  static const Color amber = Color(0xFFFFC247);
  static const Color paleAmber = Color(0xFFFFE2A3);
  static const Color tileAmber = Color(0xFFF59E0B);
  static const Color mint = Color(0xFF5BE3A0);
  static const Color green = Color(0xFF34C27A);
  static const Color coralHero = Color(0xFFFF918A);
  static const Color coralDot = Color(0xFFEF6A64);

  /// "Delete task" on the sheet that asks which tasks of a series to delete.
  static const Color sheetDeleteText = coralDot;

  /// Day count on a coral overdue bar.
  static const Color coralLabel = Color(0xFF2B1450);

  // ── Empty and caught-up art ───────────────────────────────────────────────

  /// Shadows and the ground ellipse under the empty-state cards.
  static const Color emptyShadow = Color(0xFF1B1D6E);

  /// Dashed task circles on the empty-state card.
  static const Color emptyDash = Color(0xFFC5C8F3);

  /// Placeholder lines on the empty-state card.
  static const Color emptyLine = Color(0xFFE4E6F9);

  /// The plus on the amber badge.
  static const Color emptyPlus = Color(0xFF3A2A00);

  /// Placeholder lines on the caught-up card.
  static const Color caughtUpLine = Color(0xFFDCDFF6);

  /// Shadow under the caught-up card.
  static const Color caughtUpShadow = Color(0xFF32389A);

  /// The tick on the mint disc of the Today hero.
  static const Color mintTick = Color(0xFF14532D);

  /// Label and plus of the white "Add a task" button, and today's number in
  /// the Calendar Month grid, in light and dark.
  static const Color heroButtonText = Color(0xFF4338CA);

  /// The line under the empty-state title.
  static const Color emptyHeroLine = Color.fromRGBO(255, 255, 255, 0.82);

  // ── Inside the hero ───────────────────────────────────────────────────────

  static const Color heroText = Color(0xFFFFFFFF);
  static const Color heroTextSecondary = Color.fromRGBO(255, 255, 255, 0.8);
  static const Color heroLine = Color.fromRGBO(255, 255, 255, 0.38);
  static const Color heroSoftFill = Color.fromRGBO(255, 255, 255, 0.16);
  /// The day letters under the Calendar Week hero's bars, and the weekdays
  /// above the Month grid.
  static const Color heroTextFaint = Color.fromRGBO(255, 255, 255, 0.7);

  // ── Calendar month grid ───────────────────────────────────────────────────
  // Today's solid white parts are [heroText].

  /// Behind the selected day's cell.
  static const Color monthSelectedFill = Color.fromRGBO(255, 255, 255, 0.14);

  /// A day number outside the month.
  static const Color monthOutsideDay = Color.fromRGBO(255, 255, 255, 0.42);

  /// A frosted task label and its text.
  static const Color monthLabelFill = Color.fromRGBO(255, 255, 255, 0.13);
  static const Color monthLabelText = Color.fromRGBO(255, 255, 255, 0.92);

  /// The text of a white label on today's cell.
  static const Color monthTodayLabelText = Color(0xFF3A3DC9);

  /// The text of an overdue task's label.
  static const Color monthOverdueLabelText = Color(0xFFFFB3AE);

  /// "+2 more".
  static const Color monthMoreText = Color.fromRGBO(255, 255, 255, 0.65);

  // ── Calendar empty states ─────────────────────────────────────────────────
  // The line under their title is [emptyHeroLine] and the art's plus is
  // [emptyPlus], on an [amber] badge.

  /// The ring round that badge. Unlike the dashboard's, the same in light and
  /// dark, as the calendar mockups have it.
  static const Color calendarEmptyBadgeRing = Color(0xFF5357EC);

  /// The soft disc round the empty day's sun.
  static const Color calendarEmptySunGlow = Color.fromRGBO(255, 194, 71, 0.22);

  /// Dashed outlines in the art.
  static const Color calendarEmptyDash = Color.fromRGBO(255, 255, 255, 0.55);

  /// The empty month's own outline.
  static const Color calendarEmptyOutline = Color.fromRGBO(255, 255, 255, 0.45);

  /// Inside the empty bars and the empty month.
  static const Color calendarEmptyFill = Color.fromRGBO(255, 255, 255, 0.10);

  /// The art's small dots, the brighter and the fainter.
  static const Color calendarEmptyDot = Color.fromRGBO(255, 255, 255, 0.5);
  static const Color calendarEmptyDotFaint = Color.fromRGBO(255, 255, 255, 0.4);

  /// Between an empty month's days and its art.
  static const Color calendarEmptyHairline =
      Color.fromRGBO(255, 255, 255, 0.22);

  // ── Logo (logo-mark.svg) ──────────────────────────────────────────────────

  /// The two cards behind the front one, back-most first.
  static const Color logoCardBack = Color(0xFFB9BCFF);
  static const Color logoCardMiddle = Color(0xFFD5D7FF);

  /// The front card, top to bottom.
  static const Color logoCardTop = Color(0xFFFFFFFF);
  static const Color logoCardBottom = Color(0xFFECEEFF);

  /// The ticked disc, top left to bottom right.
  static const Color logoDiscTop = Color(0xFFFFD877);
  static const Color logoDiscBottom = Color(0xFFFFB130);

  /// The tick and the title line; the faded circles and lines are this colour
  /// at lower opacity. The same in light and dark, as the mark is art.
  static const Color logoInk = Color(0xFF4F52E8);
  static const Color logoRing = Color.fromRGBO(79, 82, 232, 0.32);
  static const Color logoLine = Color.fromRGBO(79, 82, 232, 0.26);

  /// The soft shadow under each card.
  static const Color logoShadow = Color.fromRGBO(27, 28, 122, 0.28);

  // ── App tile ──────────────────────────────────────────────────────────────

  /// The tile gradient, top to bottom along the 160 degree line.
  static const Color logoTileTop = Color(0xFF6366F6);
  static const Color logoTileBottom = Color(0xFF4245D8);

  /// The soft highlight at the tile's top left.
  static const Color logoTileHighlight = Color.fromRGBO(160, 162, 255, 0.75);
  static const Color logoTileShadow = Color.fromRGBO(60, 63, 200, 0.38);

  /// The 1 px light edge along the tile's top.
  static const Color logoTileRim = Color.fromRGBO(255, 255, 255, 0.3);

  // ── Continue with Google ──────────────────────────────────────────────────

  /// The button is white with dark text in light and dark alike.
  static const Color googleButtonFill = Color(0xFFFFFFFF);
  static const Color googleButtonText = Color(0xFF14172B);

  /// Text and spinner on the indigo primary button, in light and dark.
  static const Color primaryButtonText = Color(0xFFFFFFFF);

  // ── Settings ──────────────────────────────────────────────────────────────

  /// The shadow under a switch's white knob, the same in light and dark as the
  /// settings mockups have it. Its blur is the CSS value (3).
  static const Color switchKnobShadow = Color.fromRGBO(20, 23, 43, 0.25);

  // ── Category colours ──────────────────────────────────────────────────────

  /// The colour a category made with each art takes, in the order of the art
  /// kinds. The first five are the default categories' colours.
  static const List<Color> categoryColours = [
    Color(0xFF4F52E8), // checklist
    Color(0xFF34C27A), // ring
    Color(0xFFF59E0B), // cards
    Color(0xFF14B8A6), // columns
    Color(0xFFA855F7), // grid
    Color(0xFF42A5F5), // book
    Color(0xFFF06292), // bag
    Color(0xFFFF7043), // trip
    Color(0xFFAB47BC), // people
    Color(0xFFEF5350), // heart
    Color(0xFFFFA726), // idea
    Color(0xFF26C6DA), // fitness
  ];
}

/// Redesign colours, gradients and surface recipes that change with the theme.
///
/// Read with `Theme.of(context).extension<TaskaraTokens>()!`.
@immutable
class TaskaraTokens extends ThemeExtension<TaskaraTokens> {
  const TaskaraTokens({
    required this.ink,
    required this.mut,
    required this.mut2,
    required this.ind,
    required this.indt,
    required this.amb,
    required this.red,
    required this.green,
    required this.btn,
    required this.btnline,
    required this.thumb,
    required this.thumbSolid,
    required this.chipind,
    required this.navoff,
    required this.heroTop,
    required this.heroBottom,
    required this.heroShadow,
    required this.heroBadge,
    required this.emptyBadgeRing,
    required this.pageTop,
    required this.pageBottom,
    required this.pageGlows,
    required this.frostCard,
    required this.frostAuth,
    required this.tileShadow,
    required this.tline,
    required this.allDayTop,
    required this.allDayBottom,
    required this.durationColorShare,
    required this.sheetFillTop,
    required this.sheetFillBottom,
    required this.sheetTopLine,
    required this.sheetScrim,
    required this.sheetShadow,
    required this.sheetFade,
    required this.taskFormFillTop,
    required this.taskFormFillBottom,
    required this.sheetAction,
    required this.sheetChoiceFill,
    required this.auth,
  });

  /// CSS angle of the hero gradient, in degrees.
  static const double heroGradientAngle = 160;

  /// CSS angle of the Calendar's all-day band gradient, in degrees.
  static const double allDayGradientAngle = 120;

  // ── Colour table ──────────────────────────────────────────────────────────

  /// Primary text.
  final Color ink;

  /// Secondary text.
  final Color mut;

  /// Row meta lines and captions.
  final Color mut2;

  /// Floating action button.
  final Color ind;

  /// Links, active nav and the light primary button fill.
  final Color indt;

  /// Pending (complete-circle colour).
  final Color amb;

  /// Overdue (complete-circle colour only).
  final Color red;

  /// Done.
  final Color green;

  /// Icon buttons.
  final Color btn;

  /// Hairlines and button borders.
  final Color btnline;

  /// Row tiles.
  final Color thumb;

  /// The opaque form of [thumb]: the active segment of the Calendar's view
  /// switch.
  final Color thumbSolid;

  /// Active nav pill.
  final Color chipind;

  /// Inactive nav.
  final Color navoff;

  // ── Hero ──────────────────────────────────────────────────────────────────

  final Color heroTop;
  final Color heroBottom;
  final List<BoxShadow> heroShadow;

  /// Disc behind the Needs attention badge mark.
  final Color heroBadge;

  /// Ring round the amber plus badge on the empty-state card.
  final Color emptyBadgeRing;

  // ── Page background ───────────────────────────────────────────────────────

  final Color pageTop;
  final Color pageBottom;

  /// Listed top layer first, as in CSS: paint the last one first.
  final List<TaskaraGlow> pageGlows;

  // ── Surfaces ──────────────────────────────────────────────────────────────

  /// Section cards and bottom nav.
  final TaskaraFrost frostCard;

  /// The slightly more opaque variant used on auth screens.
  final TaskaraFrost frostAuth;

  final List<BoxShadow> tileShadow;

  // ── Calendar ──────────────────────────────────────────────────────────────

  /// The dashed part of the day timeline's connecting line.
  final Color tline;

  /// The all-day band's gradient, start and end.
  final Color allDayTop;
  final Color allDayBottom;

  /// How much of the category colour a tall tile's duration label takes; the
  /// rest is white.
  final double durationColorShare;

  // ── Sheet ─────────────────────────────────────────────────────────────────

  /// A tall sheet's fill, top to bottom. It has no backdrop blur.
  final Color sheetFillTop;
  final Color sheetFillBottom;

  /// A short sheet's fill: the same two colours with nothing showing through.
  Color get sheetSolidFillTop => sheetFillTop.withValues(alpha: 1);
  Color get sheetSolidFillBottom => sheetFillBottom.withValues(alpha: 1);

  /// The light line along the sheet's top edge.
  final Color sheetTopLine;

  /// Over the screen behind the sheet.
  final Color sheetScrim;

  /// The shadow the sheet casts upwards. Its blur is the CSS value.
  final List<BoxShadow> sheetShadow;

  /// What the content fades into behind the sheet's pinned actions; the fade
  /// starts from this colour at zero alpha.
  final Color sheetFade;

  /// The add-task sheet's fill, which lets less through than [sheetFillTop].
  final Color taskFormFillTop;
  final Color taskFormFillBottom;

  /// The fill of the sheet's indigo action button. Its shadow is
  /// [TaskaraAuth.primaryShadow].
  final Color sheetAction;

  /// The flat fill of the short sheet that asks which tasks of a series to
  /// delete.
  final Color sheetChoiceFill;

  // ── Auth screens ──────────────────────────────────────────────────────────

  final TaskaraAuth auth;

  // ── Light ─────────────────────────────────────────────────────────────────

  static const TaskaraTokens light = TaskaraTokens(
    ink: Color(0xFF14172B),
    mut: Color(0xFF626883),
    mut2: Color(0xFF8D93AA),
    ind: Color(0xFF4338CA),
    indt: Color(0xFF4F52E8),
    amb: Color(0xFFB45309),
    red: Color(0xFFDC2626),
    green: Color(0xFF15803D),
    btn: Color(0xFFFFFFFF),
    btnline: Color.fromRGBO(20, 23, 43, 0.06),
    thumb: Color(0xFFFFFFFF),
    thumbSolid: Color(0xFFFFFFFF),
    chipind: Color.fromRGBO(79, 82, 232, 0.13),
    navoff: Color(0xFF626883),
    heroTop: Color(0xFF5C5FF4),
    heroBottom: Color(0xFF4A4DE2),
    heroShadow: [
      BoxShadow(
        color: Color.fromRGBO(74, 77, 226, 0.28),
        offset: Offset(0, 14),
        blurRadius: 34,
      ),
    ],
    heroBadge: Color(0xFF4A4DE2),
    emptyBadgeRing: Color(0xFF5357EC),
    pageTop: Color(0xFFEEF0F9),
    pageBottom: Color(0xFFE2E5F4),
    pageGlows: [
      TaskaraGlow(
        color: Color.fromRGBO(255, 255, 255, 0.95),
        center: FractionalOffset(0.12, 0.04),
        radius: 0.42,
      ),
      TaskaraGlow(
        color: Color.fromRGBO(190, 196, 240, 0.55),
        center: FractionalOffset(1.00, 0.48),
        radius: 0.46,
      ),
      TaskaraGlow(
        color: Color.fromRGBO(140, 160, 255, 0.50),
        center: FractionalOffset(0.06, 0.60),
        radius: 0.42,
      ),
      TaskaraGlow(
        color: Color.fromRGBO(190, 160, 255, 0.45),
        center: FractionalOffset(0.98, 0.80),
        radius: 0.42,
      ),
    ],
    frostCard: TaskaraFrost(
      fillTop: Color.fromRGBO(255, 255, 255, 0.58),
      fillBottom: Color.fromRGBO(255, 255, 255, 0.30),
      border: Color.fromRGBO(255, 255, 255, 0.5),
      shadow: [
        BoxShadow(
          color: Color.fromRGBO(80, 90, 170, 0.13),
          offset: Offset(0, 12),
          blurRadius: 32,
        ),
      ],
      highlight: Color.fromRGBO(255, 255, 255, 0.8),
      blur: 20,
    ),
    frostAuth: TaskaraFrost(
      fillTop: Color.fromRGBO(255, 255, 255, 0.72),
      fillBottom: Color.fromRGBO(255, 255, 255, 0.45),
      border: Color.fromRGBO(255, 255, 255, 0.7),
      shadow: [
        BoxShadow(
          color: Color.fromRGBO(80, 90, 170, 0.13),
          offset: Offset(0, 12),
          blurRadius: 32,
        ),
      ],
      highlight: Color.fromRGBO(255, 255, 255, 0.8),
      blur: 20,
    ),
    tileShadow: [
      BoxShadow(
        color: Color.fromRGBO(50, 60, 140, 0.10),
        offset: Offset(0, 2),
        blurRadius: 8,
      ),
    ],
    tline: Color.fromRGBO(20, 23, 43, 0.12),
    allDayTop: Color.fromRGBO(79, 82, 232, 0.13),
    allDayBottom: Color.fromRGBO(79, 82, 232, 0.04),
    durationColorShare: 1,
    sheetFillTop: Color.fromRGBO(250, 250, 255, 0.93),
    sheetFillBottom: Color.fromRGBO(240, 242, 252, 0.90),
    sheetTopLine: Color.fromRGBO(255, 255, 255, 0.9),
    sheetScrim: Color.fromRGBO(20, 23, 43, 0.34),
    sheetShadow: [
      BoxShadow(
        color: Color.fromRGBO(20, 23, 43, 0.22),
        offset: Offset(0, -14),
        blurRadius: 40,
      ),
    ],
    sheetFade: Color.fromRGBO(240, 242, 252, 0.96),
    taskFormFillTop: Color.fromRGBO(250, 250, 255, 0.95),
    taskFormFillBottom: Color.fromRGBO(240, 242, 252, 0.93),
    sheetAction: Color(0xFF4F52E8),
    sheetChoiceFill: Color(0xFFF4F5FD),
    auth: TaskaraAuth(
      muted: Color(0xFF626883),
      caption: Color(0xFF8D93AA),
      divider: Color.fromRGBO(20, 23, 43, 0.12),
      googleBorder: Color.fromRGBO(20, 23, 43, 0.06),
      googleShadow: [
        BoxShadow(
          color: Color.fromRGBO(60, 70, 150, 0.18),
          offset: Offset(0, 8),
          blurRadius: 22,
        ),
      ],
      photoTop: Color(0xFF6366F6),
      photoBottom: Color(0xFF4A4DE2),
      photoShadow: [
        BoxShadow(
          color: Color.fromRGBO(74, 77, 226, 0.30),
          offset: Offset(0, 18),
          blurRadius: 40,
        ),
      ],
      splashGlow: Color.fromRGBO(99, 102, 246, 0.28),
      photoFade: Color.fromRGBO(74, 77, 226, 0.95),
      fieldFill: Color.fromRGBO(255, 255, 255, 0.8),
      fieldBorder: Color.fromRGBO(20, 23, 43, 0.08),
      primaryFill: Color(0xFF4F52E8),
      primaryShadow: [
        BoxShadow(
          color: Color.fromRGBO(74, 77, 226, 0.35),
          offset: Offset(0, 10),
          blurRadius: 24,
        ),
      ],
    ),
  );

  // ── Dark ──────────────────────────────────────────────────────────────────

  static const TaskaraTokens dark = TaskaraTokens(
    ink: Color(0xFFF4F5FB),
    mut: Color(0xFFA3A9C4),
    mut2: Color(0xFF7F87A6),
    ind: Color(0xFF4F46E5),
    indt: Color(0xFFA5B4FC),
    amb: Color(0xFFFBBF24),
    red: Color(0xFFF87171),
    green: Color(0xFF4ADE80),
    btn: Color.fromRGBO(255, 255, 255, 0.08),
    btnline: Color.fromRGBO(255, 255, 255, 0.10),
    thumb: Color.fromRGBO(255, 255, 255, 0.08),
    thumbSolid: Color(0xFF262B4D),
    chipind: Color.fromRGBO(165, 180, 252, 0.18),
    navoff: Color(0xFF9BA2BF),
    heroTop: Color(0xFF3C3FB9),
    heroBottom: Color(0xFF2E3199),
    heroShadow: [
      BoxShadow(
        color: Color.fromRGBO(10, 12, 60, 0.5),
        offset: Offset(0, 14),
        blurRadius: 34,
      ),
    ],
    heroBadge: Color(0xFF3C3FB9),
    emptyBadgeRing: Color(0xFF3538AA),
    pageTop: Color(0xFF0E1124),
    pageBottom: Color(0xFF151933),
    pageGlows: [
      TaskaraGlow(
        color: Color.fromRGBO(110, 120, 255, 0.22),
        center: FractionalOffset(0.12, 0.04),
        radius: 0.45,
      ),
      TaskaraGlow(
        color: Color.fromRGBO(80, 70, 200, 0.22),
        center: FractionalOffset(1.00, 0.50),
        radius: 0.48,
      ),
      TaskaraGlow(
        color: Color.fromRGBO(90, 100, 245, 0.38),
        center: FractionalOffset(0.06, 0.60),
        radius: 0.42,
      ),
      TaskaraGlow(
        color: Color.fromRGBO(140, 80, 230, 0.30),
        center: FractionalOffset(0.98, 0.80),
        radius: 0.42,
      ),
    ],
    frostCard: TaskaraFrost(
      fillTop: Color.fromRGBO(255, 255, 255, 0.11),
      fillBottom: Color.fromRGBO(255, 255, 255, 0.04),
      border: Color.fromRGBO(255, 255, 255, 0.09),
      shadow: [
        BoxShadow(
          color: Color.fromRGBO(0, 0, 0, 0.4),
          offset: Offset(0, 12),
          blurRadius: 32,
        ),
      ],
      highlight: Color.fromRGBO(255, 255, 255, 0.14),
      blur: 20,
    ),
    frostAuth: TaskaraFrost(
      fillTop: Color.fromRGBO(255, 255, 255, 0.09),
      fillBottom: Color.fromRGBO(255, 255, 255, 0.04),
      border: Color.fromRGBO(255, 255, 255, 0.12),
      shadow: [
        BoxShadow(
          color: Color.fromRGBO(0, 0, 0, 0.3),
          offset: Offset(0, 12),
          blurRadius: 32,
        ),
      ],
      highlight: Color.fromRGBO(255, 255, 255, 0.08),
      blur: 20,
    ),
    tileShadow: [],
    tline: Color.fromRGBO(255, 255, 255, 0.14),
    allDayTop: Color.fromRGBO(165, 180, 252, 0.20),
    allDayBottom: Color.fromRGBO(165, 180, 252, 0.06),
    durationColorShare: 0.55,
    sheetFillTop: Color.fromRGBO(32, 36, 74, 0.94),
    sheetFillBottom: Color.fromRGBO(22, 26, 54, 0.94),
    sheetTopLine: Color.fromRGBO(255, 255, 255, 0.14),
    sheetScrim: Color.fromRGBO(6, 8, 20, 0.58),
    sheetShadow: [
      BoxShadow(
        color: Color.fromRGBO(20, 23, 43, 0.22),
        offset: Offset(0, -14),
        blurRadius: 40,
      ),
    ],
    sheetFade: Color.fromRGBO(22, 26, 54, 0.96),
    taskFormFillTop: Color.fromRGBO(32, 36, 74, 0.96),
    taskFormFillBottom: Color.fromRGBO(22, 26, 54, 0.96),
    sheetAction: Color(0xFF4F46E5),
    sheetChoiceFill: Color(0xFF1B1F42),
    auth: TaskaraAuth(
      muted: Color(0xFFAEB4D0),
      caption: Color(0xFF8188A8),
      divider: Color.fromRGBO(255, 255, 255, 0.16),
      googleBorder: Color.fromRGBO(255, 255, 255, 0),
      googleShadow: [
        BoxShadow(
          color: Color.fromRGBO(0, 0, 0, 0.35),
          offset: Offset(0, 8),
          blurRadius: 22,
        ),
      ],
      photoTop: Color(0xFF3C3FB9),
      photoBottom: Color(0xFF2E3199),
      photoShadow: [
        BoxShadow(
          color: Color.fromRGBO(10, 12, 60, 0.5),
          offset: Offset(0, 18),
          blurRadius: 40,
        ),
      ],
      splashGlow: Color.fromRGBO(99, 102, 246, 0.34),
      photoFade: Color.fromRGBO(46, 49, 153, 0.95),
      fieldFill: Color.fromRGBO(255, 255, 255, 0.07),
      fieldBorder: Color.fromRGBO(255, 255, 255, 0.14),
      primaryFill: Color(0xFF5C5FF4),
      primaryShadow: [
        BoxShadow(
          color: Color.fromRGBO(74, 77, 226, 0.35),
          offset: Offset(0, 10),
          blurRadius: 24,
        ),
      ],
    ),
  );

  @override
  TaskaraTokens copyWith({
    Color? ink,
    Color? mut,
    Color? mut2,
    Color? ind,
    Color? indt,
    Color? amb,
    Color? red,
    Color? green,
    Color? btn,
    Color? btnline,
    Color? thumb,
    Color? thumbSolid,
    Color? chipind,
    Color? navoff,
    Color? heroTop,
    Color? heroBottom,
    List<BoxShadow>? heroShadow,
    Color? heroBadge,
    Color? emptyBadgeRing,
    Color? pageTop,
    Color? pageBottom,
    List<TaskaraGlow>? pageGlows,
    TaskaraFrost? frostCard,
    TaskaraFrost? frostAuth,
    List<BoxShadow>? tileShadow,
    Color? tline,
    Color? allDayTop,
    Color? allDayBottom,
    double? durationColorShare,
    Color? sheetFillTop,
    Color? sheetFillBottom,
    Color? sheetTopLine,
    Color? sheetScrim,
    List<BoxShadow>? sheetShadow,
    Color? sheetFade,
    Color? taskFormFillTop,
    Color? taskFormFillBottom,
    Color? sheetAction,
    Color? sheetChoiceFill,
    TaskaraAuth? auth,
  }) {
    return TaskaraTokens(
      ink: ink ?? this.ink,
      mut: mut ?? this.mut,
      mut2: mut2 ?? this.mut2,
      ind: ind ?? this.ind,
      indt: indt ?? this.indt,
      amb: amb ?? this.amb,
      red: red ?? this.red,
      green: green ?? this.green,
      btn: btn ?? this.btn,
      btnline: btnline ?? this.btnline,
      thumb: thumb ?? this.thumb,
      thumbSolid: thumbSolid ?? this.thumbSolid,
      chipind: chipind ?? this.chipind,
      navoff: navoff ?? this.navoff,
      heroTop: heroTop ?? this.heroTop,
      heroBottom: heroBottom ?? this.heroBottom,
      heroShadow: heroShadow ?? this.heroShadow,
      heroBadge: heroBadge ?? this.heroBadge,
      emptyBadgeRing: emptyBadgeRing ?? this.emptyBadgeRing,
      pageTop: pageTop ?? this.pageTop,
      pageBottom: pageBottom ?? this.pageBottom,
      pageGlows: pageGlows ?? this.pageGlows,
      frostCard: frostCard ?? this.frostCard,
      frostAuth: frostAuth ?? this.frostAuth,
      tileShadow: tileShadow ?? this.tileShadow,
      tline: tline ?? this.tline,
      allDayTop: allDayTop ?? this.allDayTop,
      allDayBottom: allDayBottom ?? this.allDayBottom,
      durationColorShare: durationColorShare ?? this.durationColorShare,
      sheetFillTop: sheetFillTop ?? this.sheetFillTop,
      sheetFillBottom: sheetFillBottom ?? this.sheetFillBottom,
      sheetTopLine: sheetTopLine ?? this.sheetTopLine,
      sheetScrim: sheetScrim ?? this.sheetScrim,
      sheetShadow: sheetShadow ?? this.sheetShadow,
      sheetFade: sheetFade ?? this.sheetFade,
      taskFormFillTop: taskFormFillTop ?? this.taskFormFillTop,
      taskFormFillBottom: taskFormFillBottom ?? this.taskFormFillBottom,
      sheetAction: sheetAction ?? this.sheetAction,
      sheetChoiceFill: sheetChoiceFill ?? this.sheetChoiceFill,
      auth: auth ?? this.auth,
    );
  }

  @override
  TaskaraTokens lerp(covariant TaskaraTokens? other, double t) {
    if (other == null) return this;
    return TaskaraTokens(
      ink: Color.lerp(ink, other.ink, t)!,
      mut: Color.lerp(mut, other.mut, t)!,
      mut2: Color.lerp(mut2, other.mut2, t)!,
      ind: Color.lerp(ind, other.ind, t)!,
      indt: Color.lerp(indt, other.indt, t)!,
      amb: Color.lerp(amb, other.amb, t)!,
      red: Color.lerp(red, other.red, t)!,
      green: Color.lerp(green, other.green, t)!,
      btn: Color.lerp(btn, other.btn, t)!,
      btnline: Color.lerp(btnline, other.btnline, t)!,
      thumb: Color.lerp(thumb, other.thumb, t)!,
      thumbSolid: Color.lerp(thumbSolid, other.thumbSolid, t)!,
      chipind: Color.lerp(chipind, other.chipind, t)!,
      navoff: Color.lerp(navoff, other.navoff, t)!,
      heroTop: Color.lerp(heroTop, other.heroTop, t)!,
      heroBottom: Color.lerp(heroBottom, other.heroBottom, t)!,
      heroShadow: BoxShadow.lerpList(heroShadow, other.heroShadow, t)!,
      heroBadge: Color.lerp(heroBadge, other.heroBadge, t)!,
      emptyBadgeRing: Color.lerp(emptyBadgeRing, other.emptyBadgeRing, t)!,
      pageTop: Color.lerp(pageTop, other.pageTop, t)!,
      pageBottom: Color.lerp(pageBottom, other.pageBottom, t)!,
      pageGlows: [
        for (var i = 0; i < pageGlows.length; i++)
          TaskaraGlow.lerp(pageGlows[i], other.pageGlows[i], t),
      ],
      frostCard: TaskaraFrost.lerp(frostCard, other.frostCard, t),
      frostAuth: TaskaraFrost.lerp(frostAuth, other.frostAuth, t),
      tileShadow: BoxShadow.lerpList(tileShadow, other.tileShadow, t)!,
      tline: Color.lerp(tline, other.tline, t)!,
      allDayTop: Color.lerp(allDayTop, other.allDayTop, t)!,
      allDayBottom: Color.lerp(allDayBottom, other.allDayBottom, t)!,
      durationColorShare:
          lerpDouble(durationColorShare, other.durationColorShare, t)!,
      sheetFillTop: Color.lerp(sheetFillTop, other.sheetFillTop, t)!,
      sheetFillBottom: Color.lerp(sheetFillBottom, other.sheetFillBottom, t)!,
      sheetTopLine: Color.lerp(sheetTopLine, other.sheetTopLine, t)!,
      sheetScrim: Color.lerp(sheetScrim, other.sheetScrim, t)!,
      sheetShadow: BoxShadow.lerpList(sheetShadow, other.sheetShadow, t)!,
      sheetFade: Color.lerp(sheetFade, other.sheetFade, t)!,
      taskFormFillTop: Color.lerp(taskFormFillTop, other.taskFormFillTop, t)!,
      taskFormFillBottom: Color.lerp(taskFormFillBottom, other.taskFormFillBottom, t)!,
      sheetAction: Color.lerp(sheetAction, other.sheetAction, t)!,
      sheetChoiceFill: Color.lerp(sheetChoiceFill, other.sheetChoiceFill, t)!,
      auth: TaskaraAuth.lerp(auth, other.auth, t),
    );
  }
}
