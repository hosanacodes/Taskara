import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../theme/taskara_metrics.dart';
import '../../../theme/taskara_text.dart';
import '../../../theme/taskara_tokens.dart';
import '../frosted_card.dart';
import '../task_tiles.dart' show taskaraTileShadows;
import '../taskara_auth_widgets.dart' show taskaraCssTextHeight;

// The magnifier and the cross from the Search mockups (24 x 24 view box).
const String _magnifier = '<svg viewBox="0 0 24 24" fill="none" '
    'stroke="currentColor" stroke-width="2.2" stroke-linecap="round" '
    'stroke-linejoin="round">'
    '<circle cx="11" cy="11" r="7"/><path d="M20 20l-3.5-3.5"/></svg>';
const String _cross = '<svg viewBox="0 0 24 24" fill="none" '
    'stroke="currentColor" stroke-width="2.8" stroke-linecap="round" '
    'stroke-linejoin="round"><path d="M7 7l10 10M17 7L7 17"/></svg>';

/// A line icon in [color], which screen readers skip.
Widget _lineIcon(String svg, double size, Color color) {
  return SvgPicture.string(
    svg,
    width: size,
    height: size,
    theme: SvgTheme(currentColor: color),
    excludeFromSemantics: true,
  );
}

/// The Search page's field: a magnifier, the words, and while there are any, a
/// round button that clears them.
///
/// It does not take focus by itself. A tap outside it closes the keyboard.
class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;

  /// The clear button was tapped; the caller empties the field.
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    const style = TaskaraText.taskPickerWheelRow;
    final textHeight =
        taskaraCssTextHeight(MediaQuery.textScalerOf(context), style);

    // The whole box counts as the field, so a tap on the magnifier or on the
    // clear button leaves the keyboard open.
    return TextFieldTapRegion(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: focusNode.requestFocus,
        child: Container(
          height: TaskaraMetrics.searchFieldHeight,
          decoration: BoxDecoration(
            color: tokens.btn,
            borderRadius:
                BorderRadius.circular(TaskaraMetrics.searchFieldRadius),
            boxShadow: taskaraTileShadows(tokens),
          ),
          child: Row(
            children: [
              const SizedBox(width: TaskaraMetrics.searchFieldSidePadding),
              _lineIcon(
                _magnifier,
                TaskaraMetrics.searchIconSize,
                tokens.mut2,
              ),
              const SizedBox(width: TaskaraMetrics.searchFieldGap),
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  onChanged: onChanged,
                  onTapOutside: (_) => focusNode.unfocus(),
                  textInputAction: TextInputAction.search,
                  style: style.copyWith(color: tokens.ink),
                  cursorColor: tokens.indt,
                  decoration: InputDecoration(
                    isCollapsed: true,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    // As tall as the box, so all of it takes the tap.
                    contentPadding: EdgeInsets.symmetric(
                      vertical:
                          (TaskaraMetrics.searchFieldHeight - textHeight) / 2,
                    ),
                    hintText: 'Search tasks',
                    hintStyle: style.copyWith(
                      fontWeight: FontWeight.w500,
                      color: tokens.mut2,
                    ),
                  ),
                ),
              ),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: controller,
                builder: (context, value, _) => value.text.isEmpty
                    ? const SizedBox(
                        width: TaskaraMetrics.searchFieldSidePadding,
                      )
                    : _ClearButton(onTap: onClear),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The round cross at the end of the field. Its tap area is the field's whole
/// height and reaches to the field's edge.
class _ClearButton extends StatelessWidget {
  const _ClearButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Semantics(
      button: true,
      label: 'Clear search',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: TaskaraMetrics.searchFieldHeight,
          alignment: Alignment.center,
          padding: const EdgeInsets.only(
            left: TaskaraMetrics.searchFieldGap,
            right: TaskaraMetrics.searchFieldSidePadding,
          ),
          child: Container(
            width: TaskaraMetrics.searchClearSize,
            height: TaskaraMetrics.searchClearSize,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: tokens.btnline,
              shape: BoxShape.circle,
            ),
            child: _lineIcon(
              _cross,
              TaskaraMetrics.searchClearIconSize,
              tokens.mut,
            ),
          ),
        ),
      ),
    );
  }
}

/// The small heading above a grid of tiles.
class SearchSectionLabel extends StatelessWidget {
  const SearchSectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Padding(
      padding: TaskaraMetrics.searchLabelPadding,
      child: Semantics(
        header: true,
        child: _Line(
          text,
          style: TaskaraText.fieldLabel.copyWith(color: tokens.mut),
        ),
      ),
    );
  }
}

/// Tiles in three columns of one width, filled row by row.
class SearchTileGrid extends StatelessWidget {
  const SearchTileGrid({super.key, required this.children});

  static const int _columns = 3;

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var first = 0; first < children.length; first += _columns) ...[
          if (first > 0) const SizedBox(height: TaskaraMetrics.searchGridGap),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = first; i < first + _columns; i++) ...[
                if (i > first)
                  const SizedBox(width: TaskaraMetrics.searchGridGap),
                // An empty place keeps the last row's tiles as narrow as the
                // others.
                Expanded(
                  child: i < children.length
                      ? children[i]
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

/// One tile of the grid: art in a small square, a name and a count of tasks.
class SearchTile extends StatelessWidget {
  const SearchTile({
    super.key,
    required this.art,
    required this.name,
    required this.count,
    required this.onTap,
  });

  final Widget art;
  final String name;
  final int count;

  /// Null for a tile that does nothing.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return MergeSemantics(
      child: Semantics(
        button: onTap != null,
        child: FrostedCard(
          radius: TaskaraMetrics.searchTileRadius,
          // Its own Material, so the splash is drawn over the card.
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius:
                  BorderRadius.circular(TaskaraMetrics.searchTileRadius),
              child: Padding(
                padding: TaskaraMetrics.searchTilePadding,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _artSquare(tokens),
                    const SizedBox(height: TaskaraMetrics.searchTileNameTop),
                    _Line(
                      name,
                      style: TaskaraText.authLink.copyWith(color: tokens.ink),
                    ),
                    const SizedBox(height: TaskaraMetrics.searchTileCountTop),
                    _Line(
                      count == 1 ? '1 task' : '$count tasks',
                      style: TaskaraText.meta.copyWith(color: tokens.mut2),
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

  Widget _artSquare(TaskaraTokens tokens) {
    return Container(
      width: TaskaraMetrics.rowTileSize,
      height: TaskaraMetrics.rowTileSize,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tokens.thumbSolid,
        borderRadius: BorderRadius.circular(TaskaraMetrics.radiusRowTile),
        boxShadow: taskaraTileShadows(tokens),
      ),
      child: art,
    );
  }
}

/// One line of text, cut off with an ellipsis, as high as the browser makes it.
class _Line extends StatelessWidget {
  const _Line(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: taskaraCssTextHeight(MediaQuery.textScalerOf(context), style),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      ),
    );
  }
}
