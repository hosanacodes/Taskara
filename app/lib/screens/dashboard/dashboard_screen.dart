import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:taskara/models/calendar_data.dart';
import 'package:taskara/models/category.dart';
import 'package:taskara/models/dashboard_data.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/providers/auth_providers.dart';
import 'package:taskara/providers/calendar_providers.dart';
import 'package:taskara/providers/category_providers.dart';
import 'package:taskara/providers/sync_providers.dart';
import 'package:taskara/providers/task_providers.dart';
import 'package:taskara/router/app_router.dart';
import 'package:taskara/screens/task/task_detail_screen.dart';
import 'package:taskara/screens/task/task_form_sheet.dart';
import 'package:taskara/theme/taskara_metrics.dart';
import 'package:taskara/theme/taskara_text.dart';
import 'package:taskara/theme/taskara_tokens.dart';
import 'package:taskara/widgets/taskara/calendar/day_timeline.dart'
    show EventFade, EventLines, EventTile, eventPlaceText;
import 'package:taskara/widgets/taskara/complete_circle.dart';
import 'package:taskara/widgets/taskara/frosted_card.dart';
import 'package:taskara/widgets/taskara/hero/attention_art.dart';
import 'package:taskara/widgets/taskara/hero/hero_carousel.dart';
import 'package:taskara/widgets/taskara/hero/overdue_art.dart';
import 'package:taskara/widgets/taskara/hero/recurring_art.dart';
import 'package:taskara/widgets/taskara/hero/today_art.dart';
import 'package:taskara/widgets/taskara/hero/upcoming_art.dart';
import 'package:taskara/widgets/taskara/motion/art_player.dart';
import 'package:taskara/widgets/taskara/motion/taskara_motion.dart';
import 'package:taskara/widgets/taskara/section_card.dart';
import 'package:taskara/widgets/taskara/states/caught_up_card.dart';
import 'package:taskara/widgets/taskara/states/empty_hero.dart';
import 'package:taskara/widgets/taskara/status_bar_strip.dart';
import 'package:taskara/widgets/taskara/task_row.dart';
import 'package:taskara/widgets/taskara/task_tiles.dart';
import 'package:taskara/widgets/taskara/taskara_background.dart';
import 'package:taskara/widgets/taskara/taskara_icon_buttons.dart';

/// Rows a dashboard card shows. The arrow leads to the rest.
const int _rowsPerCard = 3;

const EdgeInsets _cardMargin = EdgeInsets.fromLTRB(
  TaskaraMetrics.screenMarginCard,
  TaskaraMetrics.cardGap,
  TaskaraMetrics.screenMarginCard,
  0,
);

// Icon shapes (24 x 24 view box). The cloud, its tick and the account icon are
// from the dashboard mockup, which draws no other sync state.
const String _cloud =
    '<path d="M7 18a4 4 0 010-8 5.5 5.5 0 0110.6 1.5A3.3 3.3 0 0117 18z"/>';
const String _syncedMark = '<path d="M9.5 13.5l2 2 3.5-3.5"/>';
// A single up arrow where the tick sits, for changes still to go up.
const String _waitingMark = '<path d="M12 15.5v-4M10 13.5l2-2 2 2"/>';
// Thinner than the cloud, so the two arrows stay apart at 21 px.
const String _syncingMark = '<path stroke-width="1.5" d="M10 15.4v-4'
    'M8.6 12.8l1.4-1.4 1.4 1.4M14 11.4v4M12.6 14l1.4 1.4 1.4-1.4"/>';
const String _offlineMark = '<path d="M4 4l16 16"/>';
const String _errorMark = '<path d="M12 10.5V14M12 16.1v.01"/>';
const String _accountShapes = '<circle cx="12" cy="8.5" r="3.6"/>'
    '<path d="M5 20c.6-3.6 3.6-5.6 7-5.6s6.4 2 7 5.6"/>';

