import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../models/calendar_data.dart' show eventFirstEntry;
import '../../../models/category.dart';
import '../../../models/search_data.dart'
    show countLabel, searchEventWhen, titleMatchRanges;
import '../../../models/task.dart';
import '../../../providers/task_providers.dart';
import '../../../screens/task/task_detail_screen.dart';
import '../../../theme/taskara_metrics.dart';
import '../../../theme/taskara_text.dart';
import '../../../theme/taskara_tokens.dart';
import '../calendar/category_art.dart';
import '../calendar/day_timeline.dart' show EventListRow;
import '../complete_circle.dart';
import '../frosted_card.dart';
import '../task_row.dart' show TaskaraTaskRow;
import '../task_tiles.dart' show taskaraTileShadows;
import '../taskara_auth_widgets.dart' show taskaraCssTextHeight;
import '../taskara_shadow.dart';
import 'search_art.dart';

// The magnifier, the cross, the sliders and the tick from the Search mockups
// (24 x 24 view box).
const String _magnifier = '<svg viewBox="0 0 24 24" fill="none" '
    'stroke="currentColor" stroke-width="2.2" stroke-linecap="round" '
    'stroke-linejoin="round">'
    '<circle cx="11" cy="11" r="7"/><path d="M20 20l-3.5-3.5"/></svg>';
const String _cross = '<svg viewBox="0 0 24 24" fill="none" '
    'stroke="currentColor" stroke-width="2.8" stroke-linecap="round" '
    'stroke-linejoin="round"><path d="M7 7l10 10M17 7L7 17"/></svg>';
const String _sliders = '<svg viewBox="0 0 24 24" fill="none" '
    'stroke="currentColor" stroke-width="2" stroke-linecap="round" '
    'stroke-linejoin="round">'
    '<path d="M4 7h10M18 7h2M4 17h2M10 17h10"/>'
    '<circle cx="16" cy="7" r="2"/><circle cx="8" cy="17" r="2"/></svg>';
const String _doneTick = '<svg viewBox="0 0 24 24" fill="none" '
    'stroke="currentColor" stroke-width="3.2" stroke-linecap="round" '
    'stroke-linejoin="round"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>';

/// A character that takes no room. With a chip the field holds one before the
/// words, so that a backspace in an empty field still has something to delete.
/// An on-screen keyboard says nothing when there is nothing to delete.
const String _marker = '​';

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

