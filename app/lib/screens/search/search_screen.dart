import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../models/category.dart';
import '../../models/dashboard_data.dart' show buildDashboardData;
import '../../models/search_data.dart';
import '../../models/task.dart';
import '../../models/task_detail_data.dart' show detailDateLabel;
import '../../providers/category_providers.dart';
import '../../providers/search_providers.dart';
import '../../providers/task_providers.dart' show dashboardClockProvider;
import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_text.dart';
import '../../theme/taskara_tokens.dart';
import '../../widgets/taskara/calendar/category_art.dart';
import '../../widgets/taskara/search/search_art.dart';
import '../../widgets/taskara/search/search_filter_sheet.dart';
import '../../widgets/taskara/search/search_pieces.dart';
import '../../widgets/taskara/settings/settings_pieces.dart'
    show SettingsMetrics;
import '../../widgets/taskara/status_bar_strip.dart';
import '../../widgets/taskara/taskara_background.dart';
import '../dashboard/dashboard_screen.dart'
    show TasksErrorCard, headerTopSpace;

/// The Search tab, at `/search`: the title and the search field over either a
/// tile for each status and category, or, once something is typed or a tile is
/// opened, the tasks and events found.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  late final TextEditingController _text;
  final FocusNode _focus = FocusNode();
  final ScrollController _scroll = ScrollController();

  /// Tasks whose circle was tapped in this search. They stay listed even when
  /// their new status no longer fits it, until the search changes.
  final Set<String> _kept = {};

  @override
  void initState() {
    super.initState();
    // The search outlives the page, so the field takes it up again.
    _text = TextEditingController(text: ref.read(searchCriteriaProvider).query);
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  SearchCriteriaNotifier get _criteria =>
      ref.read(searchCriteriaProvider.notifier);

  void _setQuery(String query) => _criteria.setQuery(query);

  void _clear() {
    _text.clear();
    _setQuery('');
  }

  void _toTop() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _open(SearchScope scope) {
    _criteria.setScope(scope);
    _toTop();
  }

  /// Back to the tiles.
  void _reset() {
    _criteria.reset();
    _text.clear();
    _toTop();
  }

  /// The system's back leaves a search before it leaves the page.
  Future<bool> _onBack() async {
    if (ref.read(searchCriteriaProvider).isBrowsing) return false;
    // A sheet or dialog over the tabs takes the press itself.
    final tabs = ModalRoute.of(Navigator.of(context).context);
    if (tabs != null && !tabs.isCurrent) return false;
    _reset();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final criteria = ref.watch(searchCriteriaProvider);
    final categories =
        ref.watch(categoriesProvider).value ?? const <Category>[];
    ref.listen(searchCriteriaProvider, (_, __) => _kept.clear());

    final scope = criteria.scope;
    final scopeName = scope == null ? null : _scopeName(scope, categories);
    const side = EdgeInsets.symmetric(
      horizontal: TaskaraMetrics.screenMarginCard,
    );

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: TaskaraMetrics.minTextScale,
      maxScaleFactor: TaskaraMetrics.maxTextScale,
      // Tells Android there is something to go back from; the listener below
      // does the going back, as a tab's own routes are never asked.
      child: PopScope(
        canPop: criteria.isBrowsing,
        child: BackButtonListener(
          onBackButtonPressed: _onBack,
          child: TaskaraBackground(
            child: Material(
              type: MaterialType.transparency,
              child: StatusBarStrip(
                child: CustomScrollView(
                  controller: _scroll,
                  slivers: [
                    SliverPadding(
                      padding: side.copyWith(top: headerTopSpace(context)),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _title(tokens),
                            const SizedBox(
                              height: SettingsMetrics.titleToCard,
                            ),
                            SearchField(
                              controller: _text,
                              focusNode: _focus,
                              onChanged: _setQuery,
                              onClear: _clear,
                              chip: scopeName,
                              hint: switch (scope) {
                                null => 'Search tasks and events',
                                AllTasksScope() => 'Search all tasks',
                                _ => 'Search in $scopeName',
                              },
                              onChipRemoved: () => _criteria.setScope(null),
                            ),
                          ],
                        ),
                      ),
                    ),
                    for (final sliver in criteria.isBrowsing
                        ? _tiles(tokens, categories)
                        : _results(criteria, categories))
                      SliverPadding(padding: side, sliver: sliver),
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: TaskaraMetrics.fabClearance(context),
                      ),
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

  /// Placed as the Settings tab's title is, in the Search mockup's larger size.
  Widget _title(TaskaraTokens tokens) {
    return Semantics(
      header: true,
      child: SizedBox(
        height: SettingsMetrics.titleHeight,
        child: Padding(
          padding: const EdgeInsets.only(
            left: TaskaraMetrics.screenMarginHeader -
                TaskaraMetrics.screenMarginCard,
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Search',
              style: TaskaraText.detailTitle.copyWith(color: tokens.ink),
            ),
          ),
        ),
      ),
    );
  }

  /// What the chip calls an open tile.
  String _scopeName(SearchScope scope, List<Category> categories) {
    return switch (scope) {
      AllTasksScope() => 'All tasks',
      EventsScope() => 'Events',
      StatusScope(:final status) => switch (status) {
          'ongoing' => 'Ongoing',
          'done' => 'Done',
          _ => 'Pending',
        },
      CategoryScope(:final categoryId) => categories
              .where((category) => category.id == categoryId)
              .firstOrNull
              ?.name ??
          'Deleted category',
      NoCategoryScope() => 'No category',
    };
  }

  /// A failure to load, in place of whatever would be under the field.
  List<Widget> _error() {
    return const [
      SliverPadding(
        padding: EdgeInsets.only(top: TaskaraMetrics.heroTopGap),
        sliver: SliverToBoxAdapter(child: TasksErrorCard()),
      ),
    ];
  }

  /// The tiles by status, then the rest. Nothing until the tasks and
  /// categories have loaded.
  List<Widget> _tiles(TaskaraTokens tokens, List<Category> categories) {
    return ref.watch(searchCountsProvider).when(
          loading: () => const <Widget>[],
          error: (_, __) => _error(),
          data: (counts) => [
            SliverToBoxAdapter(
              child: RepaintBoundary(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SearchSectionLabel('Status'),
                    _statusTiles(counts),
                    const SearchSectionLabel('Browse'),
                    _browseTiles(tokens, counts, categories),
                  ],
                ),
              ),
            ),
          ],
        );
  }

  Widget _statusTiles(SearchCounts counts) {
    return SearchTileGrid(
      children: [
        SearchTile(
          art: const PendingArt(),
          name: 'Pending',
          count: counts.pending,
          onTap: () => _open(const StatusScope('pending')),
        ),
        SearchTile(
          art: const OngoingArt(),
          name: 'Ongoing',
          count: counts.ongoing,
          onTap: () => _open(const StatusScope('ongoing')),
        ),
        SearchTile(
          art: const DoneArt(),
          name: 'Done',
          count: counts.done,
          onTap: () => _open(const StatusScope('done')),
        ),
      ],
    );
  }

  Widget _browseTiles(
    TaskaraTokens tokens,
    SearchCounts counts,
    List<Category> categories,
  ) {
    return SearchTileGrid(
      children: [
        SearchTile(
          art: const AllTasksArt(),
          name: 'All tasks',
          count: counts.all,
          onTap: () => _open(const AllTasksScope()),
        ),
        SearchTile(
          art: const EventsArt(),
          name: 'Events',
          count: counts.events,
          noun: 'event',
          onTap: () => _open(const EventsScope()),
        ),
        for (final category in categories)
          _categoryTile(tokens, category, counts.byCategory[category.id] ?? 0),
        if (counts.noCategory > 0)
          SearchTile(
            art: const NoCategoryArt(),
            name: 'No category',
            count: counts.noCategory,
            onTap: () => _open(const NoCategoryScope()),
          ),
      ],
    );
  }

  Widget _categoryTile(TaskaraTokens tokens, Category category, int count) {
    final art = categoryArtFor(category, fallback: tokens.indt);

    return SearchTile(
      art: CategoryArt(kind: art.kind, color: art.color),
      name: category.name,
      count: count,
      onTap: () => _open(CategoryScope(category.id)),
    );
  }

  /// The count and the card of results, or word that there are none. Nothing
  /// until the tasks and categories have loaded.
  List<Widget> _results(SearchCriteria criteria, List<Category> categories) {
    return ref.watch(searchListProvider).when(
          loading: () => const <Widget>[],
          error: (_, __) => _error(),
          data: (found) {
            final tasks = _withKept(found, criteria, categories);
            return [
              // With filters on, the way to them stays even over no tasks.
              if (tasks.isNotEmpty || _canHideTasks(criteria))
                SliverToBoxAdapter(
                  child: SearchMetaLine(
                    label: searchCountLine(tasks, criteria.scope),
                    filterCount: criteria.filterCount,
                    onTap: () => showSearchFilterSheet(context),
                  ),
                ),
              if (tasks.isNotEmpty)
                SearchResultsCard(sliver: _rows(tasks, criteria, categories))
              else
                SliverToBoxAdapter(child: _noResults(criteria)),
            ];
          },
        );
  }

  /// [found], with the kept tasks that only their status now leaves out, in
  /// their places.
  List<Task> _withKept(
    List<Task> found,
    SearchCriteria criteria,
    List<Category> categories,
  ) {
    if (_kept.isEmpty) return found;

    var anyStatus = criteria.scope is StatusScope
        ? criteria.withScope(const AllTasksScope())
        : criteria;
    for (final status in criteria.statuses) {
      anyStatus = anyStatus.toggleStatus(status);
    }
    final listed = {for (final task in found) task.id};

    return [
      for (final task in searchResults(
        ref.watch(allTasksProvider).value ?? found,
        anyStatus,
        {for (final category in categories) category.id},
        now: ref.watch(dashboardClockProvider),
      ))
        if (listed.contains(task.id) || _kept.contains(task.id)) task,
    ];
  }

  Widget _rows(
    List<Task> tasks,
    SearchCriteria criteria,
    List<Category> categories,
  ) {
    final byId = {for (final category in categories) category.id: category};
    final places = {for (final (index, task) in tasks.indexed) task.id: index};
    // The Dashboard's clock, so a task reads the same on both at any moment.
    final now = ref.watch(dashboardClockProvider);

    return SliverList.builder(
      itemCount: tasks.length,
      findChildIndexCallback: (key) => places[(key as ValueKey<String>).value],
      itemBuilder: (context, index) {
        final task = tasks[index];
        final category = byId[task.categoryId];

        if (task.isEvent) {
          return SearchEventRow(
            key: ValueKey(task.id),
            event: task,
            category: category,
            query: criteria.trimmedQuery,
            now: now,
            separated: index > 0,
          );
        }
        return SearchResultRow(
          key: ValueKey(task.id),
          task: task,
          category: category,
          query: criteria.trimmedQuery,
          firstMeta: category?.name ?? 'No category',
          secondMeta: _whenLine(task, now),
          separated: index > 0,
          onStatusTap: () => _kept.add(task.id),
        );
      },
    );
  }

  Widget _noResults(SearchCriteria criteria) {
    final what = switch (criteria.scope) {
      null => 'tasks or events',
      EventsScope() => 'events',
      _ => 'tasks',
    };

    // With filters on, they are what to loosen: the words and the tile stay.
    if (_canHideTasks(criteria)) {
      return SearchNoResults(
        title: 'No $what match these filters',
        line: 'Try removing a filter.',
        linkLabel: 'Clear filters',
        onLink: _criteria.clearFilters,
        // Under the meta line, where the card of results would start.
        top: 0,
      );
    }

    final query = criteria.trimmedQuery;

    return SearchNoResults(
      title: query.isEmpty ? 'No $what here' : 'No $what match “$query”',
      line: query.isEmpty
          ? 'Nothing matches this view yet.'
          : 'Check the spelling or try another word.',
      linkLabel: 'Clear search',
      onLink: _reset,
    );
  }
}

/// Whether a status, priority or category filter is on. A sort hides nothing.
bool _canHideTasks(SearchCriteria criteria) =>
    criteria.statuses.isNotEmpty ||
    criteria.priorities.isNotEmpty ||
    criteria.categoryIds.isNotEmpty;

/// A result's last line: when it was done, how late it is, or when it is due.
String _whenLine(Task task, DateTime now) {
  if (task.isDone) {
    final done = task.completedAt?.toLocal();
    if (done == null) return 'Done';
    // As the task sheet writes a day.
    final day = DateFormat(
      done.year == now.year ? 'EEE d MMM' : 'EEE d MMM y',
    ).format(done);
    return 'Done on $day';
  }

  final due = task.dueAt?.toLocal();
  if (due == null) return 'No date';
  final time = DateFormat('HH:mm').format(due);

  // As the Dashboard's overdue rows read: its own count of calendar days, and
  // the time for a task that fell due earlier today.
  final late = buildDashboardData([task], now, true).overdue.firstOrNull;
  if (late != null) {
    return switch (late.daysLate) {
      0 => 'Today, $time',
      1 => '1 day overdue',
      final days => '$days days overdue',
    };
  }

  final day =
      DateUtils.isSameDay(due, now) ? 'Today' : detailDateLabel(task, now);
  return task.isAllDay ? day : '$day, $time';
}