/// Space above a screen header: the mockup's, or more under a tall status bar.
double headerTopSpace(BuildContext context) {
  return math.max(
    TaskaraMetrics.headerTopPadding,
    MediaQuery.paddingOf(context).top + TaskaraMetrics.statusBarHeaderGap,
  );
}

/// Opens the calendar view at [location] on today, whatever day it showed
/// last.
void _openCalendarToday(BuildContext context, WidgetRef ref, String location) {
  ref.read(calendarSelectedDayProvider.notifier).selectToday();
  context.go(location);
}

/// Greeting, then one of three layouts: the hero carousel with the Overdue and
/// Today cards; the empty state, when the user has no task at all; or the
/// carousel with the caught-up card and what is up next. Today's events have
/// the Today card in the last two as well.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final data = ref.watch(dashboardDataProvider);

    // What has been animated already, so coming back from another tab or
    // scrolling a card out and in plays nothing again.
    final memory = ref.watch(
      dashboardMotionProvider(ref.watch(currentUserIdProvider) ?? 'guest'),
    );
    final loaded = data.value;
    if (loaded != null) memory.retain(_liveMotionIds(loaded));

    // The shell reports the nav bar as bottom padding. The add button reaches
    // further up, and the last row has to scroll clear of it.
    final bottomSpace = MediaQuery.paddingOf(context).bottom +
        TaskaraMetrics.fabBottom +
        TaskaraMetrics.fabSize -
        TaskaraMetrics.navBarInset -
        TaskaraMetrics.navBarHeight +
        TaskaraMetrics.cardGap;

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: TaskaraMetrics.minTextScale,
      maxScaleFactor: TaskaraMetrics.maxTextScale,
      child: TaskaraBackground(
        child: Material(
          type: MaterialType.transparency,
          child: StatusBarStrip(
            child: RefreshIndicator(
              color: tokens.indt,
              edgeOffset: MediaQuery.paddingOf(context).top,
              onRefresh: () => ref.read(syncStatusProvider.notifier).sync(),
              child: DashboardMotionScope(
                memory: memory,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.only(
                    top: headerTopSpace(context),
                    bottom: bottomSpace,
                  ),
                  children: [
                    const _Header(),
                    if (data.value?.hasAnyTask == false)
                      EmptyHero(onAdd: () => showTaskFormSheet(context))
                    else
                      _Hero(data: data.value),
                    ...data.when(
                      loading: () => const <Widget>[],
                      error: (_, __) => const [
                        Padding(padding: _cardMargin, child: TasksErrorCard()),
                      ],
                      data: (data) => _taskCards(context, ref, data),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The cards under the hero: for each list that has tasks, or those of the
  /// empty and caught-up states.
  List<Widget> _taskCards(
    BuildContext context,
    WidgetRef ref,
    DashboardData data,
  ) {
    if (!data.hasAnyTask) {
      return [
        if (data.today.isNotEmpty) _todayCard(context, ref, data, 0),
        _card(
          data.today.isEmpty ? 0 : 1,
          'card.features',
          const EmptyFeaturesCard(),
        ),
      ];
    }
    if (data.caughtUp) return _caughtUpCards(context, ref, data);

    // The first card shown is the first of the two entrance slots.
    var slot = 0;
    return [
      if (data.overdue.isNotEmpty)
        _card(
          slot++,
          'card.overdue',
          SectionCard(
            title: 'Overdue',
            onArrowTap: () => context.push(AppRoutes.overdueList),
            rows: [
              for (final (index, item)
                  in data.overdue.take(_rowsPerCard).indexed)
                OverdueTaskRow(
                  key: ValueKey(item.task.id),
                  item: item,
                  alternate: index.isOdd,
                ),
            ],
          ),
        ),
      if (data.today.isNotEmpty) _todayCard(context, ref, data, slot++),
    ];
  }

  Widget _todayCard(
    BuildContext context,
    WidgetRef ref,
    DashboardData data,
    int slot,
  ) {
    return _card(
      slot,
      'card.today',
      SectionCard(
        title: 'Today',
        onArrowTap: () =>
            _openCalendarToday(context, ref, AppRoutes.calendarDay),
        rows: [
          for (final task in data.today.take(_rowsPerCard))
            if (data.todayEvents[task.id] case final entry?)
              _TodayEventRow(key: ValueKey(task.id), entry: entry)
            else
              _TodayTaskRow(key: ValueKey(task.id), task: task),
        ],
      ),
    );
  }

  /// A card that fades in and slides up once, in entrance [slot] 0 or 1. The
  /// key is the card's own, so it keeps its place when another card comes or
  /// goes.
  Widget _card(int slot, String id, Widget card) {
    return MotionUp(
      key: ValueKey(id),
      id: id,
      delayMs: TaskaraMetrics.motionCardDelays[slot],
      child: Padding(padding: _cardMargin, child: card),
    );
  }

  /// The tasks the Up next card lists: the next three that are coming.
  static List<Task> _upNext(DashboardData data) => [
        for (final day in data.upcoming) ...day.tasks,
      ].take(_rowsPerCard).toList();

  /// Keys of the cards and scenes [data] shows, in the motion memory.
  static Set<String> _liveMotionIds(DashboardData data) {
    if (!data.hasAnyTask) {
      return {
        'scene.empty.art',
        'scene.empty.button',
        if (data.today.isNotEmpty) 'card.today',
        'card.features',
      };
    }
    if (data.caughtUp) {
      return {
        'scene.caughtUp.art',
        'card.caughtUp',
        if (data.today.isNotEmpty) 'card.today',
        if (_upNext(data).isNotEmpty) 'card.upNext',
      };
    }
    return {
      if (data.overdue.isNotEmpty) 'card.overdue',
      if (data.today.isNotEmpty) 'card.today',
    };
  }

  /// The caught-up card, a Today card when there are events, and an Up next
  /// card when something is coming.
  List<Widget> _caughtUpCards(
    BuildContext context,
    WidgetRef ref,
    DashboardData data,
  ) {
    final upNext = _upNext(data);

    return [
      _card(
        0,
        'card.caughtUp',
        CaughtUpCard(line: _caughtUpLine(data.doneCount)),
      ),
      if (data.today.isNotEmpty) _todayCard(context, ref, data, 1),
      if (upNext.isNotEmpty)
        _card(
          1,
          'card.upNext',
          SectionCard(
            title: 'Up next',
            onArrowTap: () =>
                _openCalendarToday(context, ref, AppRoutes.calendarWeek),
            rows: [
              for (final (index, task) in upNext.indexed)
                _UpNextRow(
                  key: ValueKey(task.id),
                  task: task,
                  alternate: index.isOdd,
                ),
            ],
          ),
        ),
    ];
  }
}

/// The line of the caught-up card, for [done] tasks finished today.
String _caughtUpLine(int done) => switch (done) {
      0 => 'Nothing overdue, and nothing left for today.',
      1 => 'Nothing overdue, and the 1 task for today is done.',
      _ => "Nothing overdue, and all $done of today's tasks are done.",
    };

// ── Header ──────────────────────────────────────────────────────────────────

/// Greeting and date, with the sync and account buttons.
class _Header extends ConsumerWidget {
  const _Header();

  static String _greeting(DateTime now, String? name) {
    final hello = switch (now.hour) {
      >= 17 => 'Good evening',
      >= 12 => 'Good afternoon',
      _ => 'Good morning',
    };
    final first = (name ?? '').trim().split(RegExp(r'\s+')).first;
    return first.isEmpty ? hello : '$hello, $first';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final now = ref.watch(dashboardClockProvider);
    final name = ref.watch(authProvider.select((auth) => auth.displayName));

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: TaskaraMetrics.screenMarginHeader,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _greeting(now, name),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TaskaraText.greeting.copyWith(color: tokens.ink),
                ),
                const SizedBox(height: TaskaraMetrics.greetingDateGap),
                Text(
                  DateFormat('EEEE, d MMMM').format(now),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TaskaraText.greetingDate.copyWith(color: tokens.mut),
                ),
              ],
            ),
          ),
          const SizedBox(width: TaskaraMetrics.headerButtonGap),
          const _SyncButton(),
          const SizedBox(width: TaskaraMetrics.headerButtonGap),
          HeaderIconButton(
            onTap: () => context.go(AppRoutes.settings),
            icon: const HeaderLineIcon(_accountShapes, label: 'Account'),
          ),
        ],
      ),
    );
  }
}