/// The Search page's field: a magnifier, the open tile's chip, the words, and
/// while there are any, a round button that clears them.
///
/// It does not take focus by itself. A tap outside it closes the keyboard.
class SearchField extends StatefulWidget {
  const SearchField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onClear,
    this.hint = 'Search tasks',
    this.chip,
    this.onChipRemoved,
  });

  /// Holds the words alone, without the chip.
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;

  /// The clear button was tapped; the caller empties the field.
  final VoidCallback onClear;

  /// Shown while there are no words.
  final String hint;

  /// The label of the chip before the words, or null for no chip.
  final String? chip;

  /// The chip was tapped, or backspace pressed with no words.
  final VoidCallback? onChipRemoved;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  /// What the text field edits: the words, after [_marker] while a chip shows.
  late final TextEditingController _typed;

  @override
  void initState() {
    super.initState();
    _typed = TextEditingController.fromValue(_valueFor(widget.controller.text))
      ..addListener(_keepCursorPastMarker);
    widget.controller.addListener(_takeWords);
  }

  @override
  void didUpdateWidget(SearchField old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_takeWords);
      widget.controller.addListener(_takeWords);
      _typed.value = _valueFor(widget.controller.text);
    } else if ((old.chip == null) != (widget.chip == null)) {
      _typed.value = _valueFor(widget.controller.text);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_takeWords);
    _typed.dispose();
    super.dispose();
  }

  TextEditingValue _valueFor(String words) {
    final text = widget.chip == null ? words : '$_marker$words';
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  /// The caller emptied or replaced the words.
  void _takeWords() {
    final words = widget.controller.text;
    if (_typed.text.replaceAll(_marker, '') != words) {
      _typed.value = _valueFor(words);
    }
  }

  void _keepCursorPastMarker() {
    final value = _typed.value;
    if (value.text.startsWith(_marker) &&
        value.selection.isCollapsed &&
        value.selection.baseOffset == 0) {
      _typed.selection = const TextSelection.collapsed(offset: _marker.length);
    }
  }

  void _onTyped(String text) {
    if (widget.chip != null && text.isEmpty) {
      // With no words, the marker was all there was to delete.
      if (widget.controller.text.isEmpty) {
        widget.onChipRemoved?.call();
        return;
      }
      // The words and the marker went together: the chip stays.
      _typed.value = _valueFor('');
    }

    final words = text.replaceAll(_marker, '');
    if (words == widget.controller.text) return;
    widget.controller.text = words;
    widget.onChanged(words);
  }

  /// A tap on the box beside the words. Unlike asking for focus alone, this also
  /// brings back a keyboard that was closed while the field kept its focus.
  void _tapBox() {
    final editable = widget.focusNode.context
        ?.findAncestorStateOfType<EditableTextState>();
    if (editable == null) {
      widget.focusNode.requestFocus();
    } else {
      editable.requestKeyboard();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final chip = widget.chip;
    const style = TaskaraText.taskPickerWheelRow;
    final hintStyle = style.copyWith(
      fontWeight: FontWeight.w500,
      color: tokens.mut2,
    );
    final textHeight =
        taskaraCssTextHeight(MediaQuery.textScalerOf(context), style);

    final field = TextField(
      controller: _typed,
      focusNode: widget.focusNode,
      onChanged: _onTyped,
      onTapOutside: (_) => widget.focusNode.unfocus(),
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
          vertical: (TaskaraMetrics.searchFieldHeight - textHeight) / 2,
        ),
        // With a chip the field is never empty, so the hint is drawn below.
        hintText: chip == null ? widget.hint : null,
        hintStyle: hintStyle,
      ),
    );

    // The whole box counts as the field, so a tap on the magnifier, the chip
    // or the clear button leaves the keyboard open.
    return TextFieldTapRegion(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: _tapBox,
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
              if (chip != null) ...[
                _Chip(label: chip, onRemove: widget.onChipRemoved),
                const SizedBox(width: TaskaraMetrics.searchFieldGap),
              ],
              Expanded(
                // Keyed, so the text field keeps its keyboard when the chip
                // beside it comes or goes.
                key: const ValueKey('words'),
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: widget.controller,
                      builder: (context, value, _) =>
                          chip != null && value.text.isEmpty
                              ? Text(
                                  widget.hint,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: hintStyle,
                                )
                              : const SizedBox.shrink(),
                    ),
                    field,
                  ],
                ),
              ),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: widget.controller,
                builder: (context, value, _) => value.text.isEmpty
                    ? const SizedBox(
                        width: TaskaraMetrics.searchFieldSidePadding,
                      )
                    : _ClearButton(onTap: widget.onClear),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The open tile's name and a small cross. A tap anywhere on it removes it,
