import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';

import '../../models/category.dart';
import '../../models/task_form_values.dart';
import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_text.dart';
import '../../theme/taskara_tokens.dart';
import '../../widgets/taskara/calendar/category_art.dart';
import '../../widgets/taskara/frosted_card.dart';
import '../../widgets/taskara/sheet/sheet_pieces.dart';
import '../../widgets/taskara/task_tiles.dart' show taskaraTileShadows;
import '../../widgets/taskara/taskara_shadow.dart';

// The add-task sheet's pickers: the category card under its header, and those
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
  const PickerReveal({super.key, required this.open, required this.builder});

  final bool open;
  final WidgetBuilder builder;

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
    if (widget.open == oldWidget.open) return;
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

/// Day shortcuts over a month to choose a day from. It opens on the month of
/// the chosen day, or of today.
class TaskDatePicker extends StatefulWidget {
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
  State<TaskDatePicker> createState() => _TaskDatePickerState();
}

class _TaskDatePickerState extends State<TaskDatePicker> {
  late DateTime _month = _monthOf(widget.selected ?? widget.today);

  static DateTime _monthOf(DateTime day) => DateTime(day.year, day.month);

  void _turn(int months) => setState(
        () => _month = DateTime(_month.year, _month.month + months),
      );

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final days = monthGridDays(_month);

    return _PickerBlock(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _shortcuts(),
          _monthRow(tokens),
          ExcludeSemantics(
            child: Row(
              children: [
                for (final letter in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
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
      ),
    );
  }

  /// Today, tomorrow and a week from today, with "No date" across from them.
  /// All are made smaller when the row is too narrow for them.
  Widget _shortcuts() {
    final today = widget.today;
    Widget shortcut(String label, int days) => _Pill(
          label: label,
          height: TaskaraMetrics.taskPickerShortcutHeight,
          sidePadding: TaskaraMetrics.taskPickerShortcutSidePadding,
          style: TaskaraText.taskPickerShortcut,
          onTap: () => widget.onPick(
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
                  onTap: widget.onClear,
                ),
              ],
            ),
          ),
        ),
      ),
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
  /// months either side are dimmed.
  Widget _day(TaskaraTokens tokens, DateTime day) {
    final chosen = DateUtils.isSameDay(day, widget.selected);
    final today = DateUtils.isSameDay(day, widget.today);
    final color = chosen
        ? TaskaraAccents.primaryButtonText
        : today
            ? tokens.indt
            : day.month == _month.month
                ? tokens.ink
                : tokens.mut2.withValues(
                    alpha: TaskaraMetrics.taskPickerOtherMonthOpacity,
                  );
    void pick() => widget.onPick(day);

    return Semantics(
      button: true,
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
                child: _TimeWheel(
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
                child: _TimeWheel(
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

/// A heading over a wheel of times that goes round, with the chosen one in the
/// middle.
class _TimeWheel extends StatefulWidget {
  const _TimeWheel({
    required this.label,
    required this.values,
    required this.value,
    required this.onChanged,
  });

  final String label;

  /// The times offered, in minutes after midnight, in order.
  final List<int> values;

  /// The time to show; null leaves the wheel where it is.
  final int? value;

  /// Told when the user turns the wheel to another time.
  final ValueChanged<int> onChanged;

  @override
  State<_TimeWheel> createState() => _TimeWheelState();
}

class _TimeWheelState extends State<_TimeWheel> {
  late final FixedExtentScrollController _controller =
      FixedExtentScrollController(
    initialItem: _indexOf(widget.value ?? widget.values.first),
  );

  /// The row in the middle. The wheel goes round, so rows are not bounded.
  late int _item = _controller.initialItem;

  /// True while the wheel is turned to follow [_TimeWheel.value], which must
  /// not be reported back.
  bool _following = false;

  /// The last of the times that is not after [minutes].
  int _indexOf(int minutes) =>
      math.max(0, widget.values.lastIndexWhere((value) => value <= minutes));

  int _valueAt(int item) => widget.values[item % widget.values.length];

  @override
  void didUpdateWidget(_TimeWheel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final value = widget.value;
    if (value == null || value == oldWidget.value) return;
    if (value == _valueAt(_item)) return;
    // After the frame: a wheel tells its listeners as soon as it moves.
    WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
  }

  /// Turns the wheel to its value by the shorter way round.
  void _follow() {
    final value = widget.value;
    if (!mounted || !_controller.hasClients || value == null) return;
    final count = widget.values.length;
    var by = (_indexOf(value) - _item) % count;
    if (by > count ~/ 2) by -= count;
    if (by == 0) return;
    _following = true;
    _controller.jumpToItem(_item + by);
    _following = false;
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

  static String _clock(int minutes) =>
      '${'${minutes ~/ 60}'.padLeft(2, '0')}:'
      '${'${minutes % 60}'.padLeft(2, '0')}';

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
          value: _clock(_valueAt(_item)),
          increasedValue: _clock(_valueAt(_item + 1)),
          decreasedValue: _clock(_valueAt(_item - 1)),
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
                  ListWheelScrollView.useDelegate(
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
                            _clock(_valueAt(item)),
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
