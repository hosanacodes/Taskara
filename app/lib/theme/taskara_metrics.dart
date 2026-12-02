import 'package:flutter/widgets.dart';

/// Redesign shape and spacing, in logical pixels on a 390 x 844 frame.
abstract class TaskaraMetrics {
  // ── Margins and gaps ──────────────────────────────────────────────────────

  /// Screen side margin for cards.
  static const double screenMarginCard = 16;

  /// Screen side margin for the header.
  static const double screenMarginHeader = 20;

  /// Screen side margin for auth text and buttons.
  static const double screenMarginAuth = 24;

  static const double cardGap = 12;
  static const double heroTopGap = 14;

  // ── Radii ─────────────────────────────────────────────────────────────────

  static const double radiusHero = 28;
  static const double radiusSectionCard = 26;
  static const double radiusNavBar = 26;
  static const double radiusLoginPhotoCard = 32;
  static const double radiusAuthPhotoBand = 28;
  static const double radiusPrimaryButton = 18;
  static const double radiusFab = 18;
  static const double radiusInput = 16;
  static const double radiusRowTile = 16;
  static const double radiusHeaderIconButton = 14;
  static const double radiusNavPill = 14;

  // Round buttons: half their size.
  static const double radiusCompleteCircle = completeCircleSize / 2;
  static const double radiusCardArrowButton = cardArrowButtonSize / 2;

  // ── Sizes ─────────────────────────────────────────────────────────────────

  static const double headerIconButtonSize = 42;
  static const double rowTileSize = 52;
  static const double completeCircleSize = 32;
  static const double completeCircleBorderWidth = 2;

  /// The border uses the circle's own colour at this opacity.
  static const double completeCircleBorderOpacity = 0.5;

  static const double completeCircleTickSize = 14;

  static const double cardArrowButtonSize = 34;
  static const double fabSize = 56;
  static const double navBarHeight = 70;

  /// Distance of the nav bar from the left, right and bottom edges.
  static const double navBarInset = 14;

  static const double navPillWidth = 46;
  static const double navPillHeight = 28;
  static const double inputHeight = 54;
  static const double primaryButtonHeight = 56;
  static const double emailSecondaryButtonHeight = 54;
  static const double buttonBorderWidth = 1;

  // ── Text scale ────────────────────────────────────────────────────────────

  /// The redesigned screens follow the font size setting between these two.
  /// Not mockup values.
  static const double minTextScale = 0.9;
  static const double maxTextScale = 1.2;

  // ── Dashboard header ──────────────────────────────────────────────────────

  /// Measured from the top of the screen, behind the status bar.
  static const double headerTopPadding = 42;

  /// Least space between the status bar and a header. Not a mockup value.
  static const double statusBarHeaderGap = 12;

  /// The strip behind the status bar fades out over this much. Not a mockup
  /// value.
  static const double statusBarStripFade = 8;

  /// Back arrow, as on the email sign-in mockup.
  static const double backIconSize = 20;

  static const double headerButtonGap = 10;
  static const double greetingDateGap = 2;
  static const double headerIconSize = 21;

  /// 22 top padding, 222 stage, 8 gap, 7 page dots and 14 bottom padding.
  static const double heroHeight = 273;

  // ── Hero carousel ─────────────────────────────────────────────────────────

  static const double heroPaddingTop = 22;
  static const double heroPaddingBottom = 14;
  static const double heroStageHeight = 222;

  static const double heroItemWidth = 320;
  static const EdgeInsets heroItemPadding = EdgeInsets.symmetric(
    horizontal: 10,
    vertical: 6,
  );

  /// From one item's left edge to the next (340 - 19 on a 358 wide hero).
  static const double heroItemSpacing = 321;

  /// A neighbour sits this much lower than the centre item.
  static const double heroNeighbourDrop = 22;

  /// A neighbour's tilt in degrees: positive on the right, negative on the left.
  static const double heroNeighbourTilt = 7;

  static const double heroNeighbourOpacity = 0.6;

  static const double heroArtWidth = 300;
  static const double heroArtHeight = 127;

  /// Between the art and the title row.
  static const double heroArtTitleGap = 14;

  /// Extra side inset of the title row.
  static const double heroTitleRowInset = 6;

  static const double heroTitleSubtitleGap = 2;

  /// Between the stage and the page dots.
  static const double heroDotsGap = 8;

  static const double heroDotSize = 7;
  static const double heroDotSpacing = 6;

  /// Inactive dots use the hero text colour at this opacity.
  static const double heroDotInactiveOpacity = 0.45;

  /// Arrow chip on the right of the title row; its fill is the hero text
  /// colour at [heroArrowChipFillOpacity].
  static const double heroArrowChipSize = 28;
  static const double heroArrowChipFillOpacity = 0.2;
  static const double heroArrowIconSize = 14;
  static const double heroArrowIconStroke = 2.4;