/// and its tap area is the field's whole height.
class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.onRemove});

  final String label;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Semantics(
      button: true,
      label: 'Remove $label',
      excludeSemantics: true,
      onTap: onRemove,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onRemove,
        child: SizedBox(
          height: TaskaraMetrics.searchFieldHeight,
          child: Center(
            widthFactor: 1,
            child: Container(
              height: TaskaraMetrics.searchChipHeight,
              constraints: const BoxConstraints(
                maxWidth: TaskaraMetrics.searchChipMaxWidth,
              ),
              padding: TaskaraMetrics.searchChipPadding,
              decoration: BoxDecoration(
                color: tokens.chipind,
                borderRadius: BorderRadius.circular(
                  TaskaraMetrics.searchChipHeight / 2,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TaskaraText.authSwitchAction
                          .copyWith(color: tokens.indt),
                    ),
                  ),
                  const SizedBox(width: TaskaraMetrics.searchChipGap),
                  _lineIcon(
                    _cross,
                    TaskaraMetrics.searchClearIconSize,
                    tokens.indt,
                  ),
                ],
              ),
            ),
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

/// One tile of the grid: art in a small square, a name and a count of tasks, or
/// of what [noun] says.
class SearchTile extends StatelessWidget {
  const SearchTile({
    super.key,
    required this.art,
    required this.name,
    required this.count,
    this.noun = 'task',
    required this.onTap,
  });

  final Widget art;
  final String name;
  final int count;

  /// What is counted, for one of it.
  final String noun;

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
                      countLabel(count, noun),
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

/// The line above the results: how many there are, and the way to filter and
/// sort them.
class SearchMetaLine extends StatelessWidget {
  const SearchMetaLine({
    super.key,
    required this.label,
    required this.filterCount,
    required this.onTap,
  });

  /// How many results there are, in words.
  final String label;

  /// How many filters are on.
  final int filterCount;

  /// Null while there is nothing to open.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final color = filterCount > 0 ? tokens.indt : tokens.mut2;
    final filterLabel = switch (filterCount) {
      0 => 'Filter and sort',
      1 => '1 filter',
      _ => '$filterCount filters',
    };
    const around = TaskaraMetrics.searchLabelPadding;

    return Row(
      children: [
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              left: around.left,
              top: around.top,
              bottom: around.bottom,
            ),
            child: _Line(
              label,
              style: TaskaraText.fieldLabel.copyWith(color: tokens.mut),
            ),
          ),
        ),
        Semantics(
          button: onTap != null,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            // The space round the words takes the tap too.
            child: Padding(
              padding: around,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _lineIcon(
                    _sliders,
                    TaskaraMetrics.searchFilterIconSize,
                    color,
                  ),
                  const SizedBox(width: TaskaraMetrics.searchFilterIconGap),
                  _Line(
                    filterLabel,
                    style: TaskaraText.authDivider.copyWith(color: color),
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

/// A group of the filter sheet: a small label over pills that wrap.
class SearchFilterGroup extends StatelessWidget {
  const SearchFilterGroup({
    super.key,
    required this.label,
    required this.pills,
  });

  final String label;
  final List<Widget> pills;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: _Line(
            label,
            style: TaskaraText.fieldLabel.copyWith(color: tokens.mut),
          ),
        ),
        const SizedBox(height: TaskaraMetrics.searchFilterLabelGap),
        Wrap(
          spacing: TaskaraMetrics.searchFilterPillGap,
          runSpacing: TaskaraMetrics.searchFilterPillGap,
          children: pills,
        ),
      ],
    );
  }
}

/// A choice of the filter sheet: solid indigo when chosen, outlined when not.
class SearchFilterPill extends StatelessWidget {
  const SearchFilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final radius =
        BorderRadius.circular(TaskaraMetrics.searchFilterPillHeight / 2);

    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        child: Container(
          height: TaskaraMetrics.searchFilterPillHeight,
          decoration: BoxDecoration(
            color: selected ? tokens.sheetAction : tokens.btn,
            borderRadius: radius,
            border: selected
                ? null
                : Border.all(
                    color: tokens.btnline,
                    width: TaskaraMetrics.buttonBorderWidth,
                  ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: radius,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: TaskaraMetrics.searchFilterPillSidePadding,
                ),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TaskaraText.authSwitchAction.copyWith(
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

/// The results' card, as a sliver, so that its rows are built only as they
/// come on screen. It looks as [FrostedCard] does inside a scroll view; that
/// one is a single box, built and painted whole.
class SearchResultsCard extends StatelessWidget {
  const SearchResultsCard({super.key, required this.sliver});

  /// The rows.
  final Widget sliver;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return DecoratedSliver(
      decoration: _FrostDecoration(tokens.frostCard),
      sliver: SliverPadding(
        padding: const EdgeInsets.all(TaskaraFrost.borderWidth)
            .add(TaskaraMetrics.searchResultsPadding),
        sliver: sliver,
      ),
    );
  }
}

class _FrostDecoration extends Decoration {
  const _FrostDecoration(this.frost);

  final TaskaraFrost frost;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _FrostPainter(frost);

  @override
  bool operator ==(Object other) =>
      other is _FrostDecoration && other.frost == frost;

  @override
  int get hashCode => frost.hashCode;
}

/// Shadow outside the card, gradient fill, inner top highlight and border, in
/// CSS paint order.
class _FrostPainter extends BoxPainter {
  _FrostPainter(this.frost);

  final TaskaraFrost frost;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size!;
    final outer = BorderRadius.circular(TaskaraMetrics.radiusSectionCard)
        .toRRect(offset & size);
    final inner = outer.deflate(TaskaraFrost.borderWidth);

    for (final css in frost.shadow) {
      final shadow = taskaraShadow(
        x: css.offset.dx,
        y: css.offset.dy,
        blur: css.blurRadius, // tokens hold the CSS blur value
        color: css.color,
      );
      final reach = shadow.offset.distance + shadow.blurSigma * 3;
      canvas
        ..save()
        ..clipPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(outer.outerRect.inflate(reach))
            ..addRRect(outer),
        )
        ..drawRRect(outer.shift(shadow.offset), shadow.toPaint())
        ..restore();
    }

    canvas
      ..drawRRect(
        outer,
        Paint()
          ..shader = ui.Gradient.linear(
            offset.translate(0, TaskaraFrost.borderWidth),
            offset.translate(0, size.height - TaskaraFrost.borderWidth),
            [frost.fillTop, frost.fillBottom],
          ),
      )
      ..drawPath(
        Path.combine(
          PathOperation.difference,
          Path()..addRRect(inner),
          Path()
            ..addRRect(
              inner.shift(const Offset(0, TaskaraFrost.highlightHeight)),
            ),
        ),
        Paint()..color = frost.highlight,
      )
      ..drawDRRect(outer, inner, Paint()..color = frost.border);
  }
}

/// A task's tile in the results: the category colour along the top edge and
/// the category's art under it, as in the Calendar's rows. A task with no
/// category has the grey drawing and no colour.
class SearchRowTile extends StatelessWidget {
  const SearchRowTile({super.key, required this.category});

  /// The task's category, when it still exists.
  final Category? category;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final category = this.category;
    final art = category == null
        ? null
        : categoryArtFor(category, fallback: tokens.indt);

    return Container(
      width: TaskaraMetrics.rowTileSize,
      height: TaskaraMetrics.rowTileSize,
      decoration: BoxDecoration(
        color: tokens.thumbSolid,
        borderRadius: BorderRadius.circular(TaskaraMetrics.radiusRowTile),
        boxShadow: taskaraTileShadows(tokens),
      ),
      child: CustomPaint(
        painter: art == null ? null : _TileEdgePainter(art.color),
        child: Stack(
          children: [
            Positioned(
              top: TaskaraMetrics.calendarTileEdge,
              left: 0,
              right: 0,
              height: TaskaraMetrics.calendarArtBoxHeight,
              child: Center(
                child: art == null
                    ? const NoCategoryArt()
                    : CategoryArt(kind: art.kind, color: art.color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The colour along a tile's top edge, following its corners.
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

/// One task in the results. A tap opens its sheet; its circle marks it done,
/// or open again. A done row is struck through and dimmed where it is.
class SearchResultRow extends ConsumerStatefulWidget {
  const SearchResultRow({
    super.key,
    required this.task,
    required this.category,
    required this.query,
    required this.firstMeta,
    required this.secondMeta,
    required this.separated,
    required this.onStatusTap,
  });

  final Task task;

  /// The task's category, when it still exists.
  final Category? category;

  /// What was typed: where the title holds it, it is indigo.
  final String query;

  final String firstMeta;
  final String secondMeta;

  /// Whether another row is above, to draw a line between them.
  final bool separated;

  /// The circle was tapped; nothing is saved yet.
  final VoidCallback onStatusTap;

  @override
  ConsumerState<SearchResultRow> createState() => _SearchResultRowState();
}

/// Completing runs as it does in the Calendar: the circle fills and bounces,
/// the title is struck through while the text dims, and only then is the task
/// saved as done.
class _SearchResultRowState extends ConsumerState<SearchResultRow>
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

  /// Set while a tap on the circle is being carried out.
  bool _saving = false;

  @override
  void didUpdateWidget(SearchResultRow old) {
    super.didUpdateWidget(old);
    // Open again, by the circle or from the task sheet.
    if (old.task.isDone && !widget.task.isDone) _sequence.value = 0;
  }

  @override
  void dispose() {
    _circle.dispose();
    _strike.dispose();
    _sequence.dispose();
    super.dispose();
  }

  Future<void> _complete() async {
    if (_saving) return;
    widget.onStatusTap();
    setState(() => _saving = true);

    // Taken now: the row may be gone by the time the task is saved.
    final notifier = ref.read(taskNotifierProvider.notifier);
    // Only the id leaves this row: its task has no tags or sub-tasks, so it
    // must never be saved back.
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
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _reopen() async {
    if (_saving) return;
    widget.onStatusTap();
    setState(() => _saving = true);
    try {
      await ref
          .read(taskNotifierProvider.notifier)
          .updateStatus(widget.task.id, 'pending');
    } catch (_) {
      // It stays done.
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final task = widget.task;
    final animate = !MediaQuery.disableAnimationsOf(context);

    final Widget circle;
    final Animation<double> struck;
    if (task.isDone) {
      circle = _DoneCircle(onTap: _reopen);
      struck = kAlwaysCompleteAnimation;
    } else {
      circle = CompleteCircle(
        color: task.isOverdue ? TaskaraAccents.coralDot : tokens.amb,
        doneColor: TaskaraAccents.green,
        fill: animate ? _circle : null,
        onTap: _complete,
      );
      struck = animate ? _strike : kAlwaysDismissedAnimation;
    }

    final row = Material(
      type: MaterialType.transparency,
      child: InkWell(
        // Closed to taps while a status is being saved.
        onTap: _saving ? null : () => TaskDetailScreen.show(context, task.id),
        borderRadius: BorderRadius.circular(TaskaraMetrics.radiusRowTile),
        child: TaskaraTaskRow(
          tile: SearchRowTile(category: widget.category),
          title: task.title,
          titleSpan: _matchedTitle(task.title, widget.query, tokens),
          firstMeta: widget.firstMeta,
          secondMeta: widget.secondMeta,
          trailing: circle,
          strike: struck,
        ),
      ),
    );

    return _separatedRow(tokens, separated: widget.separated, row: row);
  }
}

/// One event in the results, as the Dashboard lists it, with where the title
/// holds the query in indigo.
class SearchEventRow extends StatelessWidget {
  const SearchEventRow({
    super.key,
    required this.event,
    required this.category,
    required this.query,
    required this.now,
    required this.separated,
  });

  final Task event;

  /// The event's category, when it still exists.
  final Category? category;

  /// These two as in [SearchResultRow].
  final String query;
  final bool separated;

  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final entry = eventFirstEntry(event, now);

    return _separatedRow(
      tokens,
      separated: separated,
      row: EventListRow(
        entry: entry,
        category: category,
        when: searchEventWhen(entry, now),
        titleSpan: _matchedTitle(event.title, query, tokens),
      ),
    );
  }
}

/// [row], under a line when it is [separated] from another above it. The Search
/// mockups draw that line the whole way across.
Widget _separatedRow(
  TaskaraTokens tokens, {
  required bool separated,
  required Widget row,
}) {
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (separated)
        Container(
          height: TaskaraMetrics.sectionDividerHeight,
          color: tokens.btnline,
        ),
      // Keyed, so the row keeps its state when the line above comes or goes.
      KeyedSubtree(key: const ValueKey('row'), child: row),
    ],
  );
}

/// [title], with every place [query] is found in indigo.
InlineSpan _matchedTitle(String title, String query, TaskaraTokens tokens) {
  final spans = <TextSpan>[];
  var from = 0;
  for (final (:start, :end) in titleMatchRanges(title, query)) {
    if (start > from) {
      spans.add(TextSpan(text: title.substring(from, start)));
    }
    spans.add(
      TextSpan(
        text: title.substring(start, end),
        style: TextStyle(color: tokens.indt),
      ),
    );
    from = end;
  }
  if (from < title.length) spans.add(TextSpan(text: title.substring(from)));
  return TextSpan(children: spans);
}

/// A done task's circle: solid green with a white tick. A tap opens the task
/// again.
class _DoneCircle extends StatelessWidget {
  const _DoneCircle({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Mark not done',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: TaskaraMetrics.completeCircleSize,
          height: TaskaraMetrics.completeCircleSize,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: TaskaraAccents.green,
            shape: BoxShape.circle,
          ),
          child: _lineIcon(
            _doneTick,
            TaskaraMetrics.completeCircleTickSize,
            TaskaraAccents.heroText,
          ),
        ),
      ),
    );
  }
}

/// Nothing found: a magnifier, what happened, what to try, and the way out.
class SearchNoResults extends StatelessWidget {
  const SearchNoResults({
    super.key,
    required this.title,
    required this.line,
    required this.linkLabel,
    required this.onLink,
    this.top = TaskaraMetrics.searchEmptyTop,
  });

  final String title;
  final String line;

  /// The way out, and what a tap on it does.
  final String linkLabel;
  final VoidCallback onLink;

  /// The space above the magnifier.
  final double top;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Padding(
      padding: EdgeInsets.only(
        top: top,
        left: TaskaraMetrics.searchEmptySidePadding,
        right: TaskaraMetrics.searchEmptySidePadding,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: TaskaraMetrics.searchEmptyArtSize,
            height: TaskaraMetrics.searchEmptyArtSize,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: tokens.thumbSolid,
              borderRadius:
                  BorderRadius.circular(TaskaraMetrics.searchEmptyArtRadius),
              boxShadow: taskaraTileShadows(tokens),
            ),
            child: const NoResultsArt(),
          ),
          const SizedBox(height: TaskaraMetrics.searchEmptyTitleTop),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TaskaraText.taskPickerWheelChosen.copyWith(
              letterSpacing: TaskaraMetrics.searchEmptyTitleSpacing,
              color: tokens.ink,
            ),
          ),
          const SizedBox(height: TaskaraMetrics.searchEmptyLineTop),
          Text(
            line,
            textAlign: TextAlign.center,
            style: TaskaraText.body.copyWith(
              height: TaskaraMetrics.searchEmptyLineHeight,
              color: tokens.mut2,
            ),
          ),
          const SizedBox(
            height: TaskaraMetrics.searchEmptyLinkTop -
                TaskaraMetrics.searchEmptyLinkReach,
          ),
          Semantics(
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onLink,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: TaskaraMetrics.searchEmptyLinkReach,
                ),
                child: Text(
                  linkLabel,
                  style: TaskaraText.authLink.copyWith(color: tokens.indt),
                ),
              ),
            ),
          ),
        ],
      ),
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
