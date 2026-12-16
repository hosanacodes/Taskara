import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';

import '../../models/category.dart';
import '../../models/task_form_values.dart';
import '../../providers/calendar_providers.dart'
    show calendarFirstDay, calendarLastDay;
import '../../providers/task_providers.dart' show RecurrenceSettings;
import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_text.dart';
import '../../theme/taskara_tokens.dart';
import '../../widgets/taskara/calendar/category_art.dart';
import '../../widgets/taskara/frosted_card.dart';
import '../../widgets/taskara/settings/settings_pieces.dart' show TaskaraSwitch;
import '../../widgets/taskara/sheet/sheet_pieces.dart';
import '../../widgets/taskara/task_tiles.dart' show taskaraTileShadows;
import '../../widgets/taskara/taskara_shadow.dart';

// The task form's pickers: the category card under its header, and those
// that open inside its details card. Each shows what the form holds and
// reports what is chosen; the form keeps the values.

/// The times the wheels offer are this many minutes apart.
const int _step = 15;
const int _minutesInDay = 24 * 60;

/// A midnight start is saved as all day, so no start is offered at 00:00.
final List<int> _starts = [
  for (var minutes = _step; minutes < _minutesInDay; minutes += _step) minutes,
];
final List<int> _ends = [
  for (var minutes = 0; minutes < _minutesInDay; minutes += _step) minutes,
];

/// The days the date wheels offer, as [formDayNumber] counts them: those of the
/// Calendar's date picker.
final List<int> _days = [
  for (var day = formDayNumber(calendarFirstDay);
      day <= formDayNumber(calendarLastDay);
      day++)
    day,
];

const List<String> _weekdayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

/// The weekdays as a repeat rule names them, from Monday.
const List<String> _ruleDays = [
  'mon',
  'tue',
  'wed',
  'thu',
  'fri',
  'sat',
  'sun',
];

/// How long Ends is shown after the start of a task that has no duration.
const int taskDefaultDurationMins = 60;

/// The start a task gets when its time is first set: the next quarter hour
/// after [now] when [date] is today, else 09:00. Late in the evening, when the
/// next quarter hour is midnight, it is 23:45.
int defaultStartMinutes(DateTime date, DateTime now) {
  if (!DateUtils.isSameDay(date, now)) return 9 * 60;
  final next = ((now.hour * 60 + now.minute) ~/ _step + 1) * _step;
  return math.min(next, _starts.last);
}

/// The days a month's grid shows: whole weeks from Monday, with the days of the
/// months either side that fill them.
List<DateTime> monthGridDays(DateTime month) {
  final last = DateTime(month.year, month.month + 1, 0);
  final lead = DateTime(month.year, month.month).weekday - DateTime.monday;
  final count = lead + last.day + (DateTime.sunday - last.weekday);
  // Counted in days of the month, so a daylight-saving change skips none.
  return [
    for (var i = 0; i < count; i++)
      DateTime(month.year, month.month, 1 - lead + i),
  ];
}

/// Opens and closes a picker under its row, by height and fade, and scrolls the
/// sheet until an opened one is all in view. The picker is built only while
/// some of it shows.
class PickerReveal extends StatefulWidget {
  const PickerReveal({
    super.key,
    required this.open,
    required this.builder,
    this.content,
  });

  final bool open;
  final WidgetBuilder builder;

  /// Which of its layouts the picker shows. A change while it is open may make
  /// it taller, so the sheet scrolls to it again.
  final Object? content;

  @override
  State<PickerReveal> createState() => _PickerRevealState();
}

class _PickerRevealState extends State<PickerReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: widget.open ? 1 : 0,
  )..addStatusListener(_onStatus);

  late final CurvedAnimation _shown = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeInOut,
  );

  Duration get _duration => MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: TaskaraMetrics.taskPickerRevealMs);

  @override
  void didUpdateWidget(PickerReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open == oldWidget.open) {
      // One still opening is scrolled to when it has opened.
      if (widget.open &&
          widget.content != oldWidget.content &&
          _controller.isCompleted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _scrollIntoView();
        });
      }
      return;
    }
    _controller.duration = _duration;
    if (widget.open) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _shown.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onStatus(AnimationStatus status) {
    // After the frame: the change can come while the tree is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (status == AnimationStatus.dismissed) setState(() {});
      if (status == AnimationStatus.completed && widget.open) _scrollIntoView();
    });
  }

  /// Scrolls the sheet until the picker is wholly above the pinned button.
  Future<void> _scrollIntoView() async {
    // The keyboard may be on its way out: wait for the room it leaves, and a
    // frame more for the button that comes back.
    for (var frame = 0;
        frame < 60 && View.of(context).viewInsets.bottom > 0;
        frame++) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !widget.open) return;

    final scrollable = Scrollable.maybeOf(context);
    final box = context.findRenderObject();
    final viewport = scrollable?.context.findRenderObject();
    if (scrollable == null || box is! RenderBox || viewport is! RenderBox) {
      return;
    }
    // What the pinned button and its fade cover of the bottom.
    final covered = TaskaraMetrics.sheetBarPadding.vertical +
        TaskaraMetrics.sheetActionHeight +
        MediaQuery.viewPaddingOf(context).bottom;
    final top = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
    final below = top + box.size.height - (viewport.size.height - covered);
    // Never so far that the picker's own top leaves the view.
    final by = below > 0 ? math.min(below, top) : math.min(top, 0.0);
    if (by == 0) return;

    final position = scrollable.position;
    final to = (position.pixels + by).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (_duration == Duration.zero) {
      position.jumpTo(to);
    } else {
      await position.animateTo(to, duration: _duration, curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.open && _controller.isDismissed) return const SizedBox.shrink();

    return AnimatedBuilder(
      animation: _shown,
      child: IgnorePointer(
        ignoring: !widget.open,
        child: widget.builder(context),
      ),
      builder: (context, child) => ClipRect(
        // Only while it moves, so that no shadow is cut off at rest.
        clipBehavior: _controller.isCompleted ? Clip.none : Clip.hardEdge,
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: _shown.value,
          child: FadeTransition(opacity: _shown, child: child),
        ),
      ),
    );
  }
}

/// The card of category tiles under the sheet's header, with "New" last. Up to
/// five categories are spread across it. More scroll sideways, and the row
/// opens where the chosen one shows.
class TaskCategoryPicker extends StatefulWidget {
  const TaskCategoryPicker({
    super.key,
    required this.categories,
    required this.selectedId,
    required this.onPick,
    required this.onNew,
  });

  final List<Category> categories;
  final String? selectedId;

  /// Called with a category's id, or with null when the chosen one is tapped.
  final ValueChanged<String?> onPick;

  /// Called by the "New" tile.
  final VoidCallback onNew;