  /// Today's progress ring on the right of the title row; its track is the
  /// hero text colour at [heroRingTrackOpacity].
  static const double heroRingSize = 30;
  static const double heroRingRadius = 11;
  static const double heroRingStroke = 4;
  static const double heroRingTrackOpacity = 0.3;

  // ── Section card ──────────────────────────────────────────────────────────

  static const EdgeInsets sectionCardPadding = EdgeInsets.fromLTRB(
    16,
    16,
    16,
    6,
  );

  /// Extra side inset of the title row inside a section card.
  static const double sectionTitleInset = 2;

  static const double cardArrowIconSize = 17;

  /// Hairline between two rows.
  static const double sectionDividerHeight = 1;

  /// Measured from the left edge of the rows.
  static const double sectionDividerInset = 58;

  // ── Task row ──────────────────────────────────────────────────────────────

  static const double taskRowVerticalPadding = 10;

  /// Between the tile, the text and the trailing control.
  static const double taskRowGap = 12;

  /// Between the title and the meta lines.
  static const double taskRowLineGap = 1;

  // ── Empty state ───────────────────────────────────────────────────────────

  /// The indigo block that replaces the hero carousel.
  static const EdgeInsets emptyHeroPadding = EdgeInsets.fromLTRB(24, 20, 24, 20);

  static const double emptyArtWidth = 260;
  static const double emptyArtHeight = 130;

  /// Between the art and the title.
  static const double emptyArtTitleGap = 12;

  /// Between the title and the line under it.
  static const double emptyTitleLineGap = 5;

  /// The line under the title wraps at this width.
  static const double emptyLineMaxWidth = 250;

  /// Between the line and the button.
  static const double emptyLineButtonGap = 14;

  static const double emptyButtonHeight = 44;
  static const double emptyButtonRadius = 23;
  static const EdgeInsets emptyButtonPadding = EdgeInsets.fromLTRB(16, 0, 22, 0);

  /// Between the plus and the label.
  static const double emptyButtonIconGap = 8;
  static const double emptyButtonIconSize = 18;

  static const List<BoxShadow> emptyButtonShadow = [
    BoxShadow(
      color: Color.fromRGBO(27, 29, 110, 0.28),
      offset: Offset(0, 8),
      blurRadius: 18,
    ),
  ];

  /// The "What Taskara does for you" card.
  static const EdgeInsets featureCardPadding = EdgeInsets.fromLTRB(
    16,
    16,
    16,
    8,
  );

  /// Between the card title and the first row.
  static const double featureTitleBottom = 2;

  static const double featureRowVerticalPadding = 9;

  /// Between a row's title and its line.
  static const double featureRowLineGap = 2;

  /// Measured from the left edge of the rows.
  static const double featureDividerInset = 64;

  // ── Caught-up state ───────────────────────────────────────────────────────

  static const EdgeInsets caughtUpCardPadding = EdgeInsets.fromLTRB(
    10,
    8,
    16,
    8,
  );

  static const double caughtUpArtWidth = 104;
  static const double caughtUpArtHeight = 84;

  /// Between the art and the text.
  static const double caughtUpArtTextGap = 8;

  /// Between the title and the line under it.
  static const double caughtUpTitleLineGap = 3;

  // ── Bottom nav ────────────────────────────────────────────────────────────

  /// Between the bar's border and the space shared out round the items.
  static const double navBarSidePadding = 6;

  static const double navItemWidth = 76;
  static const double navIconSize = 22;

  /// Between the icon pill and the label.
  static const double navPillLabelGap = 3;

  // ── Floating action button ────────────────────────────────────────────────

  static const double fabRight = 22;
  static const double fabBottom = 100;
  static const double fabIconSize = 26;

  /// Same in light and dark.
  static const List<BoxShadow> fabShadow = [
    BoxShadow(
      color: Color.fromRGBO(67, 56, 202, 0.38),
      offset: Offset(0, 10),
      blurRadius: 24,
    ),
  ];

  // ── Clearance under the floating nav ──────────────────────────────────────

  /// Bottom space a screen inside the main shell leaves clear so nothing sits
  /// behind the floating nav bar: the bar, its inset, the system inset and a
  /// card gap.
  static double navClearance(BuildContext context) =>
      navBarHeight +
      navBarInset +
      MediaQuery.viewPaddingOf(context).bottom +
      cardGap;

  /// Bottom space for screens that also show the add button: up to the top of
  /// the button, plus a card gap.
  static double fabClearance(BuildContext context) =>
      fabBottom +
      fabSize +
      MediaQuery.viewPaddingOf(context).bottom +
      cardGap;
}
