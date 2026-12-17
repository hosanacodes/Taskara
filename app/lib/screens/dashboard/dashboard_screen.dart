import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:taskara/models/calendar_data.dart';
import 'package:taskara/models/category.dart';
import 'package:taskara/models/dashboard_data.dart';
import 'package:taskara/models/search_data.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/providers/auth_providers.dart';
import 'package:taskara/providers/calendar_providers.dart';
import 'package:taskara/providers/category_providers.dart';
import 'package:taskara/providers/search_providers.dart';
import 'package:taskara/providers/sync_providers.dart';
import 'package:taskara/providers/task_providers.dart';
import 'package:taskara/router/app_router.dart';
import 'package:taskara/screens/task/task_detail_screen.dart';
import 'package:taskara/screens/task/task_form_sheet.dart';
import 'package:taskara/theme/taskara_metrics.dart';
import 'package:taskara/theme/taskara_text.dart';
import 'package:taskara/theme/taskara_tokens.dart';
import 'package:taskara/widgets/taskara/calendar/day_timeline.dart'
    show EventListRow;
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
import 'package:taskara/widgets/taskara/states/empty_art.dart';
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

/// The tick of a finished task's green circle, and its size.
const String _doneTick = '<svg viewBox="0 0 24 24" fill="none" '
    'stroke="currentColor" stroke-width="3.2" stroke-linecap="round" '
    'stroke-linejoin="round"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>';
const double _doneTickSize = 15;

/// The green day on the tiles of the done card's rows, as its mockups have
/// them: the same for tasks done today, one for each row for earlier ones.
const int _doneTodayDay = 8;
const List<int> _recentlyDoneDays = [7, 6, 4];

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

