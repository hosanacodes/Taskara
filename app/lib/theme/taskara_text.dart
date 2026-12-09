import 'package:flutter/painting.dart';

/// Redesign type styles (Figtree, tabular figures).
///
/// No colours here: apply them at the call site from `TaskaraTokens`.
///
/// Every style sets letter-spacing, line height and leading, so none of them
/// picks up the Material theme's defaults.
abstract class TaskaraText {
  static const String fontFamily = 'Figtree';

  static const List<FontFeature> _figures = [FontFeature.tabularFigures()];

  /// CSS `line-height: normal` for Figtree.
  static const double _normalHeight = 1.2;

  /// Splits the leading equally above and below the text, as CSS does.
  static const TextLeadingDistribution _leading = TextLeadingDistribution.even;

  static const TextStyle greeting = TextStyle(
    fontFamily: fontFamily,
    fontSize: 22,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.22, // -0.01em
    height: 1.2,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  static const TextStyle greetingDate = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// Title on the welcome (login) screen.
  static const TextStyle authTitleWelcome = TextStyle(
    fontFamily: fontFamily,
    fontSize: 30,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.6, // -0.02em
    height: 1.15,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// Title on email sign-in and create account.
  static const TextStyle authTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 28,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.56, // -0.02em
    height: 1.15,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// The line under the welcome title: body size with a taller line.
  static const TextStyle authLine = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
    height: 1.45,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// The "or" between the welcome buttons.
  static const TextStyle authDivider = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// A text link, such as Continue as guest.
  static const TextStyle authLink = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// The terms line; its two links are the same style at weight 700.
  static const TextStyle authTerms = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
    height: 1.5,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// The line that switches between sign-in and create account, and the link
  /// at its end.
  static const TextStyle authSwitch = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  static const TextStyle authSwitchAction = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// "Forgot password?".
  static const TextStyle authSmallLink = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// The message under a field that needs fixing.
  static const TextStyle fieldError = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// "Terms" and "Privacy Policy" in the terms line.
  static const TextStyle authTermsLink = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
    height: 1.5,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  static const TextStyle splashWordmark = TextStyle(
    fontFamily: fontFamily,
    fontSize: 38,
    fontWeight: FontWeight.w800,
    letterSpacing: -1.14, // -0.03em
    height: 1,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  static const TextStyle emptyStateTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 21,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.21, // -0.01em
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// The month in the Calendar header: the same values as the empty-state
  /// title.
  static const TextStyle calendarTitle = emptyStateTitle;

  /// The year after it.
  static const TextStyle calendarTitleYear = TextStyle(
    fontFamily: fontFamily,
    fontSize: 21,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.21, // -0.01em
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// A segment of the Calendar's Day / Week / Month switch.
  static const TextStyle calendarSegmentActive = fieldLabel;

  static const TextStyle calendarSegmentInactive = authDivider;

  /// The weekday above a day of the week strip.
  static const TextStyle calendarWeekday = navLabelInactive;
  static const TextStyle calendarWeekdaySelected = navLabelActive;

  /// A day number in the week strip.
  static const TextStyle calendarDayNumber = TextStyle(
    fontFamily: fontFamily,
    fontSize: 17,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  static const TextStyle calendarDayNumberSelected = TextStyle(
    fontFamily: fontFamily,
    fontSize: 17,
    fontWeight: FontWeight.w800,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// The start and end times beside the day timeline, and the time of its
  /// "now" row.
  static const TextStyle calendarTimeLabel = navLabelInactive;

  static const TextStyle calendarNowLabel = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w800,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// "All day" above an all-day task's title.
  static const TextStyle calendarAllDayLabel = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.24, // .02em
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// The duration inside a tall tile of the day timeline.
  static const TextStyle calendarDurationLabel = TextStyle(
    fontFamily: fontFamily,
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  // ── Calendar week ─────────────────────────────────────────────────────────

  /// The week's dates, its total, and how much of it is done, in the hero.
  static const TextStyle calendarWeekRange = authDivider;

  static const TextStyle calendarWeekTotal = TextStyle(
    fontFamily: fontFamily,
    fontSize: 28,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.56, // -0.02em
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  static const TextStyle calendarWeekProgress = meta;

  /// A day letter under the hero's bars, a row's weekday, and the line under a
  /// chip's title.
  static const TextStyle calendarCaption = TextStyle(
    fontFamily: fontFamily,
    fontSize: 11,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// Today's day letter.
  static const TextStyle calendarChartLetterToday = TextStyle(
    fontFamily: fontFamily,
    fontSize: 11,
    fontWeight: FontWeight.w800,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// Today's weekday beside its row.
  static const TextStyle calendarRowWeekdayToday = calendarDurationLabel;

  /// The date beside a row.
  static const TextStyle calendarRowNumber = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w800,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  static const TextStyle calendarChipTitle = fieldLabel;

  static const TextStyle calendarNothingPlanned = meta;

  // ── Calendar month ────────────────────────────────────────────────────────

  /// A weekday above the grid.
  static const TextStyle calendarMonthWeekday = navLabelInactive;

  /// A day number in the grid, and today's.
  static const TextStyle calendarMonthNumber = authDivider;

  static const TextStyle calendarMonthNumberToday = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w800,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// A task's label in a day's cell.
  static const TextStyle calendarMonthLabel = TextStyle(
    fontFamily: fontFamily,
    fontSize: 9,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    height: 14 / 9, // a 14 px line
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// "+2 more" under a cell's labels.
  static const TextStyle calendarMonthMore = TextStyle(
    fontFamily: fontFamily,
    fontSize: 9,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
    height: 10 / 9, // a 10 px line
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// The selected day above its card's rows.
  static const TextStyle calendarMonthCardTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 17,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.17, // -0.01em
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// A row's title in the card.
  static const TextStyle calendarMonthRowTitle = authLink;

  // ── Calendar empty states ─────────────────────────────────────────────────

  /// A day letter under the empty week's bars, and the one it picks out.
  static const TextStyle calendarEmptyLetter = navLabelInactive;
  static const TextStyle calendarEmptyLetterMarked = calendarNowLabel;

  // ── Task detail sheet ─────────────────────────────────────────────────────

  static const TextStyle detailTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 24,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.24, // -0.01em
    height: 1.2,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// The status under the title, and the category name across from it.
  static const TextStyle detailStatus = authSwitchAction;
  static const TextStyle detailCategory = greetingDate;

  /// "When", "Duration", "Priority" and "Repeats".
  static const TextStyle detailLabel = navLabelInactive;

  /// "Overdue" across from "When".
  static const TextStyle detailOverdue = fieldLabel;

  /// The date and the time, and the three values under them.
  static const TextStyle detailWhen = calendarDayNumber;
  static const TextStyle detailFact = authLink;

  /// A card's heading, and the count across from it.
  static const TextStyle detailCardHeading = fieldLabel;
  static const TextStyle detailCardCount = authDivider;

  static const TextStyle detailNotes = authLine;

  static const TextStyle detailSubtask = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  static const TextStyle tagPill = authDivider;

  /// The first line of an empty block in the sheet, and the line under it for
  /// a task with a title alone and for one with no sub-tasks.
  static const TextStyle detailEmptyTitle = authLink;
  static const TextStyle detailBareLine = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
    height: 1.45,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );
  static const TextStyle detailNoSubtasksLine = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  static const TextStyle sheetPill = authLink;

  /// A short sheet's title, the line under it, and its text action.
  static const TextStyle sheetTitle = greeting;
  static const TextStyle sheetBody = authLine;
  static const TextStyle sheetTextAction = authLink;

  static const TextStyle sheetAction = rowTitle;

  /// The delete sheet of a repeating task: its title, which unlike
  /// [sheetTitle] is not tightened, the line under it, a choice and what it
  /// does, and "Delete task".
  static const TextStyle sheetChoiceHeading = TextStyle(
    fontFamily: fontFamily,
    fontSize: 22,
    fontWeight: FontWeight.w800,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );
  static const TextStyle sheetChoiceBody = body;
  static const TextStyle sheetChoiceTitle = rowTitle;
  static const TextStyle sheetChoiceLine = meta;
  static const TextStyle sheetChoiceDelete = rowTitle;

  // ── Add task sheet ────────────────────────────────────────────────────────

  /// The title, and its hint in the same style.
  static const TextStyle taskFormTitle = detailTitle;

  /// "Category" and the labels of the details card, and their values.
  static const TextStyle taskFormLabel = navLabelInactive;
  static const TextStyle taskFormValue = rowTitle;

  /// A card's heading, and the count across from it.
  static const TextStyle taskFormCardHeading = fieldLabel;
  static const TextStyle taskFormCardCount = authDivider;

  static const TextStyle taskFormNotes = body;
  static const TextStyle taskFormSubtask = detailSubtask;

  // ── Add task pickers ──────────────────────────────────────────────────────

  /// The date shortcuts, and "No time" and the duration under the wheels.
  static const TextStyle taskPickerShortcut = fieldLabel;
  static const TextStyle taskPickerFooter = fieldLabel;

  /// A duration, priority or reminder pill, and a day of the month.
  static const TextStyle taskPickerChoice = authSwitchAction;
  static const TextStyle taskPickerDay = authSwitchAction;

  /// The line under the reminder pills.
  static const TextStyle taskPickerNote = authDivider;

  static const TextStyle taskPickerWeekday = navLabelInactive;

  /// "Every", "Ends" and "Times" in the repeat picker, and their values.
  static const TextStyle taskRepeatLabel = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );
  static const TextStyle taskRepeatValue = authLink;

  /// A category's name under its tile. The chosen one's, and "New", are
  /// heavier.
  static const TextStyle taskFormCategoryName = navLabelInactive;
  static const TextStyle taskFormCategoryNameStrong = navLabelActive;

  // ── New category sheet ────────────────────────────────────────────────────

  /// The title, "Name" and "Icon", and the name as it is typed.
  static const TextStyle newCategoryTitle = sheetTitle;
  static const TextStyle newCategoryLabel = taskFormLabel;
  static const TextStyle newCategoryField = calendarDayNumber;

  static const TextStyle taskPickerMonth = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w800,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// A time above or below the middle of a wheel, and the one in the middle.
  static const TextStyle taskPickerWheelRow = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  static const TextStyle taskPickerWheelChosen = TextStyle(
    fontFamily: fontFamily,
    fontSize: 20,
    fontWeight: FontWeight.w800,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  static const TextStyle taskPickerWheelDash = rowTitle;

  static const TextStyle sectionTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 19,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.19, // -0.01em
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  static const TextStyle heroCardTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 18,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// Row titles and buttons.
  static const TextStyle rowTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// Body text and inputs.
  static const TextStyle body = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  /// Hero subtitles and row meta lines.
  static const TextStyle meta = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  static const TextStyle fieldLabel = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  static const TextStyle navLabelActive = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );

  static const TextStyle navLabelInactive = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    height: _normalHeight,
    leadingDistribution: _leading,
    fontFeatures: _figures,
  );
}
