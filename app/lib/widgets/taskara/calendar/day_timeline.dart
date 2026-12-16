import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
// Only the formatter: intl has a TextDirection of its own.
import 'package:intl/intl.dart' show DateFormat;

import '../../../models/calendar_data.dart';
import '../../../models/category.dart';
import '../../../models/task.dart';
import '../../../providers/task_providers.dart';
import '../../../screens/task/task_detail_screen.dart';
import '../../../theme/taskara_metrics.dart';
import '../../../theme/taskara_text.dart';
import '../../../theme/taskara_tokens.dart';
import '../complete_circle.dart';
import '../hero/hero_carousel.dart' show heroGradientLine;
import '../task_tiles.dart' show taskaraTileShadows;
import 'category_art.dart';

/// A time as the dashboard's rows write it.
String _time(DateTime time) => DateFormat('HH:mm').format(time.toLocal());

/// "45m", "1h", "1h 30m": what a tall tile says, and the time line of another
/// tile from an hour up.
String _durationLabel(int minutes) {
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  if (hours == 0) return '${rest}m';
  return rest == 0 ? '${hours}h' : '${hours}h ${rest}m';
}

/// One day's entries: the all-day band, then the timed ones in order along a
/// line, with the "now" row among them when the day is today.
class DayTimeline extends StatelessWidget {
  const DayTimeline({
    super.key,
    required this.day,
    required this.categories,
    required this.now,
  });

  final CalendarDay day;

  /// The live categories, by id.
  final Map<String, Category> categories;

  /// The current time.
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final allDay = [
      for (final entry in day.entries)
        if (_inBand(entry)) entry,
    ];
    final timeline = _timeline();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (allDay.isNotEmpty)
          _AllDayBand(
            key: const ValueKey('all-day'),
            entries: allDay,
            categories: categories,
          ),
        if (allDay.isNotEmpty && timeline.isNotEmpty)
          const SizedBox(
            key: ValueKey('all-day-gap'),
            height: TaskaraMetrics.calendarAllDayBottomGap,
          ),
        ...timeline,
      ],
    );
  }

  /// Whether [entry] is in the all-day band, as every day of an event over
  /// several days is.
  static bool _inBand(CalendarEntry entry) =>
      entry.isAllDay || entry.spanDays > 1;

  /// The timed rows, each carrying its own stretch of the connecting line.
  List<Widget> _timeline() {
    final timed = [
      for (final entry in day.entries)
        if (!_inBand(entry)) entry,
    ];
    final today = DateUtils.dateOnly(now);
    // The now row goes after every entry that has started.
    final nowAt = day.date == today
        ? timed.where((entry) => !entry.start!.isAfter(now)).length
        : null;
    // An open task of today's, from its start until its end.
    bool running(CalendarEntry entry) =>
        day.date == today &&
        !entry.isProjected &&
        !entry.isDone &&
        (entry.task.durationMins ?? 0) > 0 &&
        entry.end != null &&
        !entry.start!.isAfter(now) &&
        now.isBefore(entry.end!);

    // An event of today's, from its start until its end.
    bool happening(CalendarEntry entry) =>
        day.date == today &&
        !entry.start!.isAfter(now) &&
        (entry.task.endAt?.isAfter(now) ?? false);

    final rows = <(Key, Widget)>[
      for (final entry in timed)
        (
          ValueKey((entry.task.id, entry.date, entry.isProjected)),
          entry.isEvent
              ? _EventRow(
                  entry: entry,
                  category: categories[entry.task.categoryId],
                  happening: happening(entry),
                )
              : _TimedRow(
                  entry: entry,
                  category: categories[entry.task.categoryId],
                  running: running(entry),
                ),
        ),
    ];
    if (nowAt != null) {
      rows.insert(nowAt, (const ValueKey('now'), _NowRow(now: now)));
    }

    // Solid up to now: the whole of a past day, none of a later one.
    bool solid(int index) =>
        nowAt != null ? index <= nowAt : day.date.isBefore(today);

    return [
      for (final (index, (key, row)) in rows.indexed)
        _Linked(
          key: key,
          first: index == 0,
          last: index == rows.length - 1,
          // The space above the first row after now is still solid.
          solidAbove: index > 0 && solid(index - 1),
          solid: solid(index),
          child: row,
        ),
    ];
  }
}