/// Greeting, then one of four layouts: the hero carousel with the Overdue and
/// Today cards; the empty state, when the user has no task at all; the carousel
/// with the caught-up card; or, when nothing is planned either, the clear state
/// with what was done last. Today's events have the Today card in the empty and
/// caught-up ones as well, and all but the clear one show what is up next when
/// anything is coming.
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
                      EmptyHero(
                        key: const ValueKey('hero.empty'),
                        onAdd: () => showTaskFormSheet(context),
                      )
                    else if (data.value case final data? when data.isClear)
                      _clearHero(context, data)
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
    // The first card shown has the first of the two entrance slots.
    var slot = 0;
    if (!data.hasAnyTask) {
      return [
        if (data.today.isNotEmpty) _todayCard(context, ref, data, slot++),
        if (data.upNext.isNotEmpty) _upNextCard(context, ref, data, slot++),
        _card(slot, 'card.features', const EmptyFeaturesCard()),
      ];
    }
    if (data.isClear) {
      return [
        if (data.recentlyDone.isNotEmpty) _doneCard(context, ref, data, slot),
      ];
    }
    if (data.caughtUp) {
      return [
        _caughtUpCard(context, ref, data, slot++),
        if (data.today.isNotEmpty) _todayCard(context, ref, data, slot++),
        if (data.upNext.isNotEmpty) _upNextCard(context, ref, data, slot),
      ];
    }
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
      if (data.upNext.isNotEmpty) _upNextCard(context, ref, data, slot),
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
              _EventRow(
                key: ValueKey(task.id),
                entry: entry,
                when: todayEventText(entry),
              )
            else
              _TodayTaskRow(key: ValueKey(task.id), task: task),
        ],
      ),
    );
  }

  /// The first of what is coming: tasks, and events drawn as in the Today card.
  Widget _upNextCard(
    BuildContext context,
    WidgetRef ref,
    DashboardData data,
    int slot,
  ) {
    final now = ref.watch(dashboardClockProvider);

    return _card(
      slot,
      'card.upNext',
      SectionCard(
        title: 'Up next',
        onArrowTap: () =>
            _openCalendarToday(context, ref, AppRoutes.calendarWeek),
        rows: [
          for (final (index, task) in data.upNext.take(_rowsPerCard).indexed)
            if (task.isEvent)
              _EventRow(
                key: ValueKey(task.id),
                entry: eventFirstEntry(task, now),
                when: _comingEventLine(eventFirstEntry(task, now), now),
              )
            else
              _UpNextRow(
                key: ValueKey(task.id),
                task: task,
                alternate: index.isOdd,
              ),
        ],
      ),
    );
  }

  /// The hero block of the clear state, by whether a task was finished today.
  static Widget _clearHero(BuildContext context, DashboardData data) {
    final done = data.doneCount;
    return EmptyHero(
      // Its own for each picture, so that the new one plays.
      key: ValueKey(done == 0 ? 'hero.clear' : 'hero.clearDone'),
      onAdd: () => showTaskFormSheet(context),
      art: done == 0 ? EmptyArtKind.calendar : EmptyArtKind.doneTasks,
      title: done == 0 ? 'Nothing planned' : "You're all caught up",
      line: switch (done) {
        0 => "Your list is clear and nothing is coming up. What's next?",
        1 => "Today's task is done and nothing is coming up. What's next?",
        _ => "All $done of today's tasks are done and nothing is coming up. "
            "What's next?",
      },
    );
  }

  /// The tasks finished today, or else the last ones finished. The arrow opens
  /// Search on the done tasks.
  Widget _doneCard(
    BuildContext context,
    WidgetRef ref,
    DashboardData data,
    int slot,
  ) {
    final today = data.doneCount > 0;
    return _card(
      slot,
      'card.done',
      SectionCard(
        title: today ? 'Done today' : 'Recently done',
        onArrowTap: () {
          ref
              .read(searchCriteriaProvider.notifier)
              .set(const SearchCriteria(scope: StatusScope('done')));
          context.go(AppRoutes.search);
        },
        rows: [
          for (final (index, task) in data.recentlyDone.indexed)
            _DoneRow(
              key: ValueKey(task.id),
              task: task,
              tileDay: today ? _doneTodayDay : _recentlyDoneDays[index],
            ),
        ],
      ),
    );
  }

  /// The card of the caught-up state.
  Widget _caughtUpCard(
    BuildContext context,
    WidgetRef ref,
    DashboardData data,
    int slot,
  ) {
    final next = data.upNext.firstOrNull?.dueAt;
    return _card(
      slot,
      'card.caughtUp',
      CaughtUpCard(
        title:
            data.doneCount == 0 ? 'Nothing due today' : "You're all caught up",
        line: _caughtUpLine(
          data.doneCount,
          next,
          ref.watch(dashboardClockProvider),
        ),
      ),
    );
  }

  /// A card that fades in and slides up once, in entrance [slot]. There are two
  /// slots, and a third card shares the second. The key is the card's own, so it
  /// keeps its place when another card comes or goes.
  Widget _card(int slot, String id, Widget card) {
    return MotionUp(
      key: ValueKey(id),
      id: id,
      delayMs: TaskaraMetrics.motionCardDelays[
          math.min(slot, TaskaraMetrics.motionCardDelays.length - 1)],
      child: Padding(padding: _cardMargin, child: card),
    );
  }

  /// Keys of the cards and scenes [data] shows, in the motion memory.
  static Set<String> _liveMotionIds(DashboardData data) {
    if (!data.hasAnyTask) {
      return {
        'scene.empty.art',
        'scene.empty.button',
        if (data.today.isNotEmpty) 'card.today',
        if (data.upNext.isNotEmpty) 'card.upNext',
        'card.features',
      };
    }
    if (data.isClear) {
      return {
        data.doneCount == 0 ? 'scene.clear.art' : 'scene.clearDone.art',
        'scene.empty.button',
        'card.done',
      };
    }
    if (data.caughtUp) {
      return {
        'scene.caughtUp.art',
        'card.caughtUp',
        if (data.today.isNotEmpty) 'card.today',
        if (data.upNext.isNotEmpty) 'card.upNext',
      };
    }
    return {
      if (data.overdue.isNotEmpty) 'card.overdue',
      if (data.today.isNotEmpty) 'card.today',
      if (data.upNext.isNotEmpty) 'card.upNext',
    };
  }
}

/// The line of the caught-up card, for [done] tasks finished today and the
/// [next] thing coming, null when there is none.
String _caughtUpLine(int done, DateTime? next, DateTime now) {
  if (done == 0) {
    return next == null
        ? 'Nothing overdue, and nothing planned ahead.'
        : 'Nothing overdue. Next up is ${_nextDay(next.toLocal(), now)}.';
  }
  final line = done == 1
      ? 'Nothing overdue, and the 1 task for today is done.'
      : "Nothing overdue, and all $done of today's tasks are done.";
  return next == null ? '$line Nothing planned ahead.' : line;
}