/// Shows the sync state; a tap syncs. For a guest, who has no account to sync
/// with, it asks them to sign in instead, and a tap opens the welcome screen.
class _SyncButton extends ConsumerWidget {
  const _SyncButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(authProvider.select((auth) => auth.isGuest))) {
      return HeaderIconButton(
        onTap: () => context.push(AppRoutes.login),
        icon: const HeaderLineIcon(_cloud, label: 'Sign in to sync'),
      );
    }

    final (status, refused, waiting, backedUp) = ref.watch(
      syncStatusProvider.select(
        (s) => (
          s.status,
          s.refusedCount > 0,
          s.pendingCount > 0,
          s.lastSyncedAt != null,
        ),
      ),
    );
    final (mark, label) = switch (status) {
      SyncStatus.syncing => (_syncingMark, 'Syncing'),
      SyncStatus.offline => (_offlineMark, 'Offline'),
      SyncStatus.unreachable => (_errorMark, "Can't reach the server"),
      SyncStatus.error => (_errorMark, 'Sync failed'),
      SyncStatus.idle when refused => (
          _errorMark,
          'Some changes could not be backed up',
        ),
      SyncStatus.idle when waiting => (_waitingMark, 'Changes waiting'),
      // Nothing is waiting, but no sync has worked yet: no tick.
      SyncStatus.idle when !backedUp => ('', 'Not backed up yet'),
      SyncStatus.idle => (_syncedMark, 'Synced'),
    };

    return HeaderIconButton(
      onTap: () => ref.read(syncStatusProvider.notifier).sync(),
      icon: HeaderLineIcon('$_cloud$mark', label: label),
    );
  }
}

