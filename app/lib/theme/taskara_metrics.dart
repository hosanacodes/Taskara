import 'dart:math' as math;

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

  // ── Calendar header ───────────────────────────────────────────────────────
  // Its top space and side margin are the dashboard header's.

  static const double calendarHeaderHeight = 42;

  /// Between the header and the view under it.
  static const double calendarHeaderBottomGap = 16;

  /// Where a calendar view's content starts, from the top of its page. The page
  /// starts level with the header and lies under it, so that nothing cuts the
  /// shadow a hero casts upwards.
  static const double calendarViewTop =
      calendarHeaderHeight + calendarHeaderBottomGap;

  /// Between the month title and its chevron.
  static const double calendarTitleChevronGap = 4;

  static const double calendarChevronSize = 18;
  static const double calendarChevronStroke = 2.4;

  /// Least space between the title and the view switch. Not a mockup value.
  static const double calendarTitleSwitchGap = 8;

  static const double calendarSwitchRadius = 14;

  /// Inside the switch's border, round its segments.
  static const double calendarSwitchPadding = 3;

  /// The switch has no backdrop blur of its own in the mockup, unlike the nav.
  static const double calendarSwitchBlurSigma = 0;

  static const double calendarSegmentHeight = 30;
  static const double calendarSegmentSidePadding = 10;
  static const double calendarSegmentRadius = 11;

  // ── Calendar week strip ───────────────────────────────────────────────────

  static const double calendarStripDayWidth = 44;

  /// Between the weekday, the number's circle and the dots.
  static const double calendarStripGap = 5;

  static const double calendarDayCircleSize = 38;
  static const double calendarDotSize = 5;
  static const double calendarDotGap = 3;
  static const int calendarMaxDots = 4;

  /// Under the selected day's circle, in light and dark. The blur is the CSS
  /// value.
  static const List<BoxShadow> calendarDayShadow = [
    BoxShadow(
      color: Color.fromRGBO(67, 56, 202, 0.32),
      offset: Offset(0, 6),
      blurRadius: 14,
    ),
  ];

  /// A swipe on the strip moves a week once it has gone this far, or this
  /// fast. Not mockup values.
  static const double calendarSwipeDistance = 40;
  static const double calendarSwipeVelocity = 300;

  // ── Calendar day sheet ────────────────────────────────────────────────────

  /// Between the strip and the sheet.
  static const double calendarSheetTop = 16;

  /// Inside the sheet's border. The space below the last row is
  /// [fabClearance].
  static const EdgeInsets calendarSheetPadding = EdgeInsets.fromLTRB(
    12,
    14,
    16,
    0,
  );

  /// The sheet has no backdrop blur of its own in the mockup.
  static const double calendarSheetBlurSigma = 0;

  // ── All-day band ──────────────────────────────────────────────────────────

  /// Extra left inset of the band.
  static const double calendarAllDayInset = 4;

  static const EdgeInsets calendarAllDayPadding = EdgeInsets.fromLTRB(
    9,
    9,
    10,
    9,
  );

  static const double calendarAllDayRadius = 20;
  static const double calendarAllDayBorderWidth = 1;

  /// Between the sun tile, the text and the circle.
  static const double calendarAllDayGap = 12;

  /// Between two all-day rows. Not a mockup value: it draws only one.
  static const double calendarAllDayRowGap = 9;

  static const double calendarSunTileSize = 46;
  static const double calendarSunTileRadius = 15;
  static const double calendarSunArtWidth = 34;
  static const double calendarSunArtHeight = 26;

  /// Between the band and the timed rows.
  static const double calendarAllDayBottomGap = 14;

  // ── Day timeline ──────────────────────────────────────────────────────────
  // Its tiles are row tiles: [rowTileSize] wide with [radiusRowTile].

  static const double calendarTimeColumnWidth = 38;

  /// Between the time, the tile, the text and the circle.
  static const double calendarRowGap = 10;

  /// Between two rows.
  static const double calendarRowSpacing = 14;

  /// Extra left inset of the text.
  static const double calendarTextInset = 2;

  /// The coloured top edge of a tile.
  static const double calendarTileEdge = 3;

  /// The box under the edge that the art is centred in, and the art's size.
  static const double calendarArtBoxHeight = 46;
  static const double calendarArtWidth = 34;
  static const double calendarArtHeight = 30;

  /// The time labels sit this far inside the top and bottom of their tile.
  static const double calendarTimeLabelInset = 2;

  /// The connecting line, which runs behind the middle of the tiles from this
  /// far inside the first row to this far inside the last.
  static const double calendarLineWidth = 2;
  static const double calendarLineEndInset = 10;
  static const double calendarLineOpacity = 0.55;

  /// The dashes of the line after now, as the browser draws a 2 px dashed
  /// border.
  static const double calendarDashLength = 4;
  static const double calendarDashGap = 2;

  /// A task this long or longer shows its time range. Only the Month day
  /// card uses this now.
  static const int calendarTallMinutes = 45;

  /// A tall tile's height: the base plus so much a minute, within the limits.
  static const double calendarTallBase = 56;
  static const double calendarTallPerMinute = 0.62;
  static const double calendarTallMin = 84;
  static const double calendarTallMax = 148;

  /// The duration box inside a tall tile: from the tile's sides and bottom,
  /// and from the bottom of the coloured edge to its top.
  static const double calendarDurationSideInset = 5;
  static const double calendarDurationBottomInset = 6;
  static const double calendarDurationTop = 50;
  static const double calendarDurationRadius = 11;
  static const double calendarDurationFillOpacity = 0.14;

  /// In an event's tile, inside its border: the box at the top that the art is
  /// centred in, and what is under the length in a tall one.
  static const double calendarEventArtBoxHeight = 48;
  static const double calendarEventDurationBottom = 9;

  /// The repeat mark after a time line: its size, the space before it, and how
  /// far it hangs below the text's baseline.
  static const double calendarRepeatSize = 13;
  static const double calendarRepeatGap = 5;
  static const double calendarRepeatDrop = 2;
  static const double calendarRepeatStroke = 2.2;

  /// The strike through a done title, as a multiple of Figtree's own
  /// strike-through thickness (0.05 em): 1.5 px at the title's 16 px.
  static const double calendarStrikeThickness = 1.875;

  static const double calendarNowDotSize = 12;
  static const double calendarNowRingWidth = 4;
  static const double calendarNowLineHeight = 2;

  /// The circle of a repeat that has no task yet. Not a mockup value.
  static const double calendarProjectedOpacity = 0.4;

  // ── Calendar week: hero ───────────────────────────────────────────────────

  static const EdgeInsets calendarWeekHeroPadding = EdgeInsets.fromLTRB(
    20,
    16,
    18,
    14,
  );

  /// Above the week's total, and above the line under it.
  static const double calendarWeekHeroLineGap = 2;

  /// Least space between the hero's text and its chart. Not a mockup value.
  static const double calendarWeekHeroGap = 12;

  /// Under the hero, in light and dark alike. The blur is the CSS value.
  static const List<BoxShadow> calendarWeekHeroShadow = [
    BoxShadow(
      color: Color.fromRGBO(74, 77, 226, 0.28),
      offset: Offset(0, 14),
      blurRadius: 34,
    ),
  ];

  static const double calendarChartWidth = 176;
  static const double calendarChartHeight = 96;

  /// Monday's left edge, and from one bar's left edge to the next.
  static const double calendarChartFirstBar = 8;
  static const double calendarChartBarSpacing = 24;
  static const double calendarChartBarWidth = 14;
  static const double calendarChartBarRadius = 5;

  /// Where the bars stand.
  static const double calendarChartBarBottom = 74;

  /// A bar's height: the base and so much a task. A day without tasks has a
  /// stub as high as the base.
  static const double calendarChartBarBase = 6;
  static const double calendarChartBarPerTask = 9;

  /// With more tasks than this on a day, every bar is scaled so the tallest is
  /// as high as a day with this many.
  static const int calendarChartFullTasks = 7;

  /// The dashed line under the bars.
  static const double calendarChartBaseY = 76.5;
  static const double calendarChartBaseInset = 2;
  static const double calendarChartBaseStroke = 1.5;
  static const double calendarChartBaseDash = 2;
  static const double calendarChartBaseSpace = 5;

  /// The baseline of the day letters.
  static const double calendarChartLetterBaseline = 92;

  // ── Calendar week: rows ───────────────────────────────────────────────────

  /// Between the hero and the sheet.
  static const double calendarWeekSheetTop = 12;

  /// Inside the sheet's border. The space below the last row is
  /// [fabClearance].
  static const EdgeInsets calendarWeekSheetPadding = EdgeInsets.fromLTRB(
    8,
    8,
    8,
    0,
  );

  static const double calendarWeekRowSpacing = 2;

  /// Inside a row's border.
  static const EdgeInsets calendarWeekRowPadding = EdgeInsets.fromLTRB(
    6,
    8,
    8,
    8,
  );

  static const double calendarWeekRowRadius = 20;

  /// Every row has it; only today's shows it.
  static const double calendarWeekRowBorderWidth = 1;

  /// Between the left column and the chips.
  static const double calendarWeekColumnGap = 8;

  /// The left column at rest, and once the rows have scrolled sideways.
  static const double calendarWeekColumnWidth = 40;
  static const double calendarWeekColumnNarrowWidth = 28;

  /// Between the weekday and the date's circle.
  static const double calendarWeekColumnLineGap = 1;

  static const double calendarWeekCircleSize = 32;
  static const double calendarWeekCircleSmallSize = 26;

  /// The date's font size inside the small circle.
  static const double calendarWeekSmallNumberSize = 13;

  /// The sideways scroll over which the column narrows.
  static const double calendarWeekCollapseExtent = 60;

  /// How far the chips fade out under the column, once scrolled, and at the
  /// right edge.
  static const double calendarWeekFadeLeft = 18;
  static const double calendarWeekFadeRight = 28;

  /// The line under a row, from inside the row's border.
  static const double calendarWeekDividerLeft = 56;
  static const double calendarWeekDividerNarrowLeft = 44;
  static const double calendarWeekDividerRight = 8;
  static const double calendarWeekDividerHeight = 1;

  static const double calendarChipHeight = 46;
  static const double calendarChipMinWidth = 118;

  /// A longer title is cut off, so a whole chip always fits on the screen. Not
  /// a mockup value.
  static const double calendarChipMaxWidth = 220;

  static const double calendarChipRadius = 14;
  static const EdgeInsets calendarChipPadding = EdgeInsets.fromLTRB(
    10,
    0,
    14,
    0,
  );

  /// Between a chip's art and its text, and between two chips.
  static const double calendarChipArtGap = 8;
  static const double calendarChipSpacing = 8;

  /// The box the task art is shrunk into.
  static const double calendarChipArtWidth = 24;
  static const double calendarChipArtHeight = 21;

  static const double calendarChipLineGap = 1;

  /// The strike through a done chip's title, as a multiple of Figtree's own
  /// thickness (0.05 em): 1.5 px at the title's 13 px.
  static const double calendarChipStrikeThickness = 2.3077;

  // ── Calendar month: grid ──────────────────────────────────────────────────
  // Its hero has [radiusHero] and the Week hero's shadow.

  /// Between the header and the grid, closer than in the other two views.
  static const double calendarMonthHeaderGap = 14;

  static const EdgeInsets calendarMonthHeroPadding = EdgeInsets.fromLTRB(
    8,
    14,
    8,
    8,
  );

  /// Under the weekdays.
  static const double calendarMonthWeekdayGap = 6;

  static const double calendarMonthCellHeight = 76;

  /// Between two cells, across and down.
  static const double calendarMonthCellSpacing = 2;

  static const EdgeInsets calendarMonthCellPadding = EdgeInsets.fromLTRB(
    1,
    3,
    1,
    3,
  );

  static const double calendarMonthCellRadius = 11;

  /// Between the number and the labels in a cell.
  static const double calendarMonthCellGap = 2;

  static const double calendarMonthNumberSize = 24;

  static const int calendarMonthMaxLabels = 2;
  static const double calendarMonthLabelHeight = 14;
  static const double calendarMonthLabelRadius = 5;

  /// Before a label's text, and before "+2 more".
  static const double calendarMonthLabelInset = 3;

  static const double calendarMonthMoreHeight = 10;

  /// The white line round an event's label, and how strong it is on any cell
  /// but today's.
  static const double calendarMonthEventLine = 1;
  static const double calendarMonthEventLineOpacity = 0.45;

  /// A done task's label.
  static const double calendarMonthDoneOpacity = 0.55;

  /// The cells after the month's last day.
  static const double calendarMonthNextOpacity = 0.9;

  // ── Calendar month: day card ──────────────────────────────────────────────
  // It is [cardGap] under the grid.

  /// Inside the card's border, with rows and without. The mockup's card runs
  /// off the screen, so the space at its foot is not a mockup value.
  static const EdgeInsets calendarMonthCardPadding = EdgeInsets.fromLTRB(
    16,
    12,
    16,
    6,
  );
  static const double calendarMonthCardEmptyBottom = 12;

  /// Between the heading and the first row.
  static const double calendarMonthListTop = 2;

  static const double calendarMonthRowPadding = 8;
  static const double calendarMonthTileSize = 40;
  static const double calendarMonthTileRadius = 13;

  /// The box in a tile that the task art is shrunk into, and by how much.
  static const double calendarMonthArtBoxWidth = 26;
  static const double calendarMonthArtBoxHeight = 23;
  static const double calendarMonthArtScale = 0.76;

  /// The hairline above a row, from the row's left edge.
  static const double calendarMonthDividerInset = 52;

  /// The strike through a done title, as a multiple of Figtree's own thickness
  /// (0.05 em): 1.5 px at the title's 15 px.
  static const double calendarMonthStrikeThickness = 2;

  // ── Calendar empty states ─────────────────────────────────────────────────
  // The indigo block has [radiusHero] and the Week hero's shadow. Its title and
  // line are [emptyTitleLineGap] apart, and its button is the empty state's.

  /// Between the week strip and an empty day's block.
  static const double calendarEmptyDayTop = 20;

  static const EdgeInsets calendarEmptyDayPadding = EdgeInsets.fromLTRB(
    24,
    34,
    24,
    34,
  );

  static const EdgeInsets calendarEmptyWeekPadding = EdgeInsets.fromLTRB(
    24,
    40,
    24,
    40,
  );

  /// The art of an empty day and of an empty week.
  static const double calendarEmptyArtWidth = 250;
  static const double calendarEmptyArtHeight = 140;

  /// Between that art and the title.
  static const double calendarEmptyArtTitleGap = 16;

  /// The line under the title wraps at this width.
  static const double calendarEmptyLineMaxWidth = 260;

  /// Between the line and the button.
  static const double calendarEmptyButtonGap = 16;

  /// A day's cell in an empty month, which has no labels to hold.
  static const double calendarEmptyMonthCellHeight = 44;

  /// Round the hairline between an empty month's days and its art.
  static const EdgeInsets calendarEmptyHairlineMargin = EdgeInsets.fromLTRB(
    12,
    10,
    12,
    0,
  );
  static const double calendarEmptyHairlineHeight = 1;

  /// Under the hairline, inside its margins.
  static const EdgeInsets calendarEmptyMonthPadding = EdgeInsets.fromLTRB(
    8,
    22,
    8,
    22,
  );

  static const double calendarEmptyMonthArtWidth = 170;
  static const double calendarEmptyMonthArtHeight = 112;
  static const double calendarEmptyMonthArtTitleGap = 14;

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

  /// The strike drawn through a completed title, as a multiple of the font's
  /// own strike-through thickness.
  static const double taskRowStrikeThickness = 1.6;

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

  // ── Logo and app tile ─────────────────────────────────────────────────────
  // The tile is drawn at this reference size and scaled to the size asked for.

  static const double logoTileReferenceSize = 112;
  static const double logoTileRadius = 32;
  static const double logoTilePadding = 15;
  static const double logoTileShadowOffsetY = 18;

  /// The CSS blur value.
  static const double logoTileShadowBlur = 37;

  /// The soft highlight's centre, as a fraction of the tile, and where it has
  /// faded out, as a fraction of its distance to the farthest corner.
  static const FractionalOffset logoTileHighlightCenter =
      FractionalOffset(0.28, 0.14);
  static const double logoTileHighlightStop = 0.55;

  /// The 1 px light edge along the top is not scaled.
  static const double logoTileRimHeight = 1;

  // ── Splash ────────────────────────────────────────────────────────────────

  static const double splashTileSize = 112;
  static const double splashWordmarkGap = 28;

  /// Kept clear at the bottom, so the centred tile and wordmark sit this much
  /// higher than the middle.
  static const double splashBottomSpace = 40;

  static const double splashGlowSize = 420;

  /// The glow's centre sits this far above the middle of the screen.
  static const double splashGlowRise = 30;

  /// The glow has faded out at this fraction of its distance to the farthest
  /// corner.
  static const double splashGlowStop = 0.65;

  // ── Welcome screen ────────────────────────────────────────────────────────

  static const double welcomePhotoHeight = 392;

  /// The photo shrinks to this on a short screen before the page scrolls. Not
  /// a mockup value.
  static const double welcomePhotoMinHeight = 300;

  /// The photo's position in its card: 50% across, 45% down.
  static const Alignment welcomePhotoAlignment = Alignment(0, -0.1);

  static const double welcomeTitleTop = 30;
  static const double welcomeLineGap = 8;
  static const double welcomeButtonsTop = 26;

  /// Between a button's icon and its label.
  static const double authButtonIconGap = 12;
  static const double authButtonIconSize = 20;

  /// Above and below the "or" row.
  static const double authDividerMargin = 18;

  /// Between the hairlines and the "or".
  static const double authDividerGap = 12;
  static const double authDividerThickness = 1;

  /// From the email button to the guest link's text.
  static const double authLinkGap = 18;

  /// Extra room round the guest link's text that takes a tap. Not a mockup
  /// value; the text itself stays where the mockup puts it.
  static const double authLinkTapPadding = 10;

  static const double authTermsSideInset = 32;
  static const double authTermsBottom = 28;

  /// Least space between the last control and the terms line when the page is
  /// short. Not a mockup value.
  static const double authTermsMinGap = 12;

  /// The spinner that replaces the Google mark while signing in. Not mockup
  /// values.
  static const double authSpinnerSize = 20;
  static const double authSpinnerStroke = 2.4;

  /// The back arrow over a photo: its stroke in the 24 unit view box, and the
  /// square that takes its taps.
  static const double photoButtonIconStroke = 2.2;
  static const double photoBackTapSize = 44;

  /// From the photo's top left corner to the tap area's. It keeps the arrow
  /// where the mockup's 42 button, 14 in, has it.
  static const double photoBackTapInset =
      14 + (42 - backIconSize) / 2 - (photoBackTapSize - backIconSize) / 2;

  // ── Email sign-in and create account ──────────────────────────────────────

  static const double photoBandHeight = 168;

  /// The square photo in the band: this high, its top this far above the
  /// band's, so the band shows the top of the phone and the skyline.
  static const double photoBandImageHeight = 358;
  static const double photoBandImageTop = -34;

  /// The indigo fade along the band's bottom edge.
  static const double photoBandFadeHeight = 70;

  static const double formTitleTop = 22;
  static const double formTitleLineGap = 6;

  /// Above the form card.
  static const double formCardTop = 16;
  static const EdgeInsets formCardPadding = EdgeInsets.fromLTRB(18, 4, 18, 18);

  /// Above each field's label, and between the label and its box.
  static const double fieldTop = 14;
  static const double fieldLabelGap = 8;

  /// Inside a field's box: at its sides, and between its parts.
  static const double fieldSidePadding = 16;
  static const double fieldIconGap = 12;
  static const double fieldIconSize = 20;

  /// Tap area of the show and hide button, round its icon. Not a mockup value.
  static const double fieldEyeTapSize = 40;

  /// Between a field and the message under it. Not a mockup value.
  static const double fieldErrorGap = 6;

  /// Above "Forgot password?".
  static const double forgotTop = 12;

  /// Above the primary button: under "Forgot password?", or under a field.
  static const double primaryAfterLinkTop = 18;
  static const double primaryAfterFieldTop = 20;

  /// Above the switch line under the form card.
  static const double switchLinkTop = 20;

  /// The "or" and Google button pinned to the bottom.
  static const double footerBottom = 34;
  static const double footerDividerGap = 16;

  /// Least space between the switch line and the pinned block when the page is
  /// short. Not a mockup value.
  static const double footerMinGap = 16;

  /// Space above the first thing on an auth screen: the mockup's, or more
  /// under a tall status bar.
  static double authTopSpace(BuildContext context) {
    return math.max(
      screenMarginCard,
      MediaQuery.paddingOf(context).top + statusBarHeaderGap,
    );
  }

  // ── Motion ────────────────────────────────────────────────────────────────
  // The dashboard's timing table (ui-spec section 7), in milliseconds. Entrances
  // use cubic-bezier(0.2, 0.8, 0.2, 1). The tap-to-complete times are not in the
  // table; they are the agreed "about" values.

  /// Draw, rise and grow: gauge segments, ticks, loop line, columns, bars.
  static const int motionDrawMs = 770;
  static const int motionPopMs = 630; // pop and drop
  static const int motionFadeMs = 560;
  static const int motionUpMs = 700; // cards, button and card fan
  static const int motionRollMs = 910;
  static const int motionSweepMs = 840; // ring, wedge and clock hands
  static const int motionPulseMs = 2400;

  static const List<int> motionGaugeDelays = [0, 220, 440];
  static const int motionRollDelay = 140;
  static const int motionRingDelay = 210;
  static const List<int> motionBarDelays = [250, 430];
  static const List<int> motionBarLabelDelays = [750, 930];
  static const int motionColumnStep = 120;
  static const int motionBadgeDelay = 600;
  static const List<int> motionRayDelays = [750, 800, 850];
  static const int motionBadgeDotDelay = 800;
  static const int motionBadgeStemDelay = 900;
  static const int motionDayPopStep = 70;
  static const int motionTickDelay = 450;
  static const int motionTickStep = 150;
  static const int motionLoopDelay = 700;
  static const int motionArrowheadDelay = 1350;
  static const int motionTileStep = 140;
  static const List<int> motionCardDelays = [290, 430];
  static const int motionFanDelay = 140;
  static const int motionButtonDelay = 450;
  static const int motionEmptyBadgeDelay = 550;
  static const int motionMintTickDelay = 750;
  static const int motionCheckDelay = 500;
  static const int motionCheckStep = 180;

  /// A card tick starts this long after its circle.
  static const int motionCheckTickLag = 150;

  static const double motionCardRise = 18;
  static const double motionTileDrop = 10;
  static const double motionPopOvershoot = 1.12;
  static const double motionPulseScale = 1.08;
  static const double motionFanDegrees = 16;
  static const double motionHandsStartDegrees = -150;

  /// The empty-state dots: one loop each, alternating, started part-way in.
  static const List<int> motionDotMs = [3100, 3800, 4500, 5200];
  static const List<int> motionDotOffsetMs = [900, 1800, 2700, 3600];
  static const double motionDotDriftFrom = 3;
  static const double motionDotDriftTo = -5;
  static const double motionDotScaleFrom = 0.7;
  static const double motionDotScaleTo = 1.15;
  static const double motionDotOpacityFrom = 0.25;

  /// Tap to complete, in order: the circle fills with green, its tick draws and
  /// it bounces; a line strikes the title while the text dims; the row holds so
  /// the strike can be seen; then it fades and folds away.
  static const int motionCompleteCircleMs = 350;
  static const int motionCompleteStrikeMs = 250;
  static const int motionCompleteHoldMs = 300;
  static const int motionCompleteFoldMs = 300;
  static const int motionCompleteTotalMs = motionCompleteCircleMs +
      motionCompleteStrikeMs +
      motionCompleteHoldMs +
      motionCompleteFoldMs;

  /// The circle grows to this size at the top of its bounce, then settles at 1.
  static const double motionCompleteBounceScale = 1.18;

  /// The title and meta lines dim to this opacity while the strike draws.
  static const double motionCompleteDimOpacity = 0.55;

  /// The Week hero's bars (the motion-calendar-week mockups): each grows from
  /// the base line over [motionWeekBarMs], Monday first, each one
  /// [motionWeekBarStep] after the bar before it. A change of height takes the
  /// same time, every bar at once.
  static const int motionWeekBarMs = 630;
  static const int motionWeekBarStep = 50;

  /// How long the bars wait when the hero arrives through the card morph: until
  /// the new view's content begins to fade in.
  static int get motionWeekBarMorphDelayMs =>
      (calendarMorphDuration.inMilliseconds * calendarMorphEnterInterval.begin)
          .round();

  // ── Auth transitions ──────────────────────────────────────────────────────
  // Between welcome, email sign-in and create account. Back plays each one in
  // reverse. Not in the mockups.

  /// Welcome's photo card becomes the band of a form screen.
  static const Duration authMorphDuration = Duration(milliseconds: 420);

  /// Email sign-in and create account change places under a still band.
  static const Duration authSwitchDuration = Duration(milliseconds: 220);

  /// Either of the two, as a plain cross-fade, when the system's remove
  /// animations setting is on.
  static const Duration authReducedDuration = Duration(milliseconds: 120);

  /// The standard emphasised curve, the same one the dashboard enters with.
  static const Cubic authCurve = Cubic(0.2, 0.8, 0.2, 1);

  /// Shares of the morph: welcome's content leaves, the form's content arrives,
  /// and the band's fade and back button arrive.
  static const Interval authLeaveInterval = Interval(0, 0.4, curve: authCurve);
  static const Interval authEnterInterval = Interval(0.4, 1, curve: authCurve);
  static const Interval authBandChromeInterval = Interval(
    2 / 3,
    1,
    curve: authCurve,
  );

  /// How far welcome's content rises as it leaves, the form's as it arrives,
  /// and the new form's when the two forms change places.
  static const double authLeaveRise = 12;
  static const double authEnterRise = 16;
  static const double authSwitchRise = 8;

  /// The longest a transition waits for the keyboard to close.
  static const Duration authKeyboardWait = Duration(milliseconds: 600);

  // ── Calendar view change ──────────────────────────────────────────────────
  // Between Day, Week and Month: the indigo card moves from one view's card to
  // the next one's, with the auth morph's timing. Not in the mockups.

  static const Duration calendarMorphDuration = authMorphDuration;

  /// The card's place, size and shell, and the switch's pill.
  static const Cubic calendarMorphCurve = authCurve;

  /// Shares of the change: the old view's content leaves over the first 40%,
  /// and the new view's arrives over the last 50%.
  static const Interval calendarMorphLeaveInterval = authLeaveInterval;
  static const Interval calendarMorphEnterInterval = Interval(
    0.5,
    1,
    curve: authCurve,
  );

  // ── Bottom nav ────────────────────────────────────────────────────────────

  /// Between the bar's border and the space shared out round the items.
  static const double navBarSidePadding = 6;

  /// The nav's backdrop blur, a sigma of its own. The card recipe's 20 costs the
  /// GPU about 14 ms a frame on the test phone, which is nearly a whole frame;
  /// from 8 down the cost stops falling.
  static const double navBlurSigma = 8;

  /// The page colour laid under the nav's glass at this opacity, so content
  /// scrolled behind the bar shows through faintly.
  static const double navUnderlayOpacity = 0.6;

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

  // ── Sheet ─────────────────────────────────────────────────────────────────

  /// From the top of the screen to the sheet's top edge.
  static const double sheetTop = 78;

  static const double sheetRadius = 32;

  /// The light line along the sheet's top edge.
  static const double sheetTopLineWidth = 1;

  /// Between the sheet's sides and its content.
  static const double sheetSidePadding = 16;

  /// From the sheet's top line to where a sheet in keyboard mode cuts off the
  /// content that scrolls up, clear of the handle.
  static const double sheetScrollTop = 24;

  static const double sheetHandleWidth = 40;
  static const double sheetHandleHeight = 5;
  static const double sheetHandleRadius = 3;

  /// From the sheet's top line to the handle.
  static const double sheetHandleTop = 9;

  /// The handle is the caption colour at this opacity.
  static const double sheetHandleOpacity = 0.45;

  /// From the handle to the content.
  static const double sheetContentTop = 14;

  /// Round the pinned actions. The system's bottom inset is added below.
  static const EdgeInsets sheetBarPadding = EdgeInsets.fromLTRB(16, 22, 16, 24);

  /// How far down the pinned bar its fade reaches full strength.
  static const double sheetBarFadeStop = 0.38;

  /// Below the content of a sheet with no pinned bar. Not a mockup value.
  static const double sheetBottomPadding = 24;

  /// The sheet's way in and out, and back to rest after a pull that did not
  /// close it, in milliseconds. Not mockup values.
  static const int sheetOpenMs = 320;
  static const int sheetCloseMs = 240;
  static const int sheetSettleMs = 220;

  /// A pull released this far down, or this fast in logical pixels a second,
  /// closes the sheet. Not mockup values.
  static const double sheetCloseDistance = 120;
  static const double sheetCloseVelocity = 700;

  // ── Sheet pieces ──────────────────────────────────────────────────────────

  /// The art tile at the top of a sheet.
  static const double sheetTileSize = 64;
  static const double sheetTileRadius = 21;

  /// The category-coloured band along the tile's top.
  static const double sheetTileBand = 3;

  /// An event's tile has no band: its fill and border are the category's
  /// colour at these opacities.
  static const double sheetTileTintOpacity = 0.16;
  static const double sheetTileTintBorderOpacity = 0.26;

  /// The size the category art is scaled to inside the tile.
  static const double sheetArtWidth = 50;
  static const double sheetArtHeight = 44;

  /// A bare icon in a sheet's header, its stroke in the 24 unit view box, and
  /// the square that takes its taps. Not mockup values.
  static const double sheetIconSize = 22;
  static const double sheetIconStroke = 2;
  static const double sheetIconTapSize = 44;

  /// From the edge of a header icon's box to its strokes: 3 of the 24 units.
  static const double sheetIconInkInset = sheetIconSize * 3 / 24;

  /// A sub-task's circle.
  static const double subtaskCircleSize = 24;
  static const double subtaskCircleBorderWidth = 2;
  static const double subtaskTickSize = 13;
  static const double subtaskTickStroke = 3.4;

  /// A tag pill, inside its border: 32 high in all.
  static const double tagPillHeight = 30;
  static const double tagPillRadius = 15;
  static const double tagPillSidePadding = 12;

  /// An action button. The frosted look carries its border outside the 56, so
  /// it is 58 high.
  static const double sheetActionHeight = 56;
  static const double sheetActionRadius = 18;

  /// The frosted look has no backdrop blur of its own in the mockup.
  static const double sheetActionBlurSigma = 0;

  /// Between an action's icon and its label.
  static const double sheetActionIconGap = 8;

  /// The play and re-open icons, and the tick, with their strokes.
  static const double sheetActionIconSize = 18;
  static const double sheetActionIconStroke = 2;
  static const double sheetActionTickSize = 16;
  static const double sheetActionTickStroke = 3;

  /// The indigo pill: a plus before a label.
  static const double sheetPillHeight = 44;
  static const double sheetPillRadius = 22;
  static const EdgeInsets sheetPillPadding = EdgeInsets.fromLTRB(16, 0, 20, 0);
  static const double sheetPillIconGap = 7;
  static const double sheetPillIconSize = 16;
  static const double sheetPillIconStroke = 2.6;

  /// The same in light and dark.
  static const List<BoxShadow> sheetPillShadow = [
    BoxShadow(
      color: Color.fromRGBO(74, 77, 226, 0.28),
      offset: Offset(0, 8),
      blurRadius: 18,
    ),
  ];

  // ── Task detail sheet ─────────────────────────────────────────────────────

  /// Extra side inset of the header, the title and the tags.
  static const double detailInset = 4;

  /// How far the bin's tap area reaches past the content's right edge, so
  /// that its strokes end where the category name does.
  static const double detailHeaderBleed =
      (sheetIconTapSize - sheetIconSize) / 2 + sheetIconInkInset - detailInset;

  /// Above the title, and between it and the status line.
  static const double detailTitleTop = 14;
  static const double detailStatusTop = 5;

  static const int detailTitleMaxLines = 3;

  /// Least space between the status and the category name. Not a mockup value.
  static const double detailStatusGap = 12;

  /// Above each card, and above the tags.
  static const double detailCardGap = 10;
  static const double detailCardRadius = 24;
  static const double detailCardSidePadding = 18;

  /// Above and below each of the details card's two blocks.
  static const double detailBlockPadding = 14;

  /// The row that holds "When".
  static const double detailWhenLabelHeight = 22;

  /// Between "When" and the date.
  static const double detailWhenValueTop = 4;

  /// Between a small label and the value under it.
  static const double detailFactValueTop = 3;

  /// The hairlines in the details card, and the space right of an upright one.
  static const double detailHairline = 1;
  static const double detailColumnInset = 16;

  static const EdgeInsets detailNotesPadding = EdgeInsets.symmetric(
    horizontal: detailCardSidePadding,
    vertical: 14,
  );

  /// Between "Notes" and the text, as the mockup draws it: its 6, less the 2.5
  /// its heading row comes out short by in the browser.
  static const double detailNotesTextTop = 3.5;

  /// Below the content of an event's sheet, which has no pinned actions.
  static const double detailEventBottomPadding = 40;

  static const EdgeInsets detailSubtasksPadding = EdgeInsets.fromLTRB(
    detailCardSidePadding,
    13,
    detailCardSidePadding,
    4,
  );

  /// Between the card's heading and its first row.
  static const double detailSubtaskRowsTop = 4;

  /// Above and below a sub-task's row, and between its circle and its title.
  static const double detailSubtaskRowPadding = 7;
  static const double detailSubtaskGap = 12;

  /// A done sub-task's title, and the strike through it as a multiple of the
  /// font's own: 1.5 px at this size.
  static const double detailSubtaskDoneOpacity = 0.55;
  static const double detailSubtaskStrike = 2;

  /// The plus of the quiet "Add a sub-task" row, in the circle's column. Not
  /// mockup values.
  static const double detailAddIconSize = 16;
  static const double detailAddIconStroke = 2;

  /// The open circle before the field a new sub-task is typed in.
  static const double detailInputCircleOpacity = 0.5;

  /// The longest sub-task title the field takes.
  static const int detailSubtaskMaxLength = 120;

  /// Between the field and the keyboard, once the sheet has scrolled to show
  /// it. Not a mockup value.
  static const double detailInputKeyboardGap = 20;

  /// "Nothing else added yet" and what is under it, for a task with a title
  /// alone: round the block, under its first line, and above the pill. The
  /// mockup has 4 and 16 for the last two, but the browser draws the second
  /// line 1 higher in its box than Flutter does, so these follow the render.
  static const EdgeInsets detailBarePadding = EdgeInsets.fromLTRB(24, 26, 24, 0);
  static const double detailBareLineTop = 3;
  static const double detailBarePillTop = 17;

  /// "No sub-tasks yet" and what is under it, in the Sub-tasks card: round the
  /// block, under its first line, and above the pill. The mockup has 10 and
  /// 14, 2 and 14: the browser's rows of text are whole pixels high and come
  /// out half a pixel shorter each, so these follow the render.
  static const EdgeInsets detailNoSubtasksPadding = EdgeInsets.only(
    top: 9.5,
    bottom: 14.5,
  );
  static const double detailNoSubtasksLineTop = 1.5;
  static const double detailNoSubtasksPillTop = 13.5;

  /// Between two tags, and between two lines of them. The mockup has one line.
  static const double detailTagGap = 8;

  /// Between the two pinned actions, and their shares of the width.
  static const double detailActionGap = 10;
  static const double detailStartFlex = 1;
  static const double detailCompleteFlex = 1.25;

  /// A done task's tile and title, and the content of its details card.
  static const double detailDoneOpacity = 0.6;
  static const double detailDoneCardOpacity = 0.7;

  /// The strike through a done task's title, as a multiple of the font's own:
  /// 2 px at this size.
  static const double detailTitleStrike = 5 / 3;

  // ── Add task sheet ────────────────────────────────────────────────────────

  // What the sheet shares with the task detail sheet it takes from the
  // `detail` values above.

  /// Between the art tile and the category, between "Category" and its value,
  /// and between the value and its chevron.
  static const double taskFormHeaderGap = 12;
  static const double taskFormCategoryValueTop = 3;
  static const double taskFormCategoryChevronGap = 6;

  /// The down chevron after a value that can be changed.
  static const double taskFormChevronSize = 13;
  static const double taskFormChevronStroke = 2.6;

  /// How far the close X's tap area reaches past the content's right edge, so
  /// that its strokes end 20 in from the screen's, as the bin's do. Its
  /// strokes end 5 of its 24 units in from its box. Not a mockup value: the
  /// mockup draws the X in a square.
  static const double taskFormCloseBleed =
      (sheetIconTapSize - sheetIconSize) / 2 +
          sheetIconSize * 5 / 24 -
          detailInset;

  /// The opacities of the grey art shown before a category is chosen.
  static const double taskFormArtStrongOpacity = 0.2;
  static const double taskFormArtFaintOpacity = 0.12;

  /// Above the title; its cursor; and its hint, which starts past the cursor.
  static const double taskFormTitleTop = 16;
  static const double taskFormCursorWidth = 2;
  static const double taskFormCursorRadius = 1;
  static const double taskFormCursorHeightFactor = 1.05;
  static const double taskFormHintInset = 4;
  static const double taskFormHintOpacity = 0.75;

  /// Above the details card.
  static const double taskFormDetailsTop = 14;

  /// Above and below a cell of the details card, and right of a left cell's
  /// chevron.
  static const double taskFormCellPadding = 13;
  static const double taskFormCellEnd = 14;

  /// Under a card's 13 px heading. The mockup has 6 under "Notes" and 4 under
  /// "Sub-tasks"; a row of that text is 16 high here and 15 in the browser, so
  /// each gap is 1 short.
  static const double taskFormNotesTextTop = 5;

  static const EdgeInsets taskFormSubtasksPadding = EdgeInsets.fromLTRB(
    detailCardSidePadding,
    13,
    detailCardSidePadding,
    6,
  );
  static const double taskFormSubtaskRowsTop = 3;

  /// The plus in the "Add a sub-task" circle.
  static const double taskFormAddIconSize = 13;
  static const double taskFormAddIconStroke = 2.8;

  /// Above the tags; the height of a pill, border included; and the "+ Tag"
  /// pill's plus.
  static const double taskFormTagsTop = 12;
  static const double taskFormTagHeight = 30;
  static const double taskFormAddTagStart = 9;
  static const double taskFormAddTagGap = 5;
  static const double taskFormAddTagIconSize = 12;
  static const double taskFormAddTagIconStroke = 2.8;

  /// The longest tag name the field takes.
  static const int taskFormTagMaxLength = 24;

  /// When a sub-task or tag field is scrolled to again, after it opens: by
  /// then a picker that was open has closed. Not a mockup value.
  static const int taskFormEntryRevealMs = 300;

  /// Where the fade behind the button reaches the sheet's fade colour, and
  /// where it turns solid.
  static const double taskFormBarFadeStop = 0.3;
  static const double taskFormBarSolidStop = 0.6;

  /// "Add task" with no title yet.
  static const double taskFormDisabledOpacity = 0.4;

  // ── Add task pickers ──────────────────────────────────────────────────────

  /// How long a picker takes to open or close, and the sheet to scroll it into
  /// view.
  static const int taskPickerRevealMs = 200;

  /// The rounding of the press feedback on a cell of the details card.
  static const double taskPickerCellInkRadius = 12;

  /// Round a picker, under the hairline that tops it.
  static const EdgeInsets taskPickerPadding = EdgeInsets.fromLTRB(0, 14, 0, 16);

  /// Between two pills, and between two lines of them.
  static const double taskPickerPillGap = 8;

  /// The date shortcuts.
  static const double taskPickerShortcutHeight = 32;
  static const double taskPickerShortcutSidePadding = 13;

  /// The month and its arrows. The mockup has a line of text 16 under the
  /// shortcuts and 10 above the weekdays; the row is made taller than that
  /// line, round the same centre, so that the arrows can be pressed.
  static const double taskPickerMonthRowTop = 6;
  static const double taskPickerMonthRowHeight = 38;

  /// In from the picker's sides: the month and the right arrow.
  static const double taskPickerMonthInset = 4;

  static const double taskPickerArrowSize = 16;
  static const double taskPickerArrowStroke = 2.4;

  /// Between the two arrows; half of it either side of one can be pressed.
  static const double taskPickerArrowGap = 14;

  /// Above the weeks, and between them. The mockup gives the first week a
  /// margin too, which CSS folds into the one above it.
  static const double taskPickerGridTop = 4;
  static const double taskPickerWeekTop = 2;

  static const double taskPickerDaySize = 34;
  static const double taskPickerTodayRing = 1.5;
  static const double taskPickerOtherMonthOpacity = 0.45;

  /// Under the chosen day, in light and dark alike. The blur is the CSS value.
  static const List<BoxShadow> taskPickerDayShadow = [
    BoxShadow(
      color: Color.fromRGBO(74, 77, 226, 0.30),
      offset: Offset(0, 6),
      blurRadius: 14,
    ),
  ];

  /// The duration and priority pills.
  static const double taskPickerChoiceHeight = 38;
  static const double taskPickerDurationSidePadding = 12;
  static const double taskPickerPrioritySidePadding = 15;

  /// The least room between two duration pills, which are spread over the row.
  static const double taskPickerDurationMinGap = 4;

  /// The reminder pills, three to a row and as wide as their column, and the
  /// line under them.
  static const double taskPickerReminderSidePadding = 14;
  static const double taskPickerNoteTop = 12;

  /// Under the chosen pill, in light and dark alike.
  static const List<BoxShadow> taskPickerChoiceShadow = [
    BoxShadow(
      color: Color.fromRGBO(74, 77, 226, 0.28),
      offset: Offset(0, 6),
      blurRadius: 14,
    ),
  ];

  /// The two time wheels: between each and the dash, under their headings, and
  /// the height of a row, three of which show.
  static const double taskPickerWheelGap = 14;
  static const double taskPickerWheelLabelBottom = 6;
  static const double taskPickerWheelRow = 38;
  static const double taskPickerWheelRadius = 14;
  static const double taskPickerWheelFaintOpacity = 0.6;

  /// A wheel this much wider than it is tall reads as flat, as drawn.
  static const double taskPickerWheelDiameterRatio = 100;
  static const double taskPickerWheelPerspective = 0.0001;

  /// "No time" and the duration, and the room left under them. The mockup has a
  /// 15 high line 12 under the wheels and 16 above the picker's end; the row is
  /// made taller than that line, round the same centre, so that "No time" can
  /// be pressed.
  static const double taskPickerFooterHeight = 39;
  static const double taskPickerTimeBottom = 4;

  // ── Add task repeat picker ────────────────────────────────────────────────

  /// Round the picker, under its hairline. The lines at its foot have room of
  /// their own below their text, so less is left under them.
  static const EdgeInsets taskRepeatPadding = EdgeInsets.fromLTRB(0, 14, 0, 6);

  /// Added under what ends in pills or the month grid instead, which gives the
  /// other pickers' 16. Not a mockup value.
  static const double taskRepeatBottomRoom = 10;

  /// The frequency pills, and the two monthly ones. Their height is the other
  /// pickers' [taskPickerChoiceHeight]. The mockup has 13 and 14: a label here
  /// is rounded up to a whole width, which adds up along a row, so these follow
  /// the render.
  static const double taskRepeatPillSidePadding = 12.75;
  static const double taskRepeatMonthlySidePadding = 13.75;

  /// Above the weekdays or the monthly pills, and above the "Every" line.
  static const double taskRepeatChoiceTop = 14;
  static const double taskRepeatLinesTop = 8;

  /// A weekday's circle.
  static const double taskRepeatWeekdaySize = 36;

  /// The "Every", "Ends" and "Times" lines.
  static const double taskRepeatLineHeight = 44;

  /// A minus or plus button, and the room between it and the value.
  static const double taskRepeatStepSize = 30;
  static const double taskRepeatStepRadius = 10;
  static const double taskRepeatStepIconSize = 14;
  static const double taskRepeatStepIconStroke = 2.6;
  static const double taskRepeatStepGap = 12;

  /// Between the "Ends" value and its chevron.
  static const double taskRepeatChevronGap = 6;

  // ── Add task category picker ──────────────────────────────────────────────

  /// Above the card of category tiles that opens under the header, and round
  /// the tiles inside it.
  static const double taskFormCategoryCardTop = 14;
  static const EdgeInsets taskFormCategoryCardPadding =
      EdgeInsets.fromLTRB(14, 14, 14, 12);

  /// A tile, the ring round the chosen one, and the room over its name.
  static const double taskFormCategoryTileSize = 48;
  static const double taskFormCategoryTileRadius = 16;
  static const double taskFormCategoryRingWidth = 2;
  static const double taskFormCategoryNameTop = 6;

  /// Between the tiles of a row that scrolls. Up to five categories and "New"
  /// are spread across the card instead, which at the mockup's width gives the
  /// same.
  static const double taskFormCategoryTileGap = 8;

  /// How far a name may reach past each side of its tile before it is cut. Not
  /// a mockup value: it keeps neighbouring names apart.
  static const double taskFormCategoryNameOverhang = 3;

  /// The plus on the "New" tile.
  static const double taskFormCategoryPlusSize = 18;
  static const double taskFormCategoryPlusStroke = 2.6;

  // ── New category sheet ────────────────────────────────────────────────────

  // The title's inset, the cards' radius and the gap between them, the tiles
  // and the dimmed button are the add-task sheet's.

  /// Round the content: 22 under the handle, the sheet's sides, and under the
  /// button.
  static const EdgeInsets newCategoryPadding =
      EdgeInsets.fromLTRB(sheetSidePadding, 22, sheetSidePadding, 24);

  /// Above the name card; inside it; and between "Name" and its field.
  static const double newCategoryNameCardTop = 16;
  static const EdgeInsets newCategoryNameCardPadding =
      EdgeInsets.fromLTRB(18, 12, 18, 13);
  static const double newCategoryFieldTop = 4;
  static const int newCategoryNameMaxLength = 20;

  /// Inside the icon card; above its grid; and the grid's shape.
  static const EdgeInsets newCategoryIconCardPadding =
      EdgeInsets.fromLTRB(12, 12, 12, 16);
  static const double newCategoryGridTop = 10;
  static const int newCategoryGridColumns = 6;
  static const double newCategoryGridRowGap = 12;

  /// Above the button, and between it and a message shown over it.
  static const double newCategoryButtonTop = 18;
  static const double newCategoryMessageGap = 8;

  // ── Delete confirmation ───────────────────────────────────────────────────

  /// Round the confirmation, under the handle. The system's bottom inset is
  /// added below. The add-task sheet's discard question is laid out the same.
  static const EdgeInsets deleteSheetPadding = EdgeInsets.fromLTRB(24, 22, 24, 26);

  /// Under the title, under the body, and between the two actions.
  static const double deleteSheetBodyTop = 8;
  static const double deleteSheetActionsTop = 22;
  static const double deleteSheetActionGap = 6;

  /// The "Delete task" row.
  static const double deleteSheetRowHeight = 52;

  // ── Delete a repeating task ───────────────────────────────────────────────

  // Its "Delete task" row is [deleteSheetRowHeight] high, with no gap above.

  /// Round the content, under the handle. The system's bottom inset is added
  /// below. The title and the line under it sit [detailInset] further in.
  static const EdgeInsets deleteChoicePadding =
      EdgeInsets.fromLTRB(sheetSidePadding, 22, sheetSidePadding, 20);

  /// Under the title, above the card of choices, and above "Keep task".
  static const double deleteChoiceBodyTop = 6;
  static const double deleteChoiceCardTop = 16;
  static const double deleteChoiceActionsTop = 18;

  /// Above the first choice and under the last, inside the card's border.
  static const double sheetChoiceCardEnds = 2;

  /// Round a choice. The hairline between two is as far in at its sides.
  static const EdgeInsets sheetChoicePadding =
      EdgeInsets.symmetric(horizontal: detailCardSidePadding, vertical: 13);

  /// Between a choice's text and its circle.
  static const double sheetChoiceGap = 14;

  /// Under a choice's title. The mockup has 2; its second line is 15 high in
  /// the browser and 16 here, so this is 1 short.
  static const double sheetChoiceLineTop = 1;

  /// The card has no backdrop blur of its own in the mockup.
  static const double sheetChoiceBlurSigma = 0;

  /// A choice's circle: the white middle of the chosen one, and the ring of
  /// the other.
  static const double sheetRadioSize = 22;
  static const double sheetRadioDotSize = 8;
  static const double sheetRadioRingWidth = 2;
  static const double sheetRadioRingOpacity = 0.7;

  // ── Search ────────────────────────────────────────────────────────────────
  // From the Search mockups. A tile's art sits in a row tile: [rowTileSize]
  // with [radiusRowTile].

  static const double searchFieldHeight = 52;
  static const double searchFieldRadius = 18;
  static const double searchFieldSidePadding = 14;

  /// Between the field's magnifier, its text and its clear button.
  static const double searchFieldGap = 10;

  static const double searchIconSize = 20;
  static const double searchClearSize = 24;
  static const double searchClearIconSize = 12;

  /// Round a section label: above it, at its sides, and down to its tiles.
  static const EdgeInsets searchLabelPadding =
      EdgeInsets.fromLTRB(6, 16, 6, 10);

  /// Between two tiles, across and down.
  static const double searchGridGap = 10;

  static const double searchTileRadius = 22;

  /// Inside a tile's border.
  static const EdgeInsets searchTilePadding =
      EdgeInsets.fromLTRB(6, 14, 6, 13);

  /// Above a tile's name, and above its count.
  static const double searchTileNameTop = 10;
  static const double searchTileCountTop = 1;

  /// The open tile's chip in the field. Its ends are round, and its cross is
  /// [searchClearIconSize].
  static const double searchChipHeight = 32;
  static const EdgeInsets searchChipPadding =
      EdgeInsets.only(left: 12, right: 8);
  static const double searchChipGap = 6;

  /// Not in the mockup: a long name is cut off here, so words can still be
  /// typed beside the chip.
  static const double searchChipMaxWidth = 200;

  /// The sliders beside "Filter and sort".
  static const double searchFilterIconSize = 16;
  static const double searchFilterIconGap = 6;

  /// Inside the results card's border; the card's corners are
  /// [radiusSectionCard].
  static const EdgeInsets searchResultsPadding =
      EdgeInsets.symmetric(horizontal: 16, vertical: 4);

  /// Nothing found: the art well under the field, then three lines.
  static const double searchEmptyTop = 96;
  static const double searchEmptySidePadding = 24;
  static const double searchEmptyArtSize = 112;
  static const double searchEmptyArtRadius = 34;
  static const double searchEmptyIconSize = 64;
  static const double searchEmptyTitleTop = 24;
  static const double searchEmptyTitleSpacing = -0.2; // -0.01em
  static const double searchEmptyLineTop = 6;
  static const double searchEmptyLineHeight = 1.4;
  static const double searchEmptyLinkTop = 20;

  /// How far "Clear search" takes taps above and below its words.
  static const double searchEmptyLinkReach = 12;

  /// The filter and sort sheet: its fill in dark, which no token holds, and
  /// the space round its content, from under the handle down.
  static const Color searchFilterDarkFill = Color(0xFF1C2046);
  static const EdgeInsets searchFilterPadding =
      EdgeInsets.fromLTRB(20, 16, 20, 26);
  static const double searchFilterTitleSpacing = -0.2; // -0.01em

  /// How far "Clear all" takes taps above, below and left of its words.
  static const double searchFilterClearReach = 12;

  /// Above each group, under its label, and between two pills.
  static const double searchFilterGroupTop = 18;
  static const double searchFilterLabelGap = 9;
  static const double searchFilterPillGap = 8;

  /// A pill's ends are round.
  static const double searchFilterPillHeight = 38;
  static const double searchFilterPillSidePadding = 15;

  static const double searchFilterButtonTop = 24;
  static const double searchFilterButtonHeight = 54;
  static const List<BoxShadow> searchFilterButtonShadow = [
    BoxShadow(
      color: Color.fromRGBO(74, 77, 226, 0.28),
      offset: Offset(0, 8),
      blurRadius: 18,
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
