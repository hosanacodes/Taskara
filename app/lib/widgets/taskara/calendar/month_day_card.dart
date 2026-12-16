import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
// Only the formatter: intl has a TextDirection of its own.
import 'package:intl/intl.dart' show DateFormat;

import '../../../models/calendar_data.dart';
import '../../../models/category.dart';
import '../../../screens/task/task_detail_screen.dart';
import '../../../theme/taskara_metrics.dart';
import '../../../theme/taskara_text.dart';
import '../../../theme/taskara_tokens.dart';
import '../frosted_card.dart';
import '../task_tiles.dart' show taskaraTileShadows;
import '../taskara_icon_buttons.dart';
import 'category_art.dart';
import 'day_timeline.dart'
    show CompletableEntry, EntryLines, EventFade, EventLines, RepeatingLine;

/// The frosted card under the Month grid: the selected day, an arrow to its Day
/// view, and a row for each of its tasks in the Day view's order.
///
/// The card is as high as its rows. A day without tasks says "Nothing planned"
/// where they would be.
class MonthDayCard extends StatelessWidget {
  const MonthDayCard({
    super.key,
    required this.date,
    required this.entries,
    required this.categories,
    required this.onOpenDay,
  });

  /// The selected day.
  final DateTime date;

  /// Its tasks, all-day ones first and then by time, or null while they load:
  /// the card then has the heading only.
  final List<CalendarEntry>? entries;

  /// The live categories, by id.
  final Map<String, Category> categories;

  /// The arrow was tapped.
  final VoidCallback onOpenDay;

  static const String _arrow = '<svg viewBox="0 0 24 24" fill="none" '
      'stroke="currentColor" stroke-width="2.2" stroke-linecap="round" '
      'stroke-linejoin="round"><path d="M5 12h14M13 6l6 6-6 6"/></svg>';

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final entries = this.entries ?? const <CalendarEntry>[];

    return FrostedCard(
      padding: entries.isEmpty
          ? TaskaraMetrics.calendarMonthCardPadding.copyWith(
              bottom: TaskaraMetrics.calendarMonthCardEmptyBottom,
            )
          : TaskaraMetrics.calendarMonthCardPadding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: TaskaraMetrics.sectionTitleInset,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    DateFormat('EEE d MMM').format(date),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TaskaraText.calendarMonthCardTitle.copyWith(
                      color: tokens.ink,
                    ),
                  ),
                ),
                CardArrowButton(
                  onTap: onOpenDay,
                  // Under the button, which sets the icon's colour.
                  icon: Builder(
                    builder: (context) => SvgPicture.string(
                      _arrow,
                      width: TaskaraMetrics.cardArrowIconSize,
                      height: TaskaraMetrics.cardArrowIconSize,
                      theme: SvgTheme(
                        currentColor: IconTheme.of(context).color!,
                      ),
                      semanticsLabel: 'Open day view',
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (entries.isNotEmpty)
            const SizedBox(height: TaskaraMetrics.calendarMonthListTop),
          // Loaded, and nothing on the day.
          if (this.entries?.isEmpty ?? false)
            Padding(
              // Where a first row's text would start, in line with the
              // heading.
              padding: const EdgeInsets.only(
                left: TaskaraMetrics.sectionTitleInset,
                top: TaskaraMetrics.calendarMonthListTop +
                    TaskaraMetrics.calendarMonthRowPadding,
              ),
              child: Text(
                'Nothing planned',
                style: TaskaraText.calendarNothingPlanned.copyWith(
                  color: tokens.mut2,
                ),
              ),
            ),
          for (final (index, entry) in entries.indexed)
            _MonthRow(
              key: ValueKey((entry.task.id, entry.date, entry.isProjected)),
              entry: entry,
              category: categories[entry.task.categoryId],
              divider: index > 0,
            ),
        ],
      ),
    );
  }
}

/// One task: its tile, its title over one muted line, and its circle. It is
/// completed and opened as a Day view row is. An event has a tinted tile and no
/// circle.
class _MonthRow extends StatelessWidget {
  const _MonthRow({
    super.key,
    required this.entry,
    required this.category,
    required this.divider,
  });

  final CalendarEntry entry;
  final Category? category;

  /// A hairline above the row.
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    final row = entry.isEvent ? _event(context, tokens) : _task(tokens);

    if (!divider) return row;