/// A mockup line icon, stroked in the surrounding [IconTheme] colour.
class HeaderLineIcon extends StatelessWidget {
  const HeaderLineIcon(
    this.shapes, {
    super.key,
    required this.label,
    this.size = TaskaraMetrics.headerIconSize,
    this.strokeWidth = 1.8,
  });

  /// SVG elements in a 24 x 24 view box.
  final String shapes;
  final String label;
  final double size;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.string(
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" '
      'stroke-width="$strokeWidth" stroke-linecap="round" '
      'stroke-linejoin="round">$shapes</svg>',
      width: size,
      height: size,
      theme: SvgTheme(currentColor: IconTheme.of(context).color!),
      semanticsLabel: label,
    );
  }
}

// ── Hero ────────────────────────────────────────────────────────────────────

/// "1 task", "{n} tasks".
String _tasks(int n) => n == 1 ? '1 task' : '$n tasks';

bool _isHighOrUrgent(Task task) =>
    task.priority == 'high' || task.priority == 'urgent';

/// The hero carousel: Today, Overdue, Needs attention, Recurring, Upcoming.
/// Subtitles and the Overdue, Needs attention, Recurring and Upcoming art stay
/// blank until the tasks have loaded.
class _Hero extends ConsumerWidget {
  const _Hero({required this.data});

  final DashboardData? data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = this.data;
    final weekday =
        ref.watch(dashboardClockProvider.select((now) => now.weekday));
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final pending = data?.pendingCount ?? 0;
    final ongoing = data?.ongoingCount ?? 0;
    final done = data?.doneCount ?? 0;
    final total = pending + ongoing + done;
    final left = pending + ongoing;

    String subtitle(String Function(DashboardData data) wording) =>
        data == null ? '' : wording(data);

    final overdue = data?.overdue.length ?? 0;
    final attention = data?.needsAttention.length ?? 0;
    final recurring = data?.recurringDueSoonCount ?? 0;
    final upcoming =
        data?.upcoming.fold<int>(0, (sum, day) => sum + day.tasks.length) ?? 0;