  @override
  State<TaskCategoryPicker> createState() => _TaskCategoryPickerState();
}

class _TaskCategoryPickerState extends State<TaskCategoryPicker> {
  /// The most tiles that are spread: five categories and "New".
  static const int _spreadLimit = 6;

  static const double _tile = TaskaraMetrics.taskFormCategoryTileSize;
  static const EdgeInsets _padding = TaskaraMetrics.taskFormCategoryCardPadding;

  /// Made with the row that first scrolls, which sets where it opens.
  ScrollController? _scroll;

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  /// Where a scrolling row opens: at its start, or, with the chosen tile out of
  /// sight there, with that tile in the middle. [pitch] is from one tile to the
  /// next.
  double _openingOffset(double viewport, double pitch) {
    final index = widget.categories.indexWhere(
      (category) => category.id == widget.selectedId,
    );
    if (index < 0) return 0;
    final left = _padding.left + index * pitch;
    if (left + _tile + _padding.right <= viewport) return 0;
    // "New" is one more tile after the categories.
    final row = _padding.horizontal + widget.categories.length * pitch + _tile;
    return (left + _tile / 2 - viewport / 2)
        .clamp(0.0, math.max(0.0, row - viewport))
        .toDouble();
  }

  @override
  Widget build(BuildContext context) {
    // As wide as it may be: what reveals it would let it be narrower.
    return SizedBox(
      width: double.infinity,
      child: FrostedCard(
        radius: TaskaraMetrics.detailCardRadius,
        // Press feedback shows over the card's fill.
        child: Material(
          type: MaterialType.transparency,
          child: LayoutBuilder(builder: (_, box) => _row(box.maxWidth)),
        ),
      ),
    );
  }

  Widget _row(double width) {
    final count = widget.categories.length + 1;
    final room = width - _padding.horizontal - count * _tile;
    final between = count > 1 ? room / (count - 1) : room;
    // Spread only while a chosen tile's ring stays clear of its neighbour.
    final spread = count <= _spreadLimit &&
        between >= TaskaraMetrics.taskFormCategoryRingWidth;
    final pitch =
        _tile + (spread ? between : TaskaraMetrics.taskFormCategoryTileGap);
    // Each tile's slot is a little wider than the tile, for its name; the
    // row's padding gives that back, so the tiles stay where they are drawn.
    final slot = math.min(
      _tile + 2 * TaskaraMetrics.taskFormCategoryNameOverhang,
      pitch,
    );
    final padding = EdgeInsets.fromLTRB(
      _padding.left - (slot - _tile) / 2,
      _padding.top,
      _padding.right - (slot - _tile) / 2,
      _padding.bottom,
    );

    final tiles = [
      for (final category in widget.categories)
        _CategoryTile(
          key: ValueKey(category.id),
          category: category,
          width: slot,
          selected: category.id == widget.selectedId,
          onTap: () => widget.onPick(
            category.id == widget.selectedId ? null : category.id,
          ),
        ),
      _NewCategoryTile(width: slot, onTap: widget.onNew),
    ];

    if (spread) {
      return Padding(
        padding: padding,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: tiles,
        ),
      );
    }
    // The padding scrolls with the tiles, so no ring or shadow is cut off.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      controller: _scroll ??= ScrollController(
        initialScrollOffset: _openingOffset(width, pitch),
      ),
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: pitch - slot,
        children: tiles,
      ),
    );
  }
}

/// A square over a name on one line.
class _TileColumn extends StatelessWidget {
  const _TileColumn({
    required this.width,
    required this.face,
    required this.name,
    required this.style,
  });

  final double width;
  final Widget face;
  final String name;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          face,
          const SizedBox(height: TaskaraMetrics.taskFormCategoryNameTop),
          Text(
            name,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ],
      ),
    );
  }
}

/// A category's art on its solid square. The chosen one has an indigo ring in
/// place of the square's shadow.
class CategoryTileFace extends StatelessWidget {
  const CategoryTileFace({
    super.key,
    required this.kind,
    required this.color,
    required this.selected,
  });

  final CategoryArtKind kind;
  final Color color;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Container(
      width: TaskaraMetrics.taskFormCategoryTileSize,
      height: TaskaraMetrics.taskFormCategoryTileSize,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tokens.thumbSolid,
        borderRadius: BorderRadius.circular(
          TaskaraMetrics.taskFormCategoryTileRadius,
        ),
        border: selected
            ? Border.all(
                color: tokens.indt,
                width: TaskaraMetrics.taskFormCategoryRingWidth,
                strokeAlign: BorderSide.strokeAlignOutside,
              )
            : null,
        boxShadow: selected ? null : taskaraTileShadows(tokens),
      ),
      child: CategoryArt(kind: kind, color: color),
    );
  }
}

/// A category's tile and name.
class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    super.key,
    required this.category,
    required this.width,
    required this.selected,
    required this.onTap,
  });

  final Category category;
  final double width;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final art = categoryArtFor(category, fallback: tokens.indt);

    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(
            TaskaraMetrics.taskFormCategoryTileRadius,
          ),
          child: _TileColumn(
            width: width,
            face: CategoryTileFace(
              kind: art.kind,
              color: art.color,
              selected: selected,
            ),
            name: category.name,
            style: selected
                ? TaskaraText.taskFormCategoryNameStrong.copyWith(
                    color: tokens.ink,
                  )
                : TaskaraText.taskFormCategoryName.copyWith(color: tokens.mut),
          ),
        ),
      ),
    );
  }
}

/// The tile that makes a category.
class _NewCategoryTile extends StatelessWidget {
  const _NewCategoryTile({required this.width, required this.onTap});

  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final corners = BorderRadius.circular(
      TaskaraMetrics.taskFormCategoryTileRadius,
    );

    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: corners,
          child: _TileColumn(
            width: width,
            face: Container(
              width: TaskaraMetrics.taskFormCategoryTileSize,
              height: TaskaraMetrics.taskFormCategoryTileSize,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: tokens.chipind,
                borderRadius: corners,
              ),
              child: IconTheme(
                data: IconThemeData(color: tokens.indt),
                child: const SheetIcon(
                  SheetIconKind.plus,
                  size: TaskaraMetrics.taskFormCategoryPlusSize,
                  strokeWidth: TaskaraMetrics.taskFormCategoryPlusStroke,
                ),
              ),
            ),
            name: 'New',
            style: TaskaraText.taskFormCategoryNameStrong.copyWith(
              color: tokens.indt,
            ),
          ),
        ),
      ),
    );
  }
}

/// A hairline over a picker's content.
class _PickerBlock extends StatelessWidget {
  const _PickerBlock({
    required this.child,
    this.padding = TaskaraMetrics.taskPickerPadding,
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: TaskaraMetrics.detailHairline,
          color: tokens.btnline,
        ),
        Padding(padding: padding, child: child),
      ],
    );
  }
}