    return Stack(
      fit: StackFit.passthrough,
      children: [
        row,
        Positioned(
          left: TaskaraMetrics.calendarMonthDividerInset,
          right: 0,
          top: 0,
          height: TaskaraMetrics.sectionDividerHeight,
          child: ColoredBox(color: tokens.btnline),
        ),
      ],
    );
  }

  Widget _event(BuildContext context, TaskaraTokens tokens) {
    final name = category?.name;
    final when = eventTimeText(entry);

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => TaskDetailScreen.show(context, entry.task.id),
        borderRadius: BorderRadius.circular(
          TaskaraMetrics.calendarMonthTileRadius,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            vertical: TaskaraMetrics.calendarMonthRowPadding,
          ),
          child: EventFade(
            entry: entry,
            child: Row(
              children: [
                _tile(tokens),
                const SizedBox(width: TaskaraMetrics.taskRowGap),
                Expanded(
                  child: EventLines(
                    entry: entry,
                    titleStyle: TaskaraText.calendarMonthRowTitle,
                    below: RepeatingLine(
                      text: name == null ? when : '$when · $name',
                      style: TaskaraText.meta.copyWith(color: tokens.mut2),
                      repeats: entry.isRecurring,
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

  Widget _task(TaskaraTokens tokens) {
    return CompletableEntry(
      entry: entry,
      builder: (context, struck, circle, onTap) => Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(
            TaskaraMetrics.calendarMonthTileRadius,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: TaskaraMetrics.calendarMonthRowPadding,
            ),
            child: Row(
              children: [
                _tile(tokens),
                const SizedBox(width: TaskaraMetrics.taskRowGap),
                Expanded(
                  child: EntryLines(
                    struck: struck,
                    title: entry.task.title,
                    titleStyle: TaskaraText.calendarMonthRowTitle,
                    strikeThickness:
                        TaskaraMetrics.calendarMonthStrikeThickness,
                    below: RepeatingLine(
                      text: _line(),
                      style: TaskaraText.meta.copyWith(color: tokens.mut2),
                      repeats: entry.isRecurring,
                    ),
                  ),
                ),
                const SizedBox(width: TaskaraMetrics.taskRowGap),
                circle,
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The category's picture, shrunk into a small opaque tile.
  Widget _tile(TaskaraTokens tokens) {
    final art = categoryArtFor(category, fallback: tokens.indt);
    const scale = TaskaraMetrics.calendarMonthArtScale;

    return Container(
      width: TaskaraMetrics.calendarMonthTileSize,
      height: TaskaraMetrics.calendarMonthTileSize,
      alignment: Alignment.center,
      decoration: entry.isEvent
          ? eventTint(
              tokens,
              art.color,
              radius: TaskaraMetrics.calendarMonthTileRadius,
            )
          : BoxDecoration(
              color: tokens.thumbSolid,
              borderRadius: BorderRadius.circular(
                TaskaraMetrics.calendarMonthTileRadius,
              ),
              boxShadow: taskaraTileShadows(tokens),
            ),
      // The art starts at the box's top left, as in the mockup.
      child: SizedBox(
        width: TaskaraMetrics.calendarMonthArtBoxWidth,
        height: TaskaraMetrics.calendarMonthArtBoxHeight,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: TaskaraMetrics.calendarArtWidth * scale,
            height: TaskaraMetrics.calendarArtHeight * scale,
            child: FittedBox(
              child: CategoryArt(kind: art.kind, color: art.color),
            ),
          ),
        ),
      ),
    );
  }

  /// "All day · Home", "08:00 · 30 min · Health", "10:30 – 12:00 · Work" for a
  /// task of [TaskaraMetrics.calendarTallMinutes] or longer, or
  /// "13:00 · Personal". Without a category the last part is left out.
  String _line() {
    String time(DateTime at) => DateFormat('HH:mm').format(at.toLocal());

    final start = entry.start;
    final minutes = entry.task.durationMins ?? 0;
    final String when;
    if (entry.isAllDay || start == null) {
      when = 'All day';
    } else if (minutes >= TaskaraMetrics.calendarTallMinutes) {
      when = '${time(start)} – ${time(entry.end!)}';
    } else if (minutes > 0) {
      when = '${time(start)} · $minutes min';
    } else {
      when = time(start);
    }

    final name = category?.name;
    return name == null ? when : '$when · $name';
  }
}
