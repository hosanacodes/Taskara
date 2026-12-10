import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/category.dart';
import '../../models/search_data.dart';
import '../../providers/category_providers.dart';
import '../../providers/search_providers.dart';
import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_text.dart';
import '../../theme/taskara_tokens.dart';
import '../../widgets/taskara/calendar/category_art.dart';
import '../../widgets/taskara/search/search_art.dart';
import '../../widgets/taskara/search/search_pieces.dart';
import '../../widgets/taskara/settings/settings_pieces.dart'
    show SettingsMetrics;
import '../../widgets/taskara/status_bar_strip.dart';
import '../../widgets/taskara/taskara_background.dart';
import '../dashboard/dashboard_screen.dart'
    show TasksErrorCard, headerTopSpace;

/// The Search tab, at `/search`: the title, the search field and, while nothing
/// is asked for, a tile for each status and category with its count of tasks.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  late final TextEditingController _text;
  final FocusNode _focus = FocusNode();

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
    super.dispose();
  }

  void _setQuery(String query) {
    ref.read(searchCriteriaProvider.notifier).setQuery(query);
  }

  void _clear() {
    _text.clear();
    _setQuery('');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final browsing = ref.watch(
      searchCriteriaProvider.select((criteria) => criteria.isBrowsing),
    );

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: TaskaraMetrics.minTextScale,
      maxScaleFactor: TaskaraMetrics.maxTextScale,
      child: TaskaraBackground(
        child: Material(
          type: MaterialType.transparency,
          child: StatusBarStrip(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                TaskaraMetrics.screenMarginCard,
                headerTopSpace(context),
                TaskaraMetrics.screenMarginCard,
                TaskaraMetrics.fabClearance(context),
              ),
              children: [
                _title(tokens),
                const SizedBox(height: SettingsMetrics.titleToCard),
                SearchField(
                  controller: _text,
                  focusNode: _focus,
                  onChanged: _setQuery,
                  onClear: _clear,
                ),
                if (browsing) ..._tiles(tokens),
              ],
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

  /// The tiles by status, then by category. Nothing until the tasks and
  /// categories have loaded.
  List<Widget> _tiles(TaskaraTokens tokens) {
    final categories =
        ref.watch(categoriesProvider).value ?? const <Category>[];

    return ref.watch(searchCountsProvider).when(
          loading: () => const <Widget>[],
          error: (_, __) => const [
            SizedBox(height: TaskaraMetrics.heroTopGap),
            TasksErrorCard(),
          ],
          data: (counts) => [
            const SearchSectionLabel('Status'),
            _statusTiles(counts),
            const SearchSectionLabel('Categories'),
            _categoryTiles(tokens, counts, categories),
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
          onTap: null,
        ),
        SearchTile(
          art: const OngoingArt(),
          name: 'Ongoing',
          count: counts.ongoing,
          onTap: null,
        ),
        SearchTile(
          art: const DoneArt(),
          name: 'Done',
          count: counts.done,
          onTap: null,
        ),
      ],
    );
  }

  Widget _categoryTiles(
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
          onTap: null,
        ),
        for (final category in categories)
          _categoryTile(tokens, category, counts.byCategory[category.id] ?? 0),
        if (counts.noCategory > 0)
          SearchTile(
            art: const NoCategoryArt(),
            name: 'No category',
            count: counts.noCategory,
            onTap: null,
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
      onTap: null,
    );
  }
}