List<BoxShadow> _shadows(List<BoxShadow> css) => [
      for (final shadow in css)
        taskaraShadow(
          x: shadow.offset.dx,
          y: shadow.offset.dy,
          blur: shadow.blurRadius, // the metrics hold the CSS blur value
          color: shadow.color,
        ),
    ];

/// A pill to choose with. The chosen one is indigo and has no border.
class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.height,
    required this.sidePadding,
    required this.style,
    this.selected = false,
    required this.onTap,
  });

  final String label;
  final double height;
  final double sidePadding;
  final TextStyle style;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final radius = BorderRadius.circular(height / 2);

    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        child: Container(
          height: height,
          decoration: BoxDecoration(
            color: selected ? tokens.sheetAction : tokens.btn,
            borderRadius: radius,
            border: selected
                ? null
                : Border.all(
                    color: tokens.btnline,
                    width: TaskaraMetrics.buttonBorderWidth,
                  ),
            boxShadow: selected
                ? _shadows(TaskaraMetrics.taskPickerChoiceShadow)
                : null,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: radius,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: sidePadding),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: style.copyWith(
                      color: selected
                          ? TaskaraAccents.primaryButtonText
                          : tokens.mut,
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

/// A word that clears a value.
class _ClearButton extends StatelessWidget {
  const _ClearButton({
    required this.label,
    required this.height,
    required this.onTap,
  });

  final String label;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(height / 2),
        child: SizedBox(
          height: height,
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              maxLines: 1,
              style: TaskaraText.taskPickerShortcut.copyWith(
                color: tokens.mut2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Day shortcuts over a month to choose a day from.
class TaskDatePicker extends StatelessWidget {
  const TaskDatePicker({
    super.key,
    required this.selected,
    required this.today,
    required this.onPick,
    required this.onClear,
  });

  final DateTime? selected;
  final DateTime today;
  final ValueChanged<DateTime> onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return _PickerBlock(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _shortcuts(),
          _MonthCalendar(selected: selected, today: today, onPick: onPick),
        ],
      ),
    );
  }

  /// Today, tomorrow and a week from today, with "No date" across from them.
  /// All are made smaller when the row is too narrow for them.
  Widget _shortcuts() {
    Widget shortcut(String label, int days) => _Pill(
          label: label,
          height: TaskaraMetrics.taskPickerShortcutHeight,
          sidePadding: TaskaraMetrics.taskPickerShortcutSidePadding,
          style: TaskaraText.taskPickerShortcut,
          onTap: () => onPick(
            DateTime(today.year, today.month, today.day + days),
          ),
        );
    const gap = SizedBox(width: TaskaraMetrics.taskPickerPillGap);

    return LayoutBuilder(
      builder: (context, box) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: box.maxWidth),
          child: IntrinsicWidth(
            child: Row(
              children: [
                shortcut('Today', 0),
                gap,
                shortcut('Tomorrow', 1),
                gap,
                shortcut('Next week', DateTime.daysPerWeek),
                gap,
                const Spacer(),
                _ClearButton(
                  label: 'No date',
                  height: TaskaraMetrics.taskPickerShortcutHeight,
                  onTap: onClear,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A month's name and arrows over its days, in weeks from Monday. It opens on
/// the month of the chosen day, or of today.
class _MonthCalendar extends StatefulWidget {
  const _MonthCalendar({
    required this.selected,
    required this.today,
    required this.onPick,
    this.firstDay,
  });

  final DateTime? selected;
  final DateTime today;
  final ValueChanged<DateTime> onPick;

  /// The days before this one are dimmed and cannot be chosen.
  final DateTime? firstDay;

  @override
  State<_MonthCalendar> createState() => _MonthCalendarState();
}

class _MonthCalendarState extends State<_MonthCalendar> {
  late DateTime _month = _monthOf(widget.selected ?? widget.today);

  static DateTime _monthOf(DateTime day) => DateTime(day.year, day.month);

  void _turn(int months) => setState(
        () => _month = DateTime(_month.year, _month.month + months),
      );

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final days = monthGridDays(_month);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _monthRow(tokens),
        ExcludeSemantics(
          child: Row(
            children: [
              for (final letter in _weekdayLetters)
                Expanded(
                  child: Text(
                    letter,
                    textAlign: TextAlign.center,
                    style: TaskaraText.taskPickerWeekday.copyWith(
                      color: tokens.mut2,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: TaskaraMetrics.taskPickerGridTop),
        for (var week = 0; week < days.length; week += DateTime.daysPerWeek)
          Padding(
            padding: EdgeInsets.only(
              top: week == 0 ? 0 : TaskaraMetrics.taskPickerWeekTop,
            ),
            child: Row(
              children: [
                for (final day
                    in days.sublist(week, week + DateTime.daysPerWeek))
                  Expanded(child: _day(tokens, day)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _monthRow(TaskaraTokens tokens) {
    const halfGap = TaskaraMetrics.taskPickerArrowGap / 2;

    return Padding(
      padding: const EdgeInsets.only(
        top: TaskaraMetrics.taskPickerMonthRowTop,
        left: TaskaraMetrics.taskPickerMonthInset,
      ),
      child: SizedBox(
        height: TaskaraMetrics.taskPickerMonthRowHeight,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Semantics(
                  header: true,
                  child: Text.rich(
                    TextSpan(
                      text: DateFormat('MMMM').format(_month),
                      children: [
                        TextSpan(
                          text: ' ${_month.year}',
                          style: TextStyle(color: tokens.mut2),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    style: TaskaraText.taskPickerMonth.copyWith(
                      color: tokens.ink,
                    ),
                  ),
                ),
              ),
            ),
            _Arrow(
              label: 'Previous month',
              path: 'M15 5l-7 7 7 7',
              padding: const EdgeInsets.symmetric(horizontal: halfGap),
              onTap: () => _turn(-1),
            ),
            _Arrow(
              label: 'Next month',
              path: 'M9 5l7 7-7 7',
              padding: const EdgeInsets.only(
                left: halfGap,
                right: TaskaraMetrics.taskPickerMonthInset,
              ),
              onTap: () => _turn(1),
            ),
          ],
        ),
      ),
    );
  }

  /// The chosen day is filled; today, when not chosen, is ringed; days of the
  /// months either side, and those that cannot be chosen, are dimmed.
  Widget _day(TaskaraTokens tokens, DateTime day) {
    final off = widget.firstDay?.isAfter(day) ?? false;
    final chosen = !off && DateUtils.isSameDay(day, widget.selected);
    final today = !off && DateUtils.isSameDay(day, widget.today);
    final color = chosen
        ? TaskaraAccents.primaryButtonText
        : today
            ? tokens.indt
            : !off && day.month == _month.month
                ? tokens.ink
                : tokens.mut2.withValues(
                    alpha: TaskaraMetrics.taskPickerOtherMonthOpacity,
                  );
    final pick = off ? null : () => widget.onPick(day);

    return Semantics(
      button: true,
      enabled: !off,
      selected: chosen,
      label: DateFormat('EEEE d MMMM y').format(day),
      onTap: pick,
      excludeSemantics: true,
      child: Center(
        child: Container(
          width: TaskaraMetrics.taskPickerDaySize,
          height: TaskaraMetrics.taskPickerDaySize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: chosen ? tokens.sheetAction : null,
            border: today && !chosen
                ? Border.all(
                    color: tokens.indt,
                    width: TaskaraMetrics.taskPickerTodayRing,
                  )
                : null,
            boxShadow: chosen
                ? _shadows(TaskaraMetrics.taskPickerDayShadow)
                : null,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: pick,
              customBorder: const CircleBorder(),
              child: Center(
                child: Text(
                  '${day.day}',
                  style: TaskaraText.taskPickerDay.copyWith(color: color),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A month arrow, with room round it to press.
class _Arrow extends StatelessWidget {
  const _Arrow({
    required this.label,
    required this.path,
    required this.padding,
    required this.onTap,
  });

  final String label;
  final String path;
  final EdgeInsets padding;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: padding,
          child: Center(
            widthFactor: 1,
            child: SvgPicture.string(
              '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" '
              'stroke-width="${TaskaraMetrics.taskPickerArrowStroke}" '
              'stroke-linecap="round" stroke-linejoin="round">'
              '<path d="$path"/></svg>',
              width: TaskaraMetrics.taskPickerArrowSize,
              height: TaskaraMetrics.taskPickerArrowSize,
              theme: SvgTheme(currentColor: tokens.mut),
              excludeFromSemantics: true,
            ),
          ),
        ),
      ),
    );
  }
}

/// Wheels for the start and the end, over "No time" and the duration.
class TaskTimePicker extends StatelessWidget {
  const TaskTimePicker({
    super.key,
    required this.startMinutes,
    required this.durationMins,
    required this.durationLabel,
    required this.onStart,
    required this.onEnd,
    required this.onClear,
  });

  /// In minutes after midnight. Null while the picker closes after "No time",
  /// and the wheels then stay where they are.
  final int? startMinutes;
  final int? durationMins;
  final String durationLabel;
  final ValueChanged<int> onStart;
  final ValueChanged<int> onEnd;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final start = startMinutes;
    const gap = SizedBox(width: TaskaraMetrics.taskPickerWheelGap);

    return _PickerBlock(
      padding: TaskaraMetrics.taskPickerPadding.copyWith(
        bottom: TaskaraMetrics.taskPickerTimeBottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TimeWheel(
                  label: 'Starts',
                  values: _starts,
                  value: start,
                  onChanged: onStart,
                ),
              ),
              gap,
              // Level with the middle row of the wheels.
              Padding(
                padding: const EdgeInsets.only(
                  bottom: TaskaraMetrics.taskPickerWheelRow,
                ),
                child: SizedBox(
                  height: TaskaraMetrics.taskPickerWheelRow,
                  child: Center(
                    widthFactor: 1,
                    child: ExcludeSemantics(
                      child: Text(
                        '–',
                        style: TaskaraText.taskPickerWheelDash.copyWith(
                          color: tokens.mut2,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              gap,
              Expanded(
                child: TimeWheel(
                  label: 'Ends',
                  values: _ends,
                  value: start == null
                      ? null
                      : endMinutes(
                          start,
                          durationMins ?? taskDefaultDurationMins,
                        ),
                  onChanged: onEnd,
                ),
              ),
            ],
          ),
          SizedBox(
            height: TaskaraMetrics.taskPickerFooterHeight,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _ClearButton(
                  label: 'No time',
                  height: TaskaraMetrics.taskPickerFooterHeight,
                  onTap: onClear,
                ),
                Text(
                  durationLabel,
                  style: TaskaraText.taskPickerFooter.copyWith(
                    color: tokens.mut,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Wheels for the day and the time an event starts or ends, under an "All day"
/// row for the start. An all-day event has only the day's.
class EventMomentPicker extends StatelessWidget {
  const EventMomentPicker({
    super.key,
    required this.day,
    required this.minutes,
    required this.allDay,
    this.onAllDay,
    required this.onDay,
    required this.onMinutes,
  });

  final DateTime day;

  /// In minutes after midnight. Not shown for an all-day event.
  final int? minutes;
  final bool allDay;

  /// Null for no "All day" row.
  final ValueChanged<bool>? onAllDay;
  final ValueChanged<DateTime> onDay;
  final ValueChanged<int> onMinutes;

  static String _dayLabel(int number) =>
      DateFormat('EEE d MMM').format(formDayOf(number));

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final onAllDay = this.onAllDay;

    return _PickerBlock(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (onAllDay != null) ...[
            MergeSemantics(
              child: SizedBox(
                height: TaskaraMetrics.taskRepeatWeekdaySize,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'All day',
                        style: TaskaraText.taskRepeatValue.copyWith(
                          color: tokens.ink,
                        ),
                      ),
                    ),
                    TaskaraSwitch(value: allDay, onChanged: onAllDay),
                  ],
                ),
              ),
            ),
            const SizedBox(height: TaskaraMetrics.detailCardGap),
          ],
          Row(
            children: [
              Expanded(
                child: TimeWheel(
                  label: 'Date',
                  values: _days,
                  value: formDayNumber(day),
                  format: _dayLabel,
                  corrected: true,
                  onChanged: (number) => onDay(formDayOf(number)),
                ),
              ),
              if (!allDay) ...[
                const SizedBox(width: TaskaraMetrics.taskPickerWheelGap),
                Expanded(
                  child: TimeWheel(
                    label: 'Time',
                    values: _ends,
                    value: minutes,
                    corrected: true,
                    onChanged: onMinutes,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// A heading over a wheel of times that goes round, with the chosen one in the
/// middle. A time that is not one of those offered, as a saved one may be, is
/// on the wheel in its place while it is the chosen one.
///
/// Public so that the time sheets of Settings show the same wheel.
class TimeWheel extends StatefulWidget {
  const TimeWheel({
    super.key,
    required this.label,
    required this.values,
    required this.value,
    required this.onChanged,
    this.format = _clock,
    this.corrected = false,
  });

  final String label;

  /// The times offered, in minutes after midnight, in order. With a [format] of
  /// its own a wheel can offer other numbers, such as days.
  final List<int> values;

  /// The time to show; null leaves the wheel where it is.
  final int? value;

  /// Told when the user turns the wheel to another time.
  final ValueChanged<int> onChanged;

  /// How a row reads.
  final String Function(int value) format;

  /// Whether [value] may come back other than the wheel was turned to, as an
  /// end before its start does. The wheel goes to it once it has come to rest.
  final bool corrected;

  static String _clock(int minutes) =>
      '${'${minutes ~/ 60}'.padLeft(2, '0')}:'
      '${'${minutes % 60}'.padLeft(2, '0')}';

  @override
  State<TimeWheel> createState() => _TimeWheelState();
}

class _TimeWheelState extends State<TimeWheel> {
  /// The times on the wheel now.
  late List<int> _values = _with(widget.value);

  late final FixedExtentScrollController _controller =
      FixedExtentScrollController(
    initialItem: _indexOf(widget.value ?? _values.first),
  );

  /// The row in the middle. The wheel goes round, so rows are not bounded.
  late int _item = _controller.initialItem;

  /// True while the wheel is turned to follow [TimeWheel.value], which must
  /// not be reported back.
  bool _following = false;

  /// The times offered, with [minutes] among them when it is not one of them.
  List<int> _with(int? minutes) =>
      minutes == null || widget.values.contains(minutes)
          ? widget.values
          : ([...widget.values, minutes]..sort());

  /// The last of the times that is not after [minutes].
  int _indexOf(int minutes) =>
      math.max(0, _values.lastIndexWhere((value) => value <= minutes));

  int _valueAt(int item) => _values[item % _values.length];

  @override
  void didUpdateWidget(TimeWheel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final value = widget.value;
    if (value == null || value == oldWidget.value) return;
    if (value == _valueAt(_item)) return;
    // After the frame: a wheel tells its listeners as soon as it moves.
    WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
  }

  void _follow() {
    final value = widget.value;
    if (!mounted || !_controller.hasClients || value == null) return;
    // It is followed when the wheel has come to rest.
    if (widget.corrected && _controller.position.isScrollingNotifier.value) {
      return;
    }
    _show(value);
  }

  /// A time that was between those offered leaves the wheel once another is
  /// chosen: when the wheel has come to rest, so as not to stop its turning.
  void _settle() {
    if (!mounted || !_controller.hasClients) return;
    if (_controller.position.isScrollingNotifier.value) return;
    final turnedTo = _valueAt(_item);
    _show(widget.corrected ? widget.value ?? turnedTo : turnedTo);
  }

  /// Turns the wheel to [minutes] by the shorter way round, with the times it
  /// needs for that, and tells no one.
  void _show(int minutes) {
    final values = _with(minutes);
    if (!listEquals(values, _values)) setState(() => _values = values);
    final count = values.length;
    var by = (_indexOf(minutes) - _item) % count;
    if (by > count ~/ 2) by -= count;
    if (by == 0) return;
    _following = true;
    _controller.jumpToItem(_item + by);
    _following = false;
  }

  bool _onRest(ScrollEndNotification notification) {
    // Not from inside the notification, as the wheel may have to jump.
    if (_following) return false;
    if (widget.corrected) {
      // After the frame, which brings the value that answers the last turn.
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => _settle())
        ..ensureVisualUpdate();
    } else {
      scheduleMicrotask(_settle);
    }
    return false;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onItem(int item) {
    setState(() => _item = item);
    if (!_following) widget.onChanged(_valueAt(item));
  }

  void _turn(int by) => _controller.animateToItem(
        _item + by,
        duration: const Duration(
          milliseconds: TaskaraMetrics.taskPickerRevealMs,
        ),
        curve: Curves.easeOut,
      );

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    const row = TaskaraMetrics.taskPickerWheelRow;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Text(
            widget.label,
            textAlign: TextAlign.center,
            style: TaskaraText.taskPickerWeekday.copyWith(color: tokens.mut2),
          ),
        ),
        const SizedBox(height: TaskaraMetrics.taskPickerWheelLabelBottom),
        Semantics(
          container: true,
          label: widget.label,
          value: widget.format(_valueAt(_item)),
          increasedValue: widget.format(_valueAt(_item + 1)),
          decreasedValue: widget.format(_valueAt(_item - 1)),
          onIncrease: () => _turn(1),
          onDecrease: () => _turn(-1),
          child: ExcludeSemantics(
            child: SizedBox(
              height: row * 3,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    height: row,
                    decoration: BoxDecoration(
                      color: tokens.chipind,
                      borderRadius: BorderRadius.circular(
                        TaskaraMetrics.taskPickerWheelRadius,
                      ),
                    ),
                  ),
                  NotificationListener<ScrollEndNotification>(
                    onNotification: _onRest,
                    child: ListWheelScrollView.useDelegate(
                      controller: _controller,
                      itemExtent: row,
                      physics: const FixedExtentScrollPhysics(),
                      diameterRatio: TaskaraMetrics.taskPickerWheelDiameterRatio,
                      perspective: TaskaraMetrics.taskPickerWheelPerspective,
                      onSelectedItemChanged: _onItem,
                      childDelegate: ListWheelChildBuilderDelegate(
                        builder: (context, item) {
                          final chosen = item == _item;
                          return Center(
                            child: Text(
                              widget.format(_valueAt(item)),
                              maxLines: 1,
                              style: chosen
                                  ? TaskaraText.taskPickerWheelChosen.copyWith(
                                      color: tokens.ink,
                                    )
                                  : TaskaraText.taskPickerWheelRow.copyWith(
                                      color: tokens.mut2.withValues(
                                        alpha: TaskaraMetrics
                                            .taskPickerWheelFaintOpacity,
                                      ),
                                    ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// How long a task takes. A length that is none of these shows none chosen.
class TaskDurationPicker extends StatelessWidget {
  const TaskDurationPicker({
    super.key,
    required this.durationMins,
    required this.onPick,
  });

  final int? durationMins;
  final ValueChanged<int?> onPick;

  static const List<(int?, String)> _choices = [
    (null, 'None'),
    (15, '15m'),
    (30, '30m'),
    (60, '1h'),
    (120, '2h'),
    (240, '4h'),
  ];

  @override
  Widget build(BuildContext context) {
    return _PickerBlock(
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: TaskaraMetrics.taskPickerDurationMinGap,
        runSpacing: TaskaraMetrics.taskPickerPillGap,
        children: [
          for (final (minutes, label) in _choices)
            _Pill(
              label: label,
              height: TaskaraMetrics.taskPickerChoiceHeight,
              sidePadding: TaskaraMetrics.taskPickerDurationSidePadding,
              style: TaskaraText.taskPickerChoice,
              selected: durationMins == minutes,
              onTap: () => onPick(minutes),
            ),
        ],
      ),
    );
  }
}

class TaskPriorityPicker extends StatelessWidget {
  const TaskPriorityPicker({
    super.key,
    required this.priority,
    required this.onPick,
  });

  /// 'low' | 'medium' | 'high' | 'urgent'
  final String priority;
  final ValueChanged<String> onPick;

  static const List<(String, String)> _choices = [
    ('low', 'Low'),
    ('medium', 'Medium'),
    ('high', 'High'),
    ('urgent', 'Urgent'),
  ];

  @override
  Widget build(BuildContext context) {
    return _PickerBlock(
      child: Wrap(
        spacing: TaskaraMetrics.taskPickerPillGap,
        runSpacing: TaskaraMetrics.taskPickerPillGap,
        children: [
          for (final (value, label) in _choices)
            _Pill(
              label: label,
              height: TaskaraMetrics.taskPickerChoiceHeight,
              sidePadding: TaskaraMetrics.taskPickerPrioritySidePadding,
              style: TaskaraText.taskPickerChoice,
              selected: priority == value,
              onTap: () => onPick(value),
            ),
        ],
      ),
    );
  }
}

/// A reminder lead as its pill reads: the largest of days, hours and minutes
/// that holds it whole, such as "1 hour", "2 days" or "45 min".
String reminderLeadLabel(int minutes) {
  String count(int n, String unit) => n == 1 ? '1 $unit' : '$n ${unit}s';
  if (minutes >= _minutesInDay && minutes % _minutesInDay == 0) {
    return count(minutes ~/ _minutesInDay, 'day');
  }
  if (minutes >= 60 && minutes % 60 == 0) return count(minutes ~/ 60, 'hour');
  return '$minutes min';
}

/// What the Reminder cell says: "None", or the lead and "before".
String reminderCellLabel(int? minutes) =>
    minutes == null ? 'None' : '${reminderLeadLabel(minutes)} before';

/// How long before a task starts it reminds. A lead that is none of these
/// shows none chosen. Choosing one is reported at once.
class TaskReminderPicker extends StatelessWidget {
  const TaskReminderPicker({
    super.key,
    required this.reminderMins,
    this.note = 'Before the task starts',
    required this.onPick,
  });

  final int? reminderMins;

  /// The line under the pills.
  final String note;
  final ValueChanged<int?> onPick;

  /// Three to a row; null is no reminder.
  static const List<int?> _choices = [null, 15, 30, 60, 120, 1440];
  static const int _columns = 3;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    Widget pill(int? minutes) => Expanded(
          child: _Pill(
            label: minutes == null ? 'None' : reminderLeadLabel(minutes),
            height: TaskaraMetrics.taskPickerChoiceHeight,
            sidePadding: TaskaraMetrics.taskPickerReminderSidePadding,
            style: TaskaraText.taskPickerChoice,
            selected: reminderMins == minutes,
            onTap: () => onPick(minutes),
          ),
        );

    return _PickerBlock(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var start = 0; start < _choices.length; start += _columns) ...[
            if (start > 0)
              const SizedBox(height: TaskaraMetrics.taskPickerPillGap),
            Row(
              children: [
                for (var i = start; i < start + _columns; i++) ...[
                  if (i > start)
                    const SizedBox(width: TaskaraMetrics.taskPickerPillGap),
                  pill(_choices[i]),
                ],
              ],
            ),
          ],
          const SizedBox(height: TaskaraMetrics.taskPickerNoteTop),
          Text(
            note,
            style: TaskaraText.taskPickerNote.copyWith(color: tokens.mut2),
          ),
        ],
      ),
    );
  }
}

/// How a task repeats and when that stops: what the repeat picker shows and
/// reports.
@immutable
class TaskRepeat {
  const TaskRepeat({
    this.frequency,
    this.interval = 1,
    this.weekdays = const {},
    this.byWeekday = false,
    this.endDate,
    this.maxCount,
  });

  static const TaskRepeat never = TaskRepeat();

  /// The repeat that [settings] holds, for a task due on [date]. Never with no
  /// settings or no date. A weekly one with no weekday takes that date's.
  factory TaskRepeat.saved(RecurrenceSettings? settings, DateTime? date) {
    if (settings == null || date == null) return never;
    final weekdays = {
      for (final name in settings.daysOfWeek ?? const <String>[])
        if (_ruleDays.contains(name)) _ruleDays.indexOf(name) + 1,
    };
    return TaskRepeat(
      frequency: settings.frequency,
      interval: settings.interval,
      weekdays: settings.frequency == 'weekly' && weekdays.isEmpty
          ? {date.weekday}
          : weekdays,
      byWeekday: settings.weekOfMonth != null,
      endDate: settings.endDate,
      maxCount: settings.maxCount,
    );
  }

  /// 'daily' | 'weekly' | 'monthly', or null for a task that does not repeat.
  final String? frequency;

  /// So many days, weeks or months from one task to the next.
  final int interval;

  /// Weekly only: [DateTime.monday] to [DateTime.sunday].
  final Set<int> weekdays;

  /// Monthly only: on the date's weekday in its week of the month, rather than
  /// on its day of the month.
  final bool byWeekday;

  /// At most one of these two is set. With neither, the repeat never ends.
  final DateTime? endDate;
  final int? maxCount;

  TaskRepeat copyWith({
    String? frequency,
    int? interval,
    Set<int>? weekdays,
    bool? byWeekday,
  }) =>
      TaskRepeat(
        frequency: frequency ?? this.frequency,
        interval: interval ?? this.interval,
        weekdays: weekdays ?? this.weekdays,
        byWeekday: byWeekday ?? this.byWeekday,
        endDate: endDate,
        maxCount: maxCount,
      );

  /// This repeat, ending [on] a day, [after] a number of times, or never.
  TaskRepeat ending({DateTime? on, int? after}) {
    assert(on == null || after == null);
    return TaskRepeat(
      frequency: frequency,
      interval: interval,
      weekdays: weekdays,
      byWeekday: byWeekday,
      endDate: on,
      maxCount: after,
    );
  }

  /// This repeat at [frequency], for a task due on [date]. A weekly one with no
  /// weekday yet takes that date's.
  TaskRepeat every(String frequency, DateTime date) => copyWith(
        frequency: frequency,
        weekdays: frequency == 'weekly' && weekdays.isEmpty
            ? {date.weekday}
            : null,
      );

  /// This repeat after its task moved to [date]: an end date before it is gone.
  TaskRepeat movedTo(DateTime date) =>
      endDate?.isBefore(date) ?? false ? ending() : this;

  /// What is saved for a task due on [date]. Null when it does not repeat.
  RecurrenceSettings? settingsFor(DateTime? date) {
    final frequency = this.frequency;
    if (frequency == null || date == null) return null;
    return RecurrenceSettings(
      frequency: frequency,
      interval: interval,
      daysOfWeek: frequency == 'weekly'
          ? [for (final day in weekdays.toList()..sort()) _ruleDays[day - 1]]
          : null,
      weekOfMonth:
          frequency == 'monthly' && byWeekday ? monthlyWeekOf(date) : null,
      endDate: endDate,
      maxCount: maxCount,
    );
  }
}

/// The furthest apart two tasks of a repeat can be.
const int _maxInterval = 30;

/// The fewest and the most times a repeat can end after, and where it starts.
const int _minTimes = 2;
const int _maxTimes = 99;
const int _defaultTimes = 10;

/// The same day a month after [date], or that month's last day if it is short.
DateTime _monthAfter(DateTime date) {
  final days = DateTime(date.year, date.month + 2, 0).day;
  return DateTime(date.year, date.month + 1, math.min(date.day, days));
}

/// "Fri 1 Jan". The year is added once the end is a year or more after the
/// task's [date], when day and month alone would not place it.
String _endDateLabel(DateTime end, DateTime date) {
  final far = !end.isBefore(DateTime(date.year + 1, date.month, date.day));
  return DateFormat(far ? 'EEE d MMM y' : 'EEE d MMM').format(end);
}

/// How often a task repeats: the frequency, then the weekdays or the day of the
/// month, the interval and the end.
class TaskRepeatPicker extends StatefulWidget {
  const TaskRepeatPicker({
    super.key,
    required this.repeat,
    required this.date,
    required this.today,
    required this.open,
    required this.onChanged,
  });

  final TaskRepeat repeat;

  /// The task's date, or the one it gets when a repeat is chosen.
  final DateTime date;
  final DateTime today;

  /// False while the picker closes.
  final bool open;

  final ValueChanged<TaskRepeat> onChanged;

  @override
  State<TaskRepeatPicker> createState() => _TaskRepeatPickerState();
}

class _TaskRepeatPickerState extends State<TaskRepeatPicker> {
  static const List<(String?, String)> _frequencies = [
    (null, 'Never'),
    ('daily', 'Daily'),
    ('weekly', 'Weekly'),
    ('monthly', 'Monthly'),
  ];

  static const List<String> _weekdayNames = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static const Map<int, String> _weekNames = {
    1: 'first',
    2: 'second',
    3: 'third',
    4: 'fourth',
    -1: 'last',
  };

  /// Whether the choices of how the repeat ends show under "Ends".
  bool _endsOpen = false;

  /// What is shown under the pills. It stays while the picker closes after
  /// "Never", so that nothing jumps.
  late TaskRepeat _shown = widget.repeat;

  @override
  void didUpdateWidget(TaskRepeatPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open || widget.repeat.frequency != null) _shown = widget.repeat;
  }

  @override
  Widget build(BuildContext context) {
    final repeat = _shown;
    final frequency = repeat.frequency;

    return _PickerBlock(
      padding: TaskaraMetrics.taskRepeatPadding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: TaskaraMetrics.taskPickerPillGap,
            runSpacing: TaskaraMetrics.taskPickerPillGap,
            children: [
              for (final (value, label) in _frequencies)
                _choice(
                  label,
                  selected: widget.repeat.frequency == value,
                  onTap: () => widget.onChanged(
                    value == null
                        ? TaskRepeat.never
                        : widget.repeat.every(value, widget.date),
                  ),
                ),
            ],
          ),
          AnimatedPadding(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(
                    milliseconds: TaskaraMetrics.taskPickerRevealMs,
                  ),
            padding: EdgeInsets.only(
              bottom: frequency == null
                  ? TaskaraMetrics.taskRepeatBottomRoom
                  : 0,
            ),
            child: const SizedBox.shrink(),
          ),
          PickerReveal(
            open: frequency != null,
            content: frequency,
            builder: (context) => _details(context, repeat),
          ),
        ],
      ),
    );
  }

  Widget _choice(
    String label, {
    required bool selected,
    required VoidCallback onTap,
    double sidePadding = TaskaraMetrics.taskRepeatPillSidePadding,
  }) =>
      _Pill(
        label: label,
        height: TaskaraMetrics.taskPickerChoiceHeight,
        sidePadding: sidePadding,
        style: TaskaraText.taskPickerChoice,
        selected: selected,
        onTap: onTap,
      );

  /// Everything under the pills of a task that repeats.
  Widget _details(BuildContext context, TaskRepeat repeat) {
    final unit = switch (repeat.frequency) {
      'daily' => 'day',
      'weekly' => 'week',
      _ => 'month',
    };
    final every = repeat.interval;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (repeat.frequency == 'weekly') _weekdays(repeat),
        if (repeat.frequency == 'monthly') _monthDays(repeat),
        const SizedBox(height: TaskaraMetrics.taskRepeatLinesTop),
        _StepperLine(
          label: 'Every',
          value: every == 1 ? '1 $unit' : '$every ${unit}s',
          onLess: every > 1
              ? () => widget.onChanged(repeat.copyWith(interval: every - 1))
              : null,
          onMore: every < _maxInterval
              ? () => widget.onChanged(repeat.copyWith(interval: every + 1))
              : null,
        ),
        _endsLine(context, repeat),
        PickerReveal(
          open: _endsOpen,
          content: (repeat.endDate == null, repeat.maxCount == null),
          builder: (_) => _ends(repeat),
        ),
      ],
    );
  }

  /// Several days can be on. The last one on cannot be turned off.
  Widget _weekdays(TaskRepeat repeat) {
    final days = repeat.weekdays;
    return Padding(
      padding: const EdgeInsets.only(top: TaskaraMetrics.taskRepeatChoiceTop),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (var day = DateTime.monday; day <= DateTime.sunday; day++)
            _WeekdayCircle(
              letter: _weekdayLetters[day - 1],
              name: _weekdayNames[day - 1],
              selected: days.contains(day),
              onTap: () {
                final on = days.contains(day);
                if (on && days.length == 1) return;
                widget.onChanged(
                  repeat.copyWith(
                    weekdays: on ? days.difference({day}) : {...days, day},
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  /// The day of the month of the task's date, or its weekday in that week.
  Widget _monthDays(TaskRepeat repeat) {
    final date = widget.date;
    final weekday = _weekdayNames[date.weekday - 1];
    Widget choice(String label, {required bool byWeekday}) => _choice(
          label,
          sidePadding: TaskaraMetrics.taskRepeatMonthlySidePadding,
          selected: repeat.byWeekday == byWeekday,
          onTap: () => widget.onChanged(repeat.copyWith(byWeekday: byWeekday)),
        );

    return Padding(
      padding: const EdgeInsets.only(top: TaskaraMetrics.taskRepeatChoiceTop),
      child: Wrap(
        spacing: TaskaraMetrics.taskPickerPillGap,
        runSpacing: TaskaraMetrics.taskPickerPillGap,
        children: [
          choice('On day ${date.day}', byWeekday: false),
          choice(
            'On the ${_weekNames[monthlyWeekOf(date)]} $weekday',
            byWeekday: true,
          ),
        ],
      ),
    );
  }

  /// "Ends" and its value, which opens and closes the choices under it.
  Widget _endsLine(BuildContext context, TaskRepeat repeat) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final end = repeat.endDate;
    final times = repeat.maxCount;
    final value = end != null
        ? _endDateLabel(end, widget.date)
        : times != null
            ? 'After $times times'
            : 'Never';

    return MergeSemantics(
      child: Semantics(
        button: true,
        expanded: _endsOpen,
        child: InkWell(
          onTap: () => setState(() => _endsOpen = !_endsOpen),
          borderRadius: BorderRadius.circular(
            TaskaraMetrics.taskPickerCellInkRadius,
          ),
          child: SizedBox(
            height: TaskaraMetrics.taskRepeatLineHeight,
            child: Row(
              children: [
                Text(
                  'Ends',
                  style: TaskaraText.taskRepeatLabel.copyWith(
                    color: tokens.mut,
                  ),
                ),
                Expanded(
                  child: Text(
                    value,
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TaskaraText.taskRepeatValue.copyWith(
                      color: tokens.ink,
                    ),
                  ),
                ),
                const SizedBox(width: TaskaraMetrics.taskRepeatChevronGap),
                IconTheme(
                  data: IconThemeData(
                    color: _endsOpen ? tokens.indt : tokens.mut2,
                  ),
                  // Half a turn of the down chevron is the up one.
                  child: RotatedBox(
                    quarterTurns: _endsOpen ? 2 : 0,
                    child: const SheetIcon(
                      SheetIconKind.chevronDown,
                      size: TaskaraMetrics.taskFormChevronSize,
                      strokeWidth: TaskaraMetrics.taskFormChevronStroke,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Never, a day picked from a month, or a number of times.
  Widget _ends(TaskRepeat repeat) {
    final end = repeat.endDate;
    final times = repeat.maxCount;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: TaskaraMetrics.taskPickerPillGap,
          runSpacing: TaskaraMetrics.taskPickerPillGap,
          children: [
            _choice(
              'Never',
              selected: end == null && times == null,
              onTap: () => widget.onChanged(repeat.ending()),
            ),
            _choice(
              'On a date',
              selected: end != null,
              onTap: () => widget.onChanged(
                repeat.ending(on: end ?? _monthAfter(widget.date)),
              ),
            ),
            _choice(
              'After',
              selected: times != null,
              onTap: () => widget.onChanged(
                repeat.ending(after: times ?? _defaultTimes),
              ),
            ),
          ],
        ),
        if (end != null)
          _MonthCalendar(
            selected: end,
            today: widget.today,
            firstDay: widget.date,
            onPick: (day) {
              setState(() => _endsOpen = false);
              widget.onChanged(repeat.ending(on: day));
            },
          ),
        if (times != null) ...[
          const SizedBox(height: TaskaraMetrics.taskRepeatLinesTop),
          _StepperLine(
            label: 'Times',
            value: '$times',
            onLess: times > _minTimes
                ? () => widget.onChanged(repeat.ending(after: times - 1))
                : null,
            onMore: times < _maxTimes
                ? () => widget.onChanged(repeat.ending(after: times + 1))
                : null,
          ),
        ] else
          // The line of times has room of its own below it.
          const SizedBox(height: TaskaraMetrics.taskRepeatBottomRoom),
      ],
    );
  }
}

/// A weekday's letter in a circle, filled while the day is on.
class _WeekdayCircle extends StatelessWidget {
  const _WeekdayCircle({
    required this.letter,
    required this.name,
    required this.selected,
    required this.onTap,
  });

  final String letter;
  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Semantics(
      button: true,
      selected: selected,
      label: name,
      onTap: onTap,
      excludeSemantics: true,
      child: Container(
        width: TaskaraMetrics.taskRepeatWeekdaySize,
        height: TaskaraMetrics.taskRepeatWeekdaySize,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected ? tokens.sheetAction : tokens.btn,
          border: selected
              ? null
              : Border.all(
                  color: tokens.btnline,
                  width: TaskaraMetrics.buttonBorderWidth,
                ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: Center(
              child: Text(
                letter,
                style: TaskaraText.taskPickerChoice.copyWith(
                  color: selected
                      ? TaskaraAccents.primaryButtonText
                      : tokens.mut,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A label, with a value between minus and plus buttons across from it. A
/// button with nothing to do, at its limit, is dimmed.
class _StepperLine extends StatelessWidget {
  const _StepperLine({
    required this.label,
    required this.value,
    required this.onLess,
    required this.onMore,
  });

  final String label;
  final String value;
  final VoidCallback? onLess;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    const gap = TaskaraMetrics.taskRepeatStepGap;
    final name = label.toLowerCase();

    return SizedBox(
      height: TaskaraMetrics.taskRepeatLineHeight,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                label,
                style: TaskaraText.taskRepeatLabel.copyWith(color: tokens.mut),
              ),
            ),
          ),
          // The room round a button can be pressed too.
          _StepButton(
            label: 'Decrease $name',
            path: 'M5 12h14',
            padding: const EdgeInsets.symmetric(horizontal: gap),
            onTap: onLess,
          ),
          Center(
            widthFactor: 1,
            child: Text(
              value,
              maxLines: 1,
              style: TaskaraText.taskRepeatValue.copyWith(color: tokens.ink),
            ),
          ),
          _StepButton(
            label: 'Increase $name',
            path: 'M12 5v14M5 12h14',
            padding: const EdgeInsets.only(left: gap),
            onTap: onMore,
          ),
        ],
      ),
    );
  }
}

/// A minus or plus on its small square.
class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.label,
    required this.path,
    required this.padding,
    required this.onTap,
  });

  final String label;
  final String path;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: padding,
          child: Center(
            widthFactor: 1,
            child: Opacity(
              opacity:
                  onTap == null ? TaskaraMetrics.taskFormDisabledOpacity : 1,
              child: Container(
                width: TaskaraMetrics.taskRepeatStepSize,
                height: TaskaraMetrics.taskRepeatStepSize,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: tokens.btn,
                  borderRadius: BorderRadius.circular(
                    TaskaraMetrics.taskRepeatStepRadius,
                  ),
                  border: Border.all(
                    color: tokens.btnline,
                    width: TaskaraMetrics.buttonBorderWidth,
                  ),
                ),
                child: SvgPicture.string(
                  '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" '
                  'stroke-width="${TaskaraMetrics.taskRepeatStepIconStroke}" '
                  'stroke-linecap="round" stroke-linejoin="round">'
                  '<path d="$path"/></svg>',
                  width: TaskaraMetrics.taskRepeatStepIconSize,
                  height: TaskaraMetrics.taskRepeatStepIconSize,
                  theme: SvgTheme(currentColor: tokens.ink),
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