// ── Connecting line ─────────────────────────────────────────────────────────

/// A row with the space above it, and the part of the connecting line that
/// runs behind both.
class _Linked extends StatelessWidget {
  const _Linked({
    super.key,
    required this.first,
    required this.last,
    required this.solidAbove,
    required this.solid,
    required this.child,
  });

  final bool first;
  final bool last;

  /// Whether the line is solid in the space above the row, and behind it.
  final bool solidAbove;
  final bool solid;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final space = first ? 0.0 : TaskaraMetrics.calendarRowSpacing;

    return CustomPaint(
      painter: _LinePainter(
        solidColor: tokens.indt.withValues(
          alpha: TaskaraMetrics.calendarLineOpacity,
        ),
        dashColor: tokens.tline,
        space: space,
        first: first,
        last: last,
        solidAbove: solidAbove,
        solid: solid,
      ),
      child: Padding(
        padding: EdgeInsets.only(top: space),
        child: child,
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  const _LinePainter({
    required this.solidColor,
    required this.dashColor,
    required this.space,
    required this.first,
    required this.last,
    required this.solidAbove,
    required this.solid,
  });

  /// Under the middle of the tiles.
  static const double _centre = TaskaraMetrics.calendarTimeColumnWidth +
      TaskaraMetrics.calendarRowGap +
      TaskaraMetrics.rowTileSize / 2;

  final Color solidColor;
  final Color dashColor;
  final double space;
  final bool first;
  final bool last;
  final bool solidAbove;
  final bool solid;

  @override
  void paint(Canvas canvas, Size size) {
    final top = first ? TaskaraMetrics.calendarLineEndInset : 0.0;
    final bottom =
        size.height - (last ? TaskaraMetrics.calendarLineEndInset : 0);

    // Not anti-aliased: one row's stretch has to meet the next without a seam.
    void stretch(double from, double to, bool isSolid) {
      if (to <= from) return;
      final paint = Paint()
        ..isAntiAlias = false
        ..color = isSolid ? solidColor : dashColor;
      const half = TaskaraMetrics.calendarLineWidth / 2;
      final dash = isSolid ? to - from : TaskaraMetrics.calendarDashLength;
      for (var y = from;
          y < to;
          y += dash + TaskaraMetrics.calendarDashGap) {
        canvas.drawRect(
          Rect.fromLTRB(
            _centre - half,
            y,
            _centre + half,
            math.min(y + dash, to),
          ),
          paint,
        );
      }
    }

    stretch(top, math.min(space, bottom), solidAbove);
    stretch(math.max(space, top), bottom, solid);
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.solidColor != solidColor ||
      old.dashColor != dashColor ||
      old.space != space ||
      old.first != first ||
      old.last != last ||
      old.solidAbove != solidAbove ||
      old.solid != solid;
}

/// The current time, a dot on the line and a fading rule.
class _NowRow extends StatelessWidget {
  const _NowRow({required this.now});

  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Semantics(
      label: 'Now, ${_time(now)}',
      excludeSemantics: true,
      child: Row(
        children: [
          SizedBox(
            width: TaskaraMetrics.calendarTimeColumnWidth,
            child: Text(
              _time(now),
              textAlign: TextAlign.right,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
              style:
                  TaskaraText.calendarNowLabel.copyWith(color: tokens.indt),
            ),
          ),
          const SizedBox(width: TaskaraMetrics.calendarRowGap),
          SizedBox(
            width: TaskaraMetrics.rowTileSize,
            child: Center(
              child: Container(
                width: TaskaraMetrics.calendarNowDotSize,
                height: TaskaraMetrics.calendarNowDotSize,
                decoration: BoxDecoration(
                  color: tokens.indt,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: tokens.chipind,
                      spreadRadius: TaskaraMetrics.calendarNowRingWidth,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(
            width: TaskaraMetrics.calendarRowGap +
                TaskaraMetrics.calendarTextInset,
          ),
          Expanded(
            child: Container(
              height: TaskaraMetrics.calendarNowLineHeight,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(
                  TaskaraMetrics.calendarNowLineHeight / 2,
                ),
                gradient: LinearGradient(
                  colors: [tokens.indt, tokens.indt.withValues(alpha: 0)],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Completing ──────────────────────────────────────────────────────────────

/// What a row builds from: [struck] runs from 0 to 1 as it is struck out,
/// [circle] is its trailing control and [onTap] opens its task.
typedef EntryRowBuilder = Widget Function(
  BuildContext context,
  Animation<double> struck,
  Widget circle,
  VoidCallback? onTap,
);

/// The circle and the state of one entry's row, in the Day view and in the
/// Month view's day card.
///
/// Tapping the circle of an open task fills it with green and bounces it, then
/// strikes the title while the text dims, and only then marks the task done.
/// The row stays where it is. A done task's circle does nothing, and nor does
/// a projected repeat's, which has no task of its own to complete.
class CompletableEntry extends ConsumerStatefulWidget {
  const CompletableEntry({
    super.key,
    required this.entry,
    required this.builder,
  });

  final CalendarEntry entry;
  final EntryRowBuilder builder;

  @override
  ConsumerState<CompletableEntry> createState() => _CompletableState();
}

class _CompletableState extends ConsumerState<CompletableEntry>
    with SingleTickerProviderStateMixin {
  static const int _totalMs = TaskaraMetrics.motionCompleteCircleMs +
      TaskaraMetrics.motionCompleteStrikeMs;

  late final AnimationController _sequence = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _totalMs),
  );

  late final CurvedAnimation _circle = CurvedAnimation(
    parent: _sequence,
    curve: const Interval(0, TaskaraMetrics.motionCompleteCircleMs / _totalMs),
  );

  late final CurvedAnimation _strike = CurvedAnimation(
    parent: _sequence,
    curve: const Interval(
      TaskaraMetrics.motionCompleteCircleMs / _totalMs,
      1,
      curve: Curves.easeOut,
    ),
  );

  /// Set from the first tap, until the row is back after a failure.
  bool _completing = false;

  @override
  void didUpdateWidget(CompletableEntry old) {
    super.didUpdateWidget(old);
    // Reopened from the task sheet: back to an open row.
    if (old.entry.isDone && !widget.entry.isDone) {
      _sequence.value = 0;
      _completing = false;
    }
  }

  @override
  void dispose() {
    _circle.dispose();
    _strike.dispose();
    _sequence.dispose();
    super.dispose();
  }

  Future<void> _complete() async {
    if (_completing) return;
    setState(() => _completing = true);

    // Taken now: the row may be gone by the time the task is saved.
    final notifier = ref.read(taskNotifierProvider.notifier);
    // Only the id leaves this entry: its task has no tags or subtasks, so it
    // must never be saved back.
    final id = widget.entry.task.id;

    if (!MediaQuery.disableAnimationsOf(context)) {
      try {
        await _sequence.forward().orCancel;
      } on TickerCanceled {
        // The row left the screen part-way. The task is still done.
      }
    }

    try {
      await notifier.updateStatus(id, 'done');
    } catch (_) {
      if (!mounted) return;
      // Quickly back to how it was.
      await _sequence.animateBack(
        0,
        duration: const Duration(
          milliseconds: TaskaraMetrics.motionCompleteFoldMs,
        ),
      );
      if (mounted) setState(() => _completing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final entry = widget.entry;
    final animate = !MediaQuery.disableAnimationsOf(context);

    final Widget circle;
    final Animation<double> struck;
    if (entry.isDone) {
      circle = const _Inert(label: 'Done', child: _DoneCircle());
      struck = kAlwaysCompleteAnimation;
    } else if (entry.isProjected) {
      circle = _Inert(
        label: 'Not open yet',
        child: Opacity(
          opacity: TaskaraMetrics.calendarProjectedOpacity,
          child: CompleteCircle(color: tokens.amb, onTap: () {}),
        ),
      );
      struck = kAlwaysDismissedAnimation;
    } else {
      circle = CompleteCircle(
        color: tokens.amb,
        doneColor: TaskaraAccents.green,
        fill: animate ? _circle : null,
        onTap: _complete,
      );
      struck = animate ? _strike : kAlwaysDismissedAnimation;
    }

    return widget.builder(
      context,
      struck,
      circle,
      // Closed to taps only while the sequence runs.
      _completing && !entry.isDone
          ? null
          : () => TaskDetailScreen.show(context, entry.task.id),
    );
  }
}

/// A circle that does nothing: it takes its own taps, so they do not open the
/// task either.
class _Inert extends StatelessWidget {
  const _Inert({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      enabled: false,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {},
        child: IgnorePointer(child: child),
      ),
    );
  }
}

/// A done task's circle: solid green with a white tick.
class _DoneCircle extends StatelessWidget {
  const _DoneCircle();

  static const String _tick = '<svg viewBox="0 0 24 24" fill="none" '
      'stroke="currentColor" stroke-width="3.2" stroke-linecap="round" '
      'stroke-linejoin="round"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>';

  @override
  Widget build(BuildContext context) {
    return Container(
      width: TaskaraMetrics.completeCircleSize,
      height: TaskaraMetrics.completeCircleSize,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: TaskaraAccents.green,
        shape: BoxShape.circle,
      ),
      child: SvgPicture.string(
        _tick,
        width: TaskaraMetrics.completeCircleTickSize,
        height: TaskaraMetrics.completeCircleTickSize,
        theme: const SvgTheme(currentColor: TaskaraAccents.heroText),
      ),
    );
  }
}

/// The lines beside a tile, dimmed as [struck] goes from 0 to 1.
class EntryLines extends StatelessWidget {
  const EntryLines({
    super.key,
    required this.struck,
    required this.title,
    this.titleSpan,
    this.above,
    this.category,
    this.below,
    this.titleStyle = TaskaraText.rowTitle,
    this.strikeThickness = TaskaraMetrics.calendarStrikeThickness,
  });

  final Animation<double> struck;

  /// The line above the title: a time, or "All day". Null leaves it out.
  final Widget? above;

  final String title;

  /// The title as rich text, shown in place of [title]; its words must be the
  /// same.
  final InlineSpan? titleSpan;

  /// Null leaves the line under the title out.
  final String? category;

  /// A line of any kind under the title, where [category] is not enough.
  final Widget? below;

  /// Without a colour: the title is drawn, and struck, in ink.
  final TextStyle titleStyle;

  /// The strike, as a multiple of Figtree's own thickness (0.05 em).
  final double strikeThickness;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final category = this.category;
    final above = this.above;
    final below = this.below;

    return AnimatedBuilder(
      animation: struck,
      builder: (context, _) => Opacity(
        opacity: 1 - (1 - TaskaraMetrics.motionCompleteDimOpacity) * struck.value,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (above != null) ...[
              above,
              const SizedBox(height: TaskaraMetrics.taskRowLineGap),
            ],
            _title(tokens, struck.value),
            if (category != null) ...[
              const SizedBox(height: TaskaraMetrics.taskRowLineGap),
              Text(
                category,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TaskaraText.meta.copyWith(color: tokens.mut2),
              ),
            ],
            if (below != null) ...[
              const SizedBox(height: TaskaraMetrics.taskRowLineGap),
              below,
            ],
          ],
        ),
      ),
    );
  }

  /// The title, struck through from the left over [struck] of its width.
  Widget _title(TaskaraTokens tokens, double struck) {
    final style = titleStyle.copyWith(color: tokens.ink);

    Widget line(TextStyle style) => Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        );

    final titleSpan = this.titleSpan;
    final shown = titleSpan == null
        ? line(style)
        : Text.rich(
            titleSpan,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          );
    if (struck <= 0) return shown;

    return Stack(
      children: [
        shown,
        Positioned(
          left: 0,
          top: 0,
          right: 0,
          child: ExcludeSemantics(
            // Loose again, so the copy is cut off where the title is.
            child: Align(
              alignment: Alignment.centerLeft,
              child: ClipRect(
                child: Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: struck,
                  // Clear text: only its strike-through shows.
                  child: line(
                    style.copyWith(
                      color: tokens.ink.withValues(alpha: 0),
                      decoration: TextDecoration.lineThrough,
                      decorationColor: tokens.ink,
                      decorationThickness: strikeThickness,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ── All-day band ────────────────────────────────────────────────────────────

/// A CSS gradient: its line depends on the shape of what it fills.
class _CssGradient extends LinearGradient {
  const _CssGradient({required this.degrees, required super.colors});

  final double degrees;

  @override
  Shader createShader(Rect rect, {TextDirection? textDirection}) {
    final (begin, end) = heroGradientLine(degrees, rect.size);
    return LinearGradient(begin: begin, end: end, colors: colors)
        .createShader(rect, textDirection: textDirection);
  }
}

/// The tinted band of the day's all-day tasks and events, one row each.
class _AllDayBand extends StatelessWidget {
  const _AllDayBand({
    super.key,
    required this.entries,
    required this.categories,
  });

  final List<CalendarEntry> entries;
  final Map<String, Category> categories;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Container(
      margin: const EdgeInsets.only(left: TaskaraMetrics.calendarAllDayInset),
      padding: TaskaraMetrics.calendarAllDayPadding,
      decoration: BoxDecoration(
        gradient: _CssGradient(
          degrees: TaskaraTokens.allDayGradientAngle,
          colors: [tokens.allDayTop, tokens.allDayBottom],
        ),
        borderRadius: BorderRadius.circular(
          TaskaraMetrics.calendarAllDayRadius,
        ),
        border: Border.all(
          color: tokens.chipind,
          width: TaskaraMetrics.calendarAllDayBorderWidth,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, entry) in entries.indexed)
            Padding(
              key: ValueKey((entry.task.id, entry.date, entry.isProjected)),
              padding: EdgeInsets.only(
                top: index == 0 ? 0 : TaskaraMetrics.calendarAllDayRowGap,
              ),
              child: entry.isEvent
                  ? _AllDayEventRow(
                      entry: entry,
                      category: categories[entry.task.categoryId],
                    )
                  : _AllDayRow(
                      entry: entry,
                      category: categories[entry.task.categoryId],
                    ),
            ),
        ],
      ),
    );
  }
}

class _AllDayRow extends StatelessWidget {
  const _AllDayRow({required this.entry, required this.category});

  final CalendarEntry entry;
  final Category? category;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return CompletableEntry(
      entry: entry,
      builder: (context, struck, circle, onTap) => Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(
            TaskaraMetrics.calendarSunTileRadius,
          ),
          child: Row(
            children: [
              AllDaySunTile(color: tokens.indt),
              const SizedBox(width: TaskaraMetrics.calendarAllDayGap),
              Expanded(
                child: EntryLines(
                  struck: struck,
                  above: RepeatingLine(
                    text: 'All day',
                    style: TaskaraText.calendarAllDayLabel
                        .copyWith(color: tokens.indt),
                    repeats: entry.isRecurring,
                  ),
                  title: entry.task.title,
                  category: category?.name,
                ),
              ),
              const SizedBox(width: TaskaraMetrics.calendarAllDayGap),
              circle,
            ],
          ),
        ),
      ),
    );
  }
}

/// An event in the band, with its category's tile where a task has the sun.
class _AllDayEventRow extends StatelessWidget {
  const _AllDayEventRow({required this.entry, required this.category});

  final CalendarEntry entry;
  final Category? category;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final art = categoryArtFor(category, fallback: tokens.indt);

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => TaskDetailScreen.show(context, entry.task.id),
        borderRadius: BorderRadius.circular(
          TaskaraMetrics.calendarSunTileRadius,
        ),
        child: EventFade(
          entry: entry,
          child: Row(
            children: [
              Container(
                width: TaskaraMetrics.calendarSunTileSize,
                height: TaskaraMetrics.calendarSunTileSize,
                alignment: Alignment.center,
                decoration: eventTint(
                  tokens,
                  art.color,
                  radius: TaskaraMetrics.calendarSunTileRadius,
                ),
                child: CategoryArt(kind: art.kind, color: art.color),
              ),
              const SizedBox(width: TaskaraMetrics.calendarAllDayGap),
              Expanded(
                child: EventLines(
                  entry: entry,
                  above: RepeatingLine(
                    text: eventTimeText(entry),
                    style: TaskaraText.calendarAllDayLabel
                        .copyWith(color: tokens.indt),
                    repeats: entry.isRecurring,
                  ),
                  category: category?.name,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// [child], which is how [entry]'s event is drawn, faded as a whole once the
/// event is over.
class EventFade extends StatelessWidget {
  const EventFade({super.key, required this.entry, required this.child});

  final CalendarEntry entry;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: entry.isEnded ? TaskaraMetrics.eventEndedOpacity : 1,
      child: child,
    );
  }
}

/// The lines beside an event's tile: a task's, but never struck. They fade with
/// the rest of the event: see [EventFade].
class EventLines extends StatelessWidget {
  const EventLines({
    super.key,
    required this.entry,
    this.titleSpan,
    this.above,
    this.category,
    this.below,
    this.titleStyle = TaskaraText.rowTitle,
  });

  final CalendarEntry entry;

  /// These five as in [EntryLines].
  final InlineSpan? titleSpan;
  final Widget? above;
  final String? category;
  final Widget? below;
  final TextStyle titleStyle;

  @override
  Widget build(BuildContext context) {
    return EntryLines(
      struck: kAlwaysDismissedAnimation,
      above: above,
      title: entry.task.title,
      titleSpan: titleSpan,
      category: category,
      below: below,
      titleStyle: titleStyle,
    );
  }
}

// ── Timed rows ──────────────────────────────────────────────────────────────

/// A line beside a tile, with the repeat mark after it for a repeating task.
class RepeatingLine extends StatelessWidget {
  const RepeatingLine({
    super.key,
    required this.text,
    required this.style,
    required this.repeats,
  });

  static const String _loop = '<svg viewBox="0 0 24 24" fill="none" '
      'stroke="currentColor" '
      'stroke-width="${TaskaraMetrics.calendarRepeatStroke}" '
      'stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M17 2l3 3-3 3"/><path d="M4 11V9a4 4 0 014-4h12"/>'
      '<path d="M7 22l-3-3 3-3"/><path d="M20 13v2a4 4 0 01-4 4H4"/></svg>';

  final String text;
  final TextStyle style;
  final bool repeats;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        text: text,
        children: [
          if (repeats)
            WidgetSpan(
              // Its box ends on the baseline; the art hangs a little below.
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: Padding(
                padding: const EdgeInsets.only(
                  left: TaskaraMetrics.calendarRepeatGap,
                ),
                child: SizedBox(
                  width: TaskaraMetrics.calendarRepeatSize,
                  height: TaskaraMetrics.calendarRepeatSize -
                      TaskaraMetrics.calendarRepeatDrop,
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    minHeight: TaskaraMetrics.calendarRepeatSize,
                    maxHeight: TaskaraMetrics.calendarRepeatSize,
                    child: SvgPicture.string(
                      _loop,
                      width: TaskaraMetrics.calendarRepeatSize,
                      height: TaskaraMetrics.calendarRepeatSize,
                      theme: SvgTheme(currentColor: style.color!),
                      semanticsLabel: 'Repeats',
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }
}

/// One timed task: its time, its tile on the line, its text and its circle.
///
/// A tile grows tall only while its task is running now: it then has the
/// duration in it, and its end time under its start.
class _TimedRow extends StatelessWidget {
  const _TimedRow({
    required this.entry,
    required this.category,
    required this.running,
  });

  final CalendarEntry entry;
  final Category? category;

  /// Whether the task is on at this moment.
  final bool running;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final start = entry.start!;
    // No duration, or none to speak of.
    final minutes = switch (entry.task.durationMins) {
      final m? when m > 0 => m,
      _ => null,
    };
    final tall = minutes != null && running;
    final height = tall
        ? (TaskaraMetrics.calendarTallBase +
                TaskaraMetrics.calendarTallPerMinute * minutes)
            .clamp(
            TaskaraMetrics.calendarTallMin,
            TaskaraMetrics.calendarTallMax,
          )
        : TaskaraMetrics.rowTileSize;
    final line = tall
        ? '${_time(start)} – ${_time(entry.end!)}'
        : minutes == null
            ? _time(start)
            : minutes < 60
                ? '${_time(start)} · $minutes min'
                : '${_time(start)} · ${_durationLabel(minutes)}';
    final art = categoryArtFor(category, fallback: tokens.indt);

    return CompletableEntry(
      entry: entry,
      builder: (context, struck, circle, onTap) => Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(TaskaraMetrics.radiusRowTile),
          child: Row(
            children: [
              _TimeColumn(
                height: height,
                start: _time(start),
                end: tall ? _time(entry.end!) : null,
              ),
              const SizedBox(width: TaskaraMetrics.calendarRowGap),
              _Tile(
                height: height,
                color: art.color,
                art: CategoryArt(kind: art.kind, color: art.color),
                duration: tall ? _durationLabel(minutes) : null,
              ),
              const SizedBox(
                width: TaskaraMetrics.calendarRowGap +
                    TaskaraMetrics.calendarTextInset,
              ),
              Expanded(
                child: EntryLines(
                  struck: struck,
                  above: RepeatingLine(
                    text: line,
                    style: TaskaraText.meta.copyWith(color: tokens.mut2),
                    repeats: entry.isRecurring,
                  ),
                  title: entry.task.title,
                  category: category?.name,
                ),
              ),
              const SizedBox(width: TaskaraMetrics.calendarRowGap),
              circle,
            ],
          ),
        ),
      ),
    );
  }
}

/// "Category · Location" of [event], without whichever is missing; null with
/// neither.
String? eventPlaceText(Task event, Category? category) {
  final name = category?.name;
  final location = event.location?.trim() ?? '';
  final parts = [
    if (name != null) name,
    if (location.isNotEmpty) location,
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// One timed event: its time, its tinted tile on the line and its text. It has
/// no circle, as an event is never ticked.
///
/// Its tile grows as a task's does, while the event is happening.
class _EventRow extends StatelessWidget {
  const _EventRow({
    required this.entry,
    required this.category,
    required this.happening,
  });

  final CalendarEntry entry;
  final Category? category;

  /// Whether the event is on at this moment.
  final bool happening;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final start = entry.start!;
    final end = happening ? entry.task.endAt!.toLocal() : null;
    final minutes = end?.difference(start).inMinutes;
    final height = minutes == null
        ? TaskaraMetrics.rowTileSize
        : (TaskaraMetrics.calendarTallBase +
                TaskaraMetrics.calendarTallPerMinute * minutes)
            .clamp(
            TaskaraMetrics.calendarTallMin,
            TaskaraMetrics.calendarTallMax,
          );
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => TaskDetailScreen.show(context, entry.task.id),
        borderRadius: BorderRadius.circular(TaskaraMetrics.radiusRowTile),
        child: EventFade(
          entry: entry,
          child: Row(
            children: [
              _TimeColumn(
                height: height,
                start: _time(start),
                end: end == null ? null : _time(end),
              ),
              const SizedBox(width: TaskaraMetrics.calendarRowGap),
              EventTile(
                height: height,
                category: category,
                duration: minutes == null ? null : _durationLabel(minutes),
              ),
              const SizedBox(
                width: TaskaraMetrics.calendarRowGap +
                    TaskaraMetrics.calendarTextInset,
              ),
              Expanded(
                child: EventLines(
                  entry: entry,
                  above: RepeatingLine(
                    text: eventTimeText(entry),
                    style: TaskaraText.meta.copyWith(color: tokens.mut2),
                    repeats: entry.isRecurring,
                  ),
                  category: eventPlaceText(entry.task, category),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// An event in a card of rows, as the Dashboard and Search list it: its tinted
/// tile, its title, category and time, and no circle. A tap opens it.
class EventListRow extends StatelessWidget {
  const EventListRow({
    super.key,
    required this.entry,
    required this.category,
    required this.when,
    this.titleSpan,
  });

  final CalendarEntry entry;

  /// The event's category, when it still exists.
  final Category? category;

  /// The last line.
  final String when;

  /// As in [EntryLines].
  final InlineSpan? titleSpan;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => TaskDetailScreen.show(context, entry.task.id),
        borderRadius: BorderRadius.circular(TaskaraMetrics.radiusRowTile),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            vertical: TaskaraMetrics.taskRowVerticalPadding,
          ),
          child: EventFade(
            entry: entry,
            child: Row(
              children: [
                EventTile(category: category),
                const SizedBox(width: TaskaraMetrics.taskRowGap),
                Expanded(
                  child: EventLines(
                    entry: entry,
                    titleSpan: titleSpan,
                    // As the task rows around it say.
                    category: category?.name ?? 'No category',
                    below: Text(
                      when,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TaskaraText.meta.copyWith(color: tokens.mut2),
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
}

/// An event's tinted tile: its category's art, and in a tall one its length.
class EventTile extends StatelessWidget {
  const EventTile({
    super.key,
    this.height = TaskaraMetrics.rowTileSize,
    required this.category,
    this.duration,
  });

  final double height;
  final Category? category;
  final String? duration;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final art = categoryArtFor(category, fallback: tokens.indt);
    final duration = this.duration;

    return Container(
      width: TaskaraMetrics.rowTileSize,
      height: height,
      decoration: eventTint(
        tokens,
        art.color,
        radius: TaskaraMetrics.radiusRowTile,
      ),
      child: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: TaskaraMetrics.calendarEventArtBoxHeight,
            child: Center(child: CategoryArt(kind: art.kind, color: art.color)),
          ),
          if (duration != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: TaskaraMetrics.calendarEventDurationBottom,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  duration,
                  style: TaskaraText.calendarDurationLabel.copyWith(
                    color: Color.lerp(
                      TaskaraAccents.heroText,
                      art.color,
                      tokens.durationColorShare,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The start time level with the top of the tile, and the end time with its
/// bottom.
class _TimeColumn extends StatelessWidget {
  const _TimeColumn({
    required this.height,
    required this.start,
    required this.end,
  });

  final double height;
  final String start;
  final String? end;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final end = this.end;

    Widget label(String time) => Text(
          time,
          softWrap: false,
          style: TaskaraText.calendarTimeLabel.copyWith(color: tokens.mut2),
        );

    return SizedBox(
      width: TaskaraMetrics.calendarTimeColumnWidth,
      height: height,
      child: Stack(
        // At a large font size a label reaches left of its column.
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: TaskaraMetrics.calendarTimeLabelInset,
            right: 0,
            child: label(start),
          ),
          if (end != null)
            Positioned(
              bottom: TaskaraMetrics.calendarTimeLabelInset,
              right: 0,
              child: label(end),
            ),
        ],
      ),
    );
  }
}

/// A task's tile: the category colour along the top edge, its art under that,
/// and in a tall tile the duration below.
class _Tile extends StatelessWidget {
  const _Tile({
    required this.height,
    required this.color,
    required this.art,
    required this.duration,
  });

  final double height;
  final Color color;
  final Widget art;
  final String? duration;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final duration = this.duration;

    return Container(
      width: TaskaraMetrics.rowTileSize,
      height: height,
      decoration: BoxDecoration(
        // Opaque, so the connecting line stays behind it.
        color: tokens.thumbSolid,
        borderRadius: BorderRadius.circular(TaskaraMetrics.radiusRowTile),
        boxShadow: taskaraTileShadows(tokens),
      ),
      child: CustomPaint(
        painter: _TileEdgePainter(color),
        child: Stack(
          children: [
            Positioned(
              top: TaskaraMetrics.calendarTileEdge,
              left: 0,
              right: 0,
              height: TaskaraMetrics.calendarArtBoxHeight,
              child: Center(child: art),
            ),
            if (duration != null)
              Positioned(
                top: TaskaraMetrics.calendarTileEdge +
                    TaskaraMetrics.calendarDurationTop,
                bottom: TaskaraMetrics.calendarDurationBottomInset,
                left: TaskaraMetrics.calendarDurationSideInset,
                right: TaskaraMetrics.calendarDurationSideInset,
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: color.withValues(
                      alpha: TaskaraMetrics.calendarDurationFillOpacity,
                    ),
                    borderRadius: BorderRadius.circular(
                      TaskaraMetrics.calendarDurationRadius,
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      duration,
                      style: TaskaraText.calendarDurationLabel.copyWith(
                        color: Color.lerp(
                          TaskaraAccents.heroText,
                          color,
                          tokens.durationColorShare,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The coloured top edge, as CSS draws a top border on a rounded box: thickest
/// in the middle and thinning to nothing down the corners.
class _TileEdgePainter extends CustomPainter {
  const _TileEdgePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const radius = TaskaraMetrics.radiusRowTile;
    const edge = TaskaraMetrics.calendarTileEdge;
    const corner = Radius.circular(radius);

    final outer = RRect.fromRectAndRadius(Offset.zero & size, corner);
    final inner = RRect.fromLTRBAndCorners(
      0,
      edge,
      size.width,
      size.height,
      topLeft: const Radius.elliptical(radius, radius - edge),
      topRight: const Radius.elliptical(radius, radius - edge),
      bottomLeft: corner,
      bottomRight: corner,
    );
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRRect(outer),
        Path()..addRRect(inner),
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_TileEdgePainter old) => old.color != color;
}
