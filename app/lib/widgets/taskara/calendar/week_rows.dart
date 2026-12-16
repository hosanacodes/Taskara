import 'dart:math' as math;
import 'dart:ui' show clampDouble, lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../models/calendar_data.dart';
import '../../../models/category.dart';
import '../../../screens/task/task_detail_screen.dart';
import '../../../theme/taskara_metrics.dart';
import '../../../theme/taskara_text.dart';
import '../../../theme/taskara_tokens.dart';
import '../hero/hero_carousel.dart' show heroGradientLine;
import '../task_tiles.dart' show taskaraTileShadows;
import '../taskara_shadow.dart';
import 'category_art.dart';
import 'day_timeline.dart' show EventFade;

const String _nothingPlanned = 'Nothing planned';

/// How much narrower the left column is once the rows have scrolled.
const double _columnNarrowing = TaskaraMetrics.calendarWeekColumnWidth -
    TaskaraMetrics.calendarWeekColumnNarrowWidth;

/// One row for each day of a week: its date on the left, and its tasks as
/// chips beside it.
///
/// The seven rows scroll sideways as one. The dates stay where they are and
/// narrow as the chips begin to move, and a release settles on a chip's edge
/// in the longest row.
class WeekRows extends StatefulWidget {
  const WeekRows({
    super.key,
    required this.days,
    required this.today,
    required this.categories,
    required this.onOpenDay,
  });

  /// Monday to Sunday.
  final List<CalendarDay> days;

  final DateTime today;

  /// The live categories, by id.
  final Map<String, Category> categories;

  /// A row's date was tapped.
  final ValueChanged<DateTime> onOpenDay;

  @override
  State<WeekRows> createState() => _WeekRowsState();
}

class _WeekRowsState extends State<WeekRows> {
  final ScrollController _controller = ScrollController();

  /// How far the chips have scrolled.
  final ValueNotifier<double> _offset = ValueNotifier(0);

  /// How far the left column has narrowed, from 0 to 1.
  final ValueNotifier<double> _collapse = ValueNotifier(0);

