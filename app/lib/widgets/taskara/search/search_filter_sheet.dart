import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/category.dart';
import '../../../models/search_data.dart';
import '../../../providers/category_providers.dart';
import '../../../providers/search_providers.dart';
import '../../../theme/taskara_metrics.dart';
import '../../../theme/taskara_text.dart';
import '../../../theme/taskara_tokens.dart';
import '../sheet/taskara_sheet.dart';
import '../taskara_auth_widgets.dart' show taskaraCssTextHeight;
import '../taskara_shadow.dart';
import 'search_pieces.dart';

const List<(SearchSort, String)> _sorts = [
  (SearchSort.dueDate, 'Due date'),
  (SearchSort.priority, 'Priority'),
  (SearchSort.created, 'Created'),
  (SearchSort.aToZ, 'A to Z'),
];

/// The Events tile's, which has no priority to sort by.
const List<(SearchSort, String)> _eventSorts = [
  (SearchSort.dueDate, 'Date'),
  (SearchSort.created, 'Created'),
  (SearchSort.aToZ, 'A to Z'),
];

const List<(String, String)> _statuses = [
  ('pending', 'Pending'),
  ('ongoing', 'Ongoing'),
  ('done', 'Done'),
];

const List<(String, String)> _priorities = [
  ('low', 'Low'),
  ('medium', 'Medium'),
  ('high', 'High'),
  ('urgent', 'Urgent'),
];

/// Opens the Search page's "Filter and sort" sheet. What is chosen in it
/// applies only on its button; closing it any other way leaves the search as
/// it was.
Future<void> showSearchFilterSheet(BuildContext context) {
  // Or the keyboard would come back when the sheet closes.
  FocusManager.instance.primaryFocus?.unfocus();
  return showTaskaraSheet<void>(context, builder: (_) => const _FilterSheet());
}

class _FilterSheet extends ConsumerStatefulWidget {
  const _FilterSheet();