    return HeroCarousel(
      items: [
        HeroCarouselItem(
          title: 'Today',
          subtitle: subtitle(
            (_) => switch ((left, done)) {
              (0, 0) => 'Nothing due today',
              (0, _) => 'All done',
              (1, _) => '1 task left',
              _ => '$left tasks left',
            },
          ),
          // Nothing plays before the tasks have loaded: the first picture has
          // to be the real one.
          art: data == null
              ? null
              : TodayArt(pending: pending, ongoing: ongoing, done: done),
          trailing: data == null
              ? const SizedBox.square(dimension: TaskaraMetrics.heroRingSize)
              : left == 0 && done > 0
                  ? const TodayDoneMark()
                  : TodayRing(done: done, total: total),
        ),
        HeroCarouselItem(
          title: 'Overdue',
          subtitle: subtitle(
            (_) => overdue == 0 ? 'Nothing overdue' : _tasks(overdue),
          ),
          art: data == null
              ? null
              : OverdueArt(
                  daysLate: [
                    for (final item in data.overdue.take(2)) item.daysLate,
                  ],
                ),
          trailing: HeroArrowChip(
            label: 'Open the overdue list',
            onTap: () => context.push(AppRoutes.overdueList),
          ),
        ),
        HeroCarouselItem(
          title: 'Needs attention',
          subtitle: subtitle(
            (_) =>
                attention == 0 ? 'Nothing urgent' : '$attention High or Urgent',
          ),
          art: data == null
              ? null
              : AttentionArt(count: attention, badgeColor: tokens.heroBadge),
          trailing: HeroArrowChip(
            label: 'Open the high and urgent tasks',
            onTap: () => context.push(AppRoutes.needsAttentionList),
          ),
        ),
        HeroCarouselItem(
          title: 'Recurring',
          subtitle: subtitle(
            (_) =>
                recurring == 0 ? 'None due soon' : '$recurring due in 3 days',
          ),
          art: data == null
              ? null
              : RecurringArt(
                  days: data.recurringWeek,
                  todayIndex: weekday - DateTime.monday,
                  tickColor: tokens.heroBadge,
                ),
          trailing: HeroArrowChip(
            label: 'Open the recurring tasks',
            onTap: () => context.push(AppRoutes.recurringList),
          ),
        ),
        HeroCarouselItem(
          title: 'Upcoming',
          subtitle: subtitle(
            (_) => upcoming == 0
                ? 'Nothing coming up'
                : '$upcoming in the next 3 days',
          ),
          art: data == null
              ? null
              : UpcomingArt(
                  days: [
                    for (final day in data.upcoming)
                      UpcomingArtDay(
                        weekday: DateFormat('EEE').format(day.date),
                        dayNumber: day.date.day,
                        urgent: day.tasks.where(_isHighOrUrgent).length,
                        other: day.tasks
                            .where((t) => !_isHighOrUrgent(t))
                            .length,
                      ),
                  ],
                ),
          trailing: HeroArrowChip(
            label: 'Open the week view',
            onTap: () =>
                _openCalendarToday(context, ref, AppRoutes.calendarWeek),
          ),
        ),
      ],
    );
  }
}

// ── Rows ────────────────────────────────────────────────────────────────────

String _time(DateTime time) => DateFormat('HH:mm').format(time.toLocal());

/// The due line of a task that is not overdue. A timed and an all-day task
/// read alike: the day, then the time or "all day". Only today's all-day task
/// says no more than "All day".
String _dueLine(Task task, DateTime now) {
  final due = task.dueAt?.toLocal();
  if (due == null) return 'No due date';
  if (task.isAllDay && DateUtils.isSameDay(due, now)) return 'All day';

  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  final day = DateUtils.isSameDay(due, now)
      ? 'Today'
      : DateUtils.isSameDay(due, tomorrow)
          ? 'Tomorrow'
          : DateFormat('EEE, d MMM').format(due);
  return '$day, ${task.isAllDay ? 'all day' : _time(due)}';
}