  /// Where a release can settle.
  List<double> _stops = const [0];

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => _follow(_controller.offset));
  }

  @override
  void dispose() {
    _controller.dispose();
    _offset.dispose();
    _collapse.dispose();
    super.dispose();
  }

  void _follow(double pixels) {
    _offset.value = pixels;
    _collapse.value = clampDouble(
      pixels / TaskaraMetrics.calendarWeekCollapseExtent,
      0,
      1,
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = [for (final day in widget.days) _chips(context, day)];
    final weekdayHeight = _textSize(
      context,
      'Mon',
      TaskaraText.calendarCaption,
    ).height;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        // What a row leaves for its chips at rest.
        final space = width -
            TaskaraMetrics.calendarWeekRowBorderWidth * 2 -
            TaskaraMetrics.calendarWeekRowPadding.horizontal -
            TaskaraMetrics.calendarWeekColumnWidth -
            TaskaraMetrics.calendarWeekColumnGap;
        final scroll = _extent(rows, space);
        _stops = scroll.stops;
        final scrolls = scroll.max > 0;

        final strips = [
          for (final chips in rows) _strip(context, chips),
        ];

        return NotificationListener<ScrollMetricsNotification>(
          // The offset can be corrected without being scrolled, as when a
          // task leaves the longest row.
          onNotification: (notification) {
            _follow(notification.metrics.pixels);
            return false;
          },
          child: ScrollConfiguration(
            // A stretch at either end would pull the dates with it.
            behavior: ScrollConfiguration.of(context).copyWith(
              overscroll: false,
              scrollbars: false,
            ),
            child: Scrollable(
              controller: _controller,
              axisDirection: AxisDirection.right,
              physics: _ChipPhysics(
                () => _stops,
                parent: const ClampingScrollPhysics(),
              ),
              viewportBuilder: (context, position) => _SidewaysViewport(
                position: position,
                viewport: math.max(0, space),
                maxExtent: scroll.max,
                child: Stack(
                  children: [
                    // The rows themselves, which give the stack its height.
                    ValueListenableBuilder<double>(
                      valueListenable: _collapse,
                      builder: (context, collapse, _) => _frames(
                        width,
                        collapse,
                        _rowHeight(weekdayHeight, collapse),
                      ),
                    ),
                    // And over them every row's chips, so that one mask
                    // fades them all.
                    Positioned.fill(
                      child: ValueListenableBuilder<double>(
                        valueListenable: _collapse,
                        builder: (context, collapse, _) => _chipLayer(
                          strips,
                          collapse,
                          _rowHeight(weekdayHeight, collapse),
                          scrolls: scrolls,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // ── Chips ─────────────────────────────────────────────────────────────────

  /// A day's chips with their widths: the open entries as the day lists them,
  /// all-day ones first and then by time, and after them the done ones.
  List<({CalendarEntry entry, double width})> _chips(
    BuildContext context,
    CalendarDay day,
  ) {
    final ordered = [
      ...day.entries.where((entry) => !entry.isDone),
      ...day.entries.where((entry) => entry.isDone),
    ];
    return [
      for (final entry in ordered)
        (entry: entry, width: _chipWidth(context, entry)),
    ];
  }

  /// As wide as the longer of its two lines needs, within the limits.
  double _chipWidth(BuildContext context, CalendarEntry entry) {
    final title = _textSize(
      context,
      entry.task.title,
      TaskaraText.calendarChipTitle,
    ).width;
    final line = _textSize(
      context,
      _chipLine(entry),
      TaskaraText.calendarCaption,
    ).width;
    return clampDouble(
      TaskaraMetrics.calendarChipPadding.horizontal +
          TaskaraMetrics.calendarChipArtWidth +
          TaskaraMetrics.calendarChipArtGap +
          math.max(title, line).ceilToDouble() +
          (entry.isEvent ? TaskaraMetrics.buttonBorderWidth * 2 : 0),
      TaskaraMetrics.calendarChipMinWidth,
      TaskaraMetrics.calendarChipMaxWidth,
    );
  }

  /// The size [text] takes on one line, as a [Text] here would set it.
  Size _textSize(BuildContext context, String text, TextStyle style) {
    var resolved = DefaultTextStyle.of(context).style.merge(style);
    if (MediaQuery.boldTextOf(context)) {
      resolved = resolved.merge(const TextStyle(fontWeight: FontWeight.bold));
    }
    final painter = TextPainter(
      text: TextSpan(text: text, style: resolved),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final size = Size(painter.maxIntrinsicWidth, painter.height);
    painter.dispose();
    return size;
  }

  // ── Scrolling ─────────────────────────────────────────────────────────────

  /// How far the rows scroll, and where a release settles, given the [space]
  /// a row has for chips at rest.
  ///
  /// Nothing scrolls while every row fits. Otherwise the end leaves the last
  /// chip of the longest row clear of the right fade, and is never short of
  /// the distance the column takes to narrow, so it is not left part way. The
  /// settling points put a chip of that row just clear of the left fade.
  ({double max, List<double> stops}) _extent(
    List<List<({CalendarEntry entry, double width})>> rows,
    double space,
  ) {
    var longest = <({CalendarEntry entry, double width})>[];
    var length = 0.0;
    for (final chips in rows) {
      if (chips.isEmpty) continue;
      final total = chips.fold(0.0, (sum, chip) => sum + chip.width) +
          TaskaraMetrics.calendarChipSpacing * (chips.length - 1);
      if (total > length) {
        longest = chips;
        length = total;
      }
    }
    if (length <= space) return (max: 0, stops: const [0]);

    // The space grows as the column narrows, over the first of the scroll.
    const collapse = TaskaraMetrics.calendarWeekCollapseExtent;
    final past = length - space + TaskaraMetrics.calendarWeekFadeRight;
    final max = math.max(collapse, past - _columnNarrowing);

    final stops = <double>[0];
    var left = 0.0;
    for (final (index, chip) in longest.indexed) {
      final stop = left - TaskaraMetrics.calendarWeekFadeLeft;
      if (index > 0 && stop < max) stops.add(stop);
      left += chip.width + TaskaraMetrics.calendarChipSpacing;
    }
    stops.add(max);
    return (max: max, stops: stops);
  }

  // ── Layout ────────────────────────────────────────────────────────────────

  /// A row is as high as its date column or its chips, whichever is higher.
  double _rowHeight(double weekdayHeight, double collapse) {
    final column = (weekdayHeight + TaskaraMetrics.calendarWeekColumnLineGap) *
            (1 - collapse) +
        _circleSize(collapse);
    return math.max(TaskaraMetrics.calendarChipHeight, column) +
        TaskaraMetrics.calendarWeekRowPadding.vertical +
        TaskaraMetrics.calendarWeekRowBorderWidth * 2;
  }

  static double _columnWidth(double collapse) =>
      TaskaraMetrics.calendarWeekColumnWidth - _columnNarrowing * collapse;

  static double _circleSize(double collapse) => lerpDouble(
        TaskaraMetrics.calendarWeekCircleSize,
        TaskaraMetrics.calendarWeekCircleSmallSize,
        collapse,
      )!;

  /// Each row's band, date and divider. They stay put as the chips scroll.
  Widget _frames(double width, double collapse, double height) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, day) in widget.days.indexed) ...[
          if (index > 0)
            const SizedBox(height: TaskaraMetrics.calendarWeekRowSpacing),
          _RowFrame(
            day: day,
            today: widget.today,
            size: Size(width, height),
            collapse: collapse,
            // None under today's row, nor under the last.
            divider:
                day.date != widget.today && index < widget.days.length - 1,
            onTap: () => widget.onOpenDay(day.date),
          ),
        ],
      ],
    );
  }

  /// One row's chips, or its "Nothing planned", moved by the scroll.
  Widget _strip(
    BuildContext context,
    List<({CalendarEntry entry, double width})> chips,
  ) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    final Widget content;
    if (chips.isEmpty) {
      content = Text(
        _nothingPlanned,
        maxLines: 1,
        softWrap: false,
        style: TaskaraText.calendarNothingPlanned.copyWith(color: tokens.mut2),
      );
    } else {
      content = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, chip) in chips.indexed) ...[
            if (index > 0)
              const SizedBox(width: TaskaraMetrics.calendarChipSpacing),
            _Chip(
              key: ValueKey(
                (chip.entry.task.id, chip.entry.date, chip.entry.isProjected),
              ),
              entry: chip.entry,
              category: widget.categories[chip.entry.task.categoryId],
              width: chip.width,
            ),
          ],
        ],
      );
    }

    // The overflow box is outside the translation, so a chip scrolled into
    // view still takes taps.
    return OverflowBox(
      alignment: Alignment.centerLeft,
      minWidth: 0,
      maxWidth: double.infinity,
      // Loose, so a line of text is centred in the height a chip has.
      minHeight: 0,
      child: ValueListenableBuilder<double>(
        valueListenable: _offset,
        builder: (context, offset, child) => Transform.translate(
          offset: Offset(-offset, 0),
          child: child,
        ),
        child: RepaintBoundary(child: content),
      ),
    );
  }

  Widget _chipLayer(
    List<Widget> strips,
    double collapse,
    double height, {
    required bool scrolls,
  }) {
    const border = TaskaraMetrics.calendarWeekRowBorderWidth;

    return Padding(
      padding: EdgeInsets.only(
        left: border +
            TaskaraMetrics.calendarWeekRowPadding.left +
            _columnWidth(collapse) +
            TaskaraMetrics.calendarWeekColumnGap,
        right: border + TaskaraMetrics.calendarWeekRowPadding.right,
      ),
      child: _Fade(
        left: TaskaraMetrics.calendarWeekFadeLeft * collapse,
        // Rows that all fit have nothing further on to fade into.
        right: scrolls ? TaskaraMetrics.calendarWeekFadeRight : 0,
        child: ClipRect(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, strip) in strips.indexed) ...[
                if (index > 0)
                  const SizedBox(height: TaskaraMetrics.calendarWeekRowSpacing),
                SizedBox(
                  height: height,
                  child: Center(
                    child: SizedBox(
                      height: TaskaraMetrics.calendarChipHeight,
                      width: double.infinity,
                      child: strip,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Fades its child out over [left] pixels at the left edge and [right] at the
/// right, as a CSS mask would.
class _Fade extends StatelessWidget {
  const _Fade({required this.left, required this.right, required this.child});

  final double left;
  final double right;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (left <= 0 && right <= 0) return child;

    // Only the alpha of these counts.
    const opaque = TaskaraAccents.heroText;
    final clear = opaque.withValues(alpha: 0);

    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => LinearGradient(
        colors: [if (left > 0) clear, opaque, opaque, clear],
        stops: [
          if (left > 0) 0,
          clampDouble(left / bounds.width, 0, 1),
          clampDouble(1 - right / bounds.width, 0, 1),
          1,
        ],
      ).createShader(bounds),
      child: child,
    );
  }
}

/// A row without its chips: today's tinted band, the date on the left and the
/// line under the row.
class _RowFrame extends StatelessWidget {
  const _RowFrame({
    required this.day,
    required this.today,
    required this.size,
    required this.collapse,
    required this.divider,
    required this.onTap,
  });

  final CalendarDay day;
  final DateTime today;
  final Size size;
  final double collapse;
  final bool divider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final isToday = day.date == today;
    final (begin, end) = heroGradientLine(
      TaskaraTokens.allDayGradientAngle,
      size,
    );
    final column = _WeekRowsState._columnWidth(collapse);
    final tasks = switch (day.totalCount) {
      0 => 'no tasks',
      1 => '1 task',
      final n => '$n tasks',
    };

    return Container(
      height: size.height,
      decoration: BoxDecoration(
        gradient: isToday
            ? LinearGradient(
                begin: begin,
                end: end,
                colors: [tokens.allDayTop, tokens.allDayBottom],
              )
            : null,
        borderRadius: BorderRadius.circular(
          TaskaraMetrics.calendarWeekRowRadius,
        ),
        border: Border.all(
          color: isToday
              ? tokens.chipind
              : tokens.chipind.withValues(alpha: 0),
          width: TaskaraMetrics.calendarWeekRowBorderWidth,
        ),
      ),
      child: Stack(
        // The divider lies on the row's lower border.
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: TaskaraMetrics.calendarWeekRowPadding.left +
                column +
                TaskaraMetrics.calendarWeekColumnGap,
            child: Semantics(
              button: true,
              label: '${DateFormat('EEEE, d MMMM').format(day.date)}, '
                  '${isToday ? 'today, ' : ''}$tasks',
              onTap: onTap,
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTap,
                child: Padding(
                  padding: EdgeInsets.only(
                    left: TaskaraMetrics.calendarWeekRowPadding.left,
                    right: TaskaraMetrics.calendarWeekColumnGap,
                  ),
                  child: _date(tokens, isToday),
                ),
              ),
            ),
          ),
          if (divider)
            Positioned(
              left: lerpDouble(
                TaskaraMetrics.calendarWeekDividerLeft,
                TaskaraMetrics.calendarWeekDividerNarrowLeft,
                collapse,
              ),
              right: TaskaraMetrics.calendarWeekDividerRight,
              bottom: -TaskaraMetrics.calendarWeekDividerHeight,
              height: TaskaraMetrics.calendarWeekDividerHeight,
              child: ColoredBox(color: tokens.btnline),
            ),
        ],
      ),
    );
  }

  /// The weekday over the date's circle. The weekday goes as the column
  /// narrows.
  Widget _date(TaskaraTokens tokens, bool isToday) {
    final past = day.date.isBefore(today);
    final shown = 1 - collapse;
    final weekday = isToday ? tokens.indt : tokens.mut2;
    final circle = _WeekRowsState._circleSize(collapse);

    final Color number;
    if (isToday) {
      number = TaskaraAccents.heroText;
    } else if (past) {
      number = tokens.mut2;
    } else {
      number = tokens.ink;
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (shown > 0) ...[
          ClipRect(
            child: Align(
              heightFactor: shown,
              child: Text(
                DateFormat('EEE').format(day.date),
                maxLines: 1,
                softWrap: false,
                style: (isToday
                        ? TaskaraText.calendarRowWeekdayToday
                        : TaskaraText.calendarCaption)
                    .copyWith(
                  color: weekday.withValues(alpha: weekday.a * shown),
                ),
              ),
            ),
          ),
          SizedBox(height: TaskaraMetrics.calendarWeekColumnLineGap * shown),
        ],
        Container(
          width: circle,
          height: circle,
          alignment: Alignment.center,
          decoration: isToday
              ? BoxDecoration(
                  color: tokens.ind,
                  shape: BoxShape.circle,
                  boxShadow: [
                    for (final shadow in TaskaraMetrics.calendarDayShadow)
                      taskaraShadow(
                        x: shadow.offset.dx,
                        y: shadow.offset.dy,
                        blur: shadow.blurRadius, // the CSS blur value
                        color: shadow.color,
                      ),
                  ],
                )
              : null,
          child: Text(
            '${day.date.day}',
            maxLines: 1,
            softWrap: false,
            style: TaskaraText.calendarRowNumber.copyWith(
              color: number,
              fontSize: lerpDouble(
                TaskaraText.calendarRowNumber.fontSize,
                TaskaraMetrics.calendarWeekSmallNumberSize,
                collapse,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The line under a chip's title.
String _chipLine(CalendarEntry entry) {
  if (entry.isEvent) return eventTimeText(entry);
  if (entry.isOverdue) return 'Overdue';
  final start = entry.start;
  if (entry.isAllDay || start == null) return 'All day';
  return DateFormat('HH:mm').format(start.toLocal());
}

/// One task: its category's art, its title and its time. A tap opens it, or
/// the real task of a repeat that has none of its own yet. An event's is tinted
/// with its category's colour.
class _Chip extends StatelessWidget {
  const _Chip({
    super.key,
    required this.entry,
    required this.category,
    required this.width,
  });

  final CalendarEntry entry;
  final Category? category;
  final double width;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final isEvent = entry.isEvent;
    final art = isEvent
        ? eventArtFor(category, tokens)
        : categoryArtFor(category, fallback: tokens.indt);
    final done = entry.isDone && !isEvent;
    final title = entry.task.title;
    final line = _chipLine(entry);
    void open() => TaskDetailScreen.show(context, entry.task.id);

    var titleStyle = TaskaraText.calendarChipTitle.copyWith(color: tokens.ink);
    if (done) {
      titleStyle = titleStyle.copyWith(
        decoration: TextDecoration.lineThrough,
        decorationColor: tokens.ink,
        decorationThickness: TaskaraMetrics.calendarChipStrikeThickness,
      );
    }

    final lines = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: titleStyle,
        ),
        const SizedBox(height: TaskaraMetrics.calendarChipLineGap),
        Text(
          line,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: TaskaraText.calendarCaption.copyWith(
            color: entry.isOverdue ? tokens.red : tokens.mut2,
          ),
        ),
      ],
    );

    final chip = Container(
      width: width,
      height: TaskaraMetrics.calendarChipHeight,
      padding: TaskaraMetrics.calendarChipPadding,
      decoration: isEvent
          ? eventTint(
              tokens,
              art.color,
              radius: TaskaraMetrics.calendarChipRadius,
            )
          : BoxDecoration(
              color: tokens.thumb,
              borderRadius: BorderRadius.circular(
                TaskaraMetrics.calendarChipRadius,
              ),
              boxShadow: taskaraTileShadows(tokens),
            ),
      child: Row(
        children: [
          SizedBox(
            width: TaskaraMetrics.calendarChipArtWidth,
            height: TaskaraMetrics.calendarChipArtHeight,
            // The Day view's art, shrunk into the box.
            child: FittedBox(
              alignment: Alignment.topLeft,
              child: CategoryArt(kind: art.kind, color: art.color),
            ),
          ),
          const SizedBox(width: TaskaraMetrics.calendarChipArtGap),
          Expanded(
            child: done
                ? Opacity(
                    opacity: TaskaraMetrics.motionCompleteDimOpacity,
                    child: lines,
                  )
                : lines,
          ),
        ],
      ),
    );

    return Semantics(
      button: true,
      label: '$title, $line${done ? ', done' : ''}',
      onTap: open,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: open,
        child: entry.isEvent ? EventFade(entry: entry, child: chip) : chip,
      ),
    );
  }
}

/// Settles a release on one of the stops: the nearest to where the scroll would
/// have come to rest.
class _ChipPhysics extends ScrollPhysics {
  const _ChipPhysics(this.stops, {super.parent});

  /// Read when needed: the position keeps its physics as the tasks change.
  final ValueGetter<List<double>> stops;

  @override
  _ChipPhysics applyTo(ScrollPhysics? ancestor) =>
      _ChipPhysics(stops, parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (position.outOfRange) {
      return super.createBallisticSimulation(position, velocity);
    }
    final coasting = super.createBallisticSimulation(position, velocity);
    final rest = coasting?.x(double.infinity) ?? position.pixels;

    var target = position.pixels;
    var nearest = double.infinity;
    for (final stop in stops()) {
      final distance = (stop - rest).abs();
      if (distance < nearest) {
        nearest = distance;
        target = stop;
      }
    }
    target = clampDouble(
      target,
      position.minScrollExtent,
      position.maxScrollExtent,
    );

    final tolerance = toleranceFor(position);
    if ((target - position.pixels).abs() < tolerance.distance) return null;
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      target,
      velocity,
      tolerance: tolerance,
    );
  }

  @override
  bool get allowImplicitScrolling => false;
}

/// Tells [position] how far the rows can scroll. Its child does not move: the
/// chips inside follow the position themselves.
class _SidewaysViewport extends SingleChildRenderObjectWidget {
  const _SidewaysViewport({
    required this.position,
    required this.viewport,
    required this.maxExtent,
    required super.child,
  });

  final ViewportOffset position;
  final double viewport;
  final double maxExtent;

  @override
  _RenderSidewaysViewport createRenderObject(BuildContext context) =>
      _RenderSidewaysViewport(position, viewport, maxExtent);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSidewaysViewport renderObject,
  ) {
    renderObject.update(position, viewport, maxExtent);
  }
}

class _RenderSidewaysViewport extends RenderProxyBox {
  _RenderSidewaysViewport(this._position, this._viewport, this._maxExtent);

  ViewportOffset _position;
  double _viewport;
  double _maxExtent;

  void update(ViewportOffset position, double viewport, double maxExtent) {
    if (position == _position &&
        viewport == _viewport &&
        maxExtent == _maxExtent) {
      return;
    }
    _position = position;
    _viewport = viewport;
    _maxExtent = maxExtent;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    super.performLayout();
    _position.applyViewportDimension(_viewport);
    // False means the position corrected itself and wants telling again.
    if (!_position.applyContentDimensions(0, _maxExtent)) {
      _position.applyContentDimensions(0, _maxExtent);
    }
  }
}
