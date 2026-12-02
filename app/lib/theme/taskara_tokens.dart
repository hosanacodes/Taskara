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

  /// Label and plus of the white "Add a task" button, in light and dark.
  static const Color heroButtonText = Color(0xFF4338CA);

  /// The line under the empty-state title.
  static const Color emptyHeroLine = Color.fromRGBO(255, 255, 255, 0.82);

  // ── Inside the hero ───────────────────────────────────────────────────────

  static const Color heroText = Color(0xFFFFFFFF);
  static const Color heroTextSecondary = Color.fromRGBO(255, 255, 255, 0.8);
  static const Color heroLine = Color.fromRGBO(255, 255, 255, 0.38);
  static const Color heroSoftFill = Color.fromRGBO(255, 255, 255, 0.16);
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
  });

  /// CSS angle of the hero gradient, in degrees.
  static const double heroGradientAngle = 160;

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
    );
  }
}