/// A row of the Overdue card and of the overdue list.
class OverdueTaskRow extends StatelessWidget {
  const OverdueTaskRow({
    super.key,
    required this.item,
    required this.alternate,
  });

  final OverdueTask item;

  /// Which calendar tile to draw: the mockup switches from one row to the next.
  final bool alternate;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return _TaskEntry(
      task: item.task,
      tile: CalendarTile(alternate: alternate),
      due: switch (item.daysLate) {
        // Only a timed task can be overdue on its own due day.
        0 => 'Today, ${_time(item.task.dueAt!)}',
        1 => '1 day overdue',
        final days => '$days days overdue',
      },
      circleColor: tokens.red,
    );
  }
}

/// A row of the needs attention list: an overdue row when the task is also
/// overdue, otherwise a row like the Today card's.
class AttentionTaskRow extends StatelessWidget {
  const AttentionTaskRow({
    super.key,
    required this.task,
    required this.overdue,
    required this.alternate,
  });

  final Task task;

  /// The task's overdue entry, or null when it is not overdue.
  final OverdueTask? overdue;

  /// Which calendar tile an overdue row draws.
  final bool alternate;

  @override
  Widget build(BuildContext context) {
    final overdue = this.overdue;
    return overdue == null
        ? _TodayTaskRow(task: task)
        : OverdueTaskRow(item: overdue, alternate: alternate);
  }
}

/// A row of the recurring list: amber circle, or red once the task is overdue.
class RecurringTaskRow extends ConsumerWidget {
  const RecurringTaskRow({
    super.key,
    required this.task,
    required this.overdue,
  });

  final Task task;

  /// The task's overdue entry, or null when it is not overdue.
  final OverdueTask? overdue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return _TaskEntry(
      task: task,
      tile: const LoopTile(),
      due: overdue == null
          ? _dueLine(task, ref.watch(dashboardClockProvider))
          : 'Today, ${_time(task.dueAt!)}',
      circleColor: overdue == null ? tokens.amb : tokens.red,
    );
  }
}

/// A row of the Up next card: the amber calendar tile and an amber circle.
class _UpNextRow extends ConsumerWidget {
  const _UpNextRow({super.key, required this.task, required this.alternate});

  final Task task;

  /// Which arrangement of marked days the tile draws.
  final bool alternate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return _TaskEntry(
      task: task,
      tile: CalendarTile(alternate: alternate, amber: true),
      due: _dueLine(task, ref.watch(dashboardClockProvider)),
      circleColor: tokens.amb,
    );
  }
}

class _TodayTaskRow extends ConsumerWidget {
  const _TodayTaskRow({super.key, required this.task});

  final Task task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return _TaskEntry(
      task: task,
      tile: const ListTileArt(),
      due: _dueLine(task, ref.watch(dashboardClockProvider)),
      circleColor: tokens.amb,
    );
  }
}

/// An event in the Today card: the calendar's tinted tile, its title, place and
/// time, and no circle. A tap opens it.
class _TodayEventRow extends ConsumerWidget {
  const _TodayEventRow({super.key, required this.entry});