  @override
  ConsumerState<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<_FilterSheet> {
  /// The choices as they stand in the sheet, not yet applied.
  late SearchCriteria _draft;

  /// How many tasks, or in the Events tile events, [_draft] lists. The last
  /// number stays while a new one is on its way.
  int _count = 0;

  @override
  void initState() {
    super.initState();
    _draft = ref.read(searchCriteriaProvider);
  }

  void _change(SearchCriteria draft) => setState(() => _draft = draft);

  void _apply() {
    // A second tap while the sheet is leaving does nothing.
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    ref.read(searchCriteriaProvider.notifier).set(_draft);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<TaskaraTokens>()!;
    _count = ref.watch(searchResultCountProvider(_draft)).value ?? _count;
    final categories =
        ref.watch(categoriesProvider).value ?? const <Category>[];

    // This sheet's fill is flat, where the usual short sheet's shades.
    final fill = theme.brightness == Brightness.dark
        ? TaskaraMetrics.searchFilterDarkFill
        : tokens.sheetChoiceFill;

    // A short sheet puts no limit on its content's height, so it is held here
    // to what is left under the sheet's top and its handle.
    final room = MediaQuery.sizeOf(context).height -
        TaskaraMetrics.sheetTop -
        TaskaraMetrics.sheetTopLineWidth -
        TaskaraMetrics.sheetHandleTop -
        TaskaraMetrics.sheetHandleHeight;
    const around = TaskaraMetrics.searchFilterPadding;
    const reach = TaskaraMetrics.searchFilterClearReach;

    return Theme(
      data: theme.copyWith(
        extensions: {
          ...theme.extensions,
          TaskaraTokens: tokens.copyWith(
            sheetFillTop: fill,
            sheetFillBottom: fill,
          ),
        }.values,
      ),
      child: TaskaraSheet.short(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: room),
          child: Padding(
            padding: around.copyWith(
              // The header is taller than its words by the reach of its link.
              top: around.top - reach,
              bottom: around.bottom + MediaQuery.viewPaddingOf(context).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _header(tokens),
                const SizedBox(
                  height: TaskaraMetrics.searchFilterGroupTop - reach,
                ),
                // The groups scroll when they are too tall; the header and the
                // button stay where they are.
                Flexible(child: _groups(categories)),
                const SizedBox(height: TaskaraMetrics.searchFilterButtonTop),
                _ShowButton(
                  label: 'Show ${countLabel(
                    _count,
                    _draft.scope is EventsScope ? 'event' : 'task',
                  )}',
                  onTap: _apply,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(TaskaraTokens tokens) {
    final title = TaskaraText.taskPickerWheelChosen.copyWith(
      letterSpacing: TaskaraMetrics.searchFilterTitleSpacing,
      color: tokens.ink,
    );

    return SizedBox(
      height: taskaraCssTextHeight(MediaQuery.textScalerOf(context), title) +
          2 * TaskaraMetrics.searchFilterClearReach,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Semantics(
                header: true,
                child: Text(
                  'Filter and sort',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: title,
                ),
              ),
            ),
          ),
          Semantics(
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _change(_draft.clearFilters()),
              child: Container(
                alignment: Alignment.center,
                padding: const EdgeInsets.only(
                  left: TaskaraMetrics.searchFilterClearReach,
                ),
                child: Text(
                  'Clear all',
                  style: TaskaraText.authLink.copyWith(color: tokens.indt),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The groups, without those the open tile already settles.
  Widget _groups(List<Category> categories) {
    final scope = _draft.scope;
    final ofEvents = scope is EventsScope;
    final groups = [
      SearchFilterGroup(
        label: 'Sort by',
        pills: [
          for (final (sort, label) in ofEvents ? _eventSorts : _sorts)
            SearchFilterPill(
              label: label,
              selected: _draft.sort == sort,
              onTap: () => _change(_draft.withSort(sort)),
            ),
        ],
      ),
      if (!ofEvents && scope is! StatusScope)
        SearchFilterGroup(
          label: 'Status',
          pills: [
            for (final (status, label) in _statuses)
              SearchFilterPill(
                label: label,
                selected: _draft.statuses.contains(status),
                onTap: () => _change(_draft.toggleStatus(status)),
              ),
          ],
        ),
      if (!ofEvents)
        SearchFilterGroup(
          label: 'Priority',
          pills: [
            for (final (priority, label) in _priorities)
              SearchFilterPill(
                label: label,
                selected: _draft.priorities.contains(priority),
                onTap: () => _change(_draft.togglePriority(priority)),
              ),
          ],
        ),
      if (scope is! CategoryScope &&
          scope is! NoCategoryScope &&
          categories.isNotEmpty)
        SearchFilterGroup(
          label: 'Category',
          pills: [
            for (final category in categories)
              SearchFilterPill(
                label: category.name,
                selected: _draft.categoryIds.contains(category.id),
                onTap: () => _change(_draft.toggleCategory(category.id)),
              ),
          ],
        ),
    ];

    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(overscroll: false),
      child: SingleChildScrollView(
        // Takes no drag while the groups fit, so a pull on them closes the
        // sheet.
        physics: const ClampingScrollPhysics(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, group) in groups.indexed) ...[
              if (index > 0)
                const SizedBox(height: TaskaraMetrics.searchFilterGroupTop),
              group,
            ],
          ],
        ),
      ),
    );
  }
}

/// "Show N tasks", or events: the sheet's indigo button, a little lower and with a softer
/// shadow than the app's other primary buttons.
class _ShowButton extends StatelessWidget {
  const _ShowButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final corners = BorderRadius.circular(TaskaraMetrics.radiusPrimaryButton);

    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Container(
          height: TaskaraMetrics.searchFilterButtonHeight,
          decoration: BoxDecoration(
            color: tokens.sheetAction,
            borderRadius: corners,
            boxShadow: [
              for (final shadow in TaskaraMetrics.searchFilterButtonShadow)
                taskaraShadow(
                  x: shadow.offset.dx,
                  y: shadow.offset.dy,
                  blur: shadow.blurRadius, // the metrics hold the CSS value
                  color: shadow.color,
                ),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: corners,
              child: Center(
                child: Text(
                  label,
                  style: TaskaraText.rowTitle.copyWith(
                    color: TaskaraAccents.primaryButtonText,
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