/// The day of [next], which is after [now]'s: "tomorrow", a weekday within the
/// six days ahead, or a date such as "24 Dec".
String _nextDay(DateTime next, DateTime now) {
  // On UTC dates, so a change of the clocks does not lose a day.
  final days = DateTime.utc(next.year, next.month, next.day)
      .difference(DateTime.utc(now.year, now.month, now.day))
      .inDays;
  return switch (days) {
    1 => 'tomorrow',
    <= 6 => DateFormat('EEEE').format(next),
    _ => DateFormat('d MMM').format(next),
  };
}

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

  return '${_dayName(due, now)}, ${task.isAllDay ? 'all day' : _time(due)}';
}

/// "Today", "Tomorrow" or "Fri, 18 Dec".
String _dayName(DateTime day, DateTime now) {
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  return DateUtils.isSameDay(day, now)
      ? 'Today'
      : DateUtils.isSameDay(day, tomorrow)
          ? 'Tomorrow'
          : DateFormat('EEE, d MMM').format(day);
}

/// When a coming event is: "Tomorrow, 13:00 – 14:00", "Fri, 18 Dec, all day"
/// or "Fri, 18 Dec, day 1 of 3".
String _comingEventLine(CalendarEntry entry, DateTime now) =>
    '${_dayName(entry.date, now)}, ${eventTimeText(entry).toLowerCase()}';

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

/// An event in the Today or Up next card: the calendar's tinted tile, its title,
/// category and time, and no circle. A tap opens it.
class _EventRow extends ConsumerWidget {
  const _EventRow({super.key, required this.entry, required this.when});

  final CalendarEntry entry;

  /// The last line.
  final String when;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories =
        ref.watch(categoriesProvider).value ?? const <Category>[];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (RowSeparatorScope.of(context)) const RowSeparator(),
        EventListRow(
          entry: entry,
          category: categories
              .where((c) => c.id == entry.task.categoryId)
              .firstOrNull,
          when: when,
        ),
      ],
    );
  }
}

/// A row of the done card: a finished task, when it was finished and a green
/// circle that only shows it is done. A tap on the row opens the task.
class _DoneRow extends ConsumerWidget {
  const _DoneRow({super.key, required this.task, required this.tileDay});

  final Task task;

  /// The green day on its tile.
  final int tileDay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final tokens = theme.extension<TaskaraTokens>()!;
    final isDark = theme.brightness == Brightness.dark;
    final now = ref.watch(dashboardClockProvider);
    final finished = task.completedAt!.toLocal();
    final categories =
        ref.watch(categoriesProvider).value ?? const <Category>[];
    final category =
        categories.where((c) => c.id == task.categoryId).firstOrNull;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // This card's mockup starts the hairline at the text.
        if (RowSeparatorScope.of(context))
          Container(
            height: TaskaraMetrics.sectionDividerHeight,
            margin: const EdgeInsets.only(
              left: TaskaraMetrics.featureDividerInset,
            ),
            color: tokens.btnline,
          ),
        Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () => TaskDetailScreen.show(context, task.id),
            borderRadius: BorderRadius.circular(TaskaraMetrics.radiusRowTile),
            child: TaskaraTaskRow(
              tile: CalendarTile.done(day: tileDay),
              title: task.title,
              firstMeta: category?.name ?? 'No category',
              secondMeta: '${_dayName(finished, now)}, ${_time(finished)}',
              trailing: Container(
                width: TaskaraMetrics.completeCircleSize,
                height: TaskaraMetrics.completeCircleSize,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isDark ? tokens.green : TaskaraAccents.green,
                  borderRadius: BorderRadius.circular(
                    TaskaraMetrics.radiusCompleteCircle,
                  ),
                ),
                child: SvgPicture.string(
                  _doneTick,
                  width: _doneTickSize,
                  height: _doneTickSize,
                  theme: SvgTheme(
                    currentColor: isDark
                        ? TaskaraAccents.mintTick
                        : TaskaraAccents.heroText,
                  ),
                  semanticsLabel: 'Done',
                ),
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