  final CalendarEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final event = entry.task;
    final categories =
        ref.watch(categoriesProvider).value ?? const <Category>[];
    final category =
        categories.where((c) => c.id == event.categoryId).firstOrNull;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (RowSeparatorScope.of(context)) const RowSeparator(),
        Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () => TaskDetailScreen.show(context, event.id),
            borderRadius: BorderRadius.circular(TaskaraMetrics.radiusRowTile),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: TaskaraMetrics.taskRowVerticalPadding,
              ),
              child: Row(
                children: [
                  EventFade(
                    entry: entry,
                    child: EventTile(category: category),
                  ),
                  const SizedBox(width: TaskaraMetrics.taskRowGap),
                  Expanded(
                    child: EventLines(
                      entry: entry,
                      category: eventPlaceText(event, category),
                      below: Text(
                        todayEventText(entry),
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
      ],
    );
  }
}

/// A task row: tap it to open the task, tap the circle to mark it done.
///
/// Completing plays first: the circle fills with green and bounces as its tick
/// draws, a line strikes the title while the text dims, the row holds a moment,
/// then it fades and its height folds to nothing, and only then is the task
/// marked done. If that fails the row comes back. Taps during the animation do
/// nothing, and with animations removed the task is marked done at once.
class _TaskEntry extends ConsumerStatefulWidget {
  const _TaskEntry({
    required this.task,
    required this.tile,
    required this.due,
    required this.circleColor,
  });

  final Task task;
  final Widget tile;
  final String due;
  final Color circleColor;

  @override
  ConsumerState<_TaskEntry> createState() => _TaskEntryState();
}

class _TaskEntryState extends ConsumerState<_TaskEntry>
    with SingleTickerProviderStateMixin {
  /// One timeline for the whole sequence, cut into its four steps below.
  late final AnimationController _sequence = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: TaskaraMetrics.motionCompleteTotalMs),
  );

  late final CurvedAnimation _circle = _step(
    0,
    TaskaraMetrics.motionCompleteCircleMs,
    Curves.linear,
  );
  late final CurvedAnimation _strike = _step(
    TaskaraMetrics.motionCompleteCircleMs,
    TaskaraMetrics.motionCompleteStrikeMs,
    Curves.easeOut,
  );
  late final CurvedAnimation _fold = _step(
    TaskaraMetrics.motionCompleteTotalMs - TaskaraMetrics.motionCompleteFoldMs,
    TaskaraMetrics.motionCompleteFoldMs,
    Curves.easeInOut,
  );

  /// The part of the timeline from [startMs] for [durationMs], as 0 to 1.
  CurvedAnimation _step(int startMs, int durationMs, Curve curve) {
    const total = TaskaraMetrics.motionCompleteTotalMs;
    return CurvedAnimation(
      parent: _sequence,
      curve: Interval(startMs / total, (startMs + durationMs) / total,
          curve: curve),
    );
  }

  /// Set from the first tap until the row is back after a failure.
  bool _completing = false;

  @override
  void dispose() {
    _circle.dispose();
    _strike.dispose();
    _fold.dispose();
    _sequence.dispose();
    super.dispose();
  }

  Future<void> _complete() async {
    if (_completing) return;
    setState(() => _completing = true);

    // Taken now: the row may be gone by the time the task is saved.
    final notifier = ref.read(taskNotifierProvider.notifier);
    final id = widget.task.id;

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
    final task = widget.task;
    final categories =
        ref.watch(categoriesProvider).value ?? const <Category>[];
    final category =
        categories.where((c) => c.id == task.categoryId).firstOrNull;
    final animate = !MediaQuery.disableAnimationsOf(context);

    return FoldAway(
      progress: _fold,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (RowSeparatorScope.of(context)) const RowSeparator(),
          // Its own Material, so the splash is drawn over the card.
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: _completing
                  ? null
                  : () => TaskDetailScreen.show(context, task.id),
              borderRadius: BorderRadius.circular(TaskaraMetrics.radiusRowTile),
              child: TaskaraTaskRow(
                tile: widget.tile,
                title: task.title,
                firstMeta: category?.name ?? 'No category',
                secondMeta: widget.due,
                strike: animate ? _strike : null,
                trailing: CompleteCircle(
                  color: widget.circleColor,
                  fill: animate ? _circle : null,
                  onTap: _complete,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Error ───────────────────────────────────────────────────────────────────

/// Shown in place of the task lists when they cannot be read.
class TasksErrorCard extends StatelessWidget {
  const TasksErrorCard({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return FrostedCard(
      padding: EdgeInsets.all(TaskaraMetrics.sectionCardPadding.top),
      child: Text(
        'Could not load your tasks.',
        style: TaskaraText.body.copyWith(color: tokens.ink),
      ),
    );
  }
}
