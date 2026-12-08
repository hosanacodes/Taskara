import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/category.dart';
import '../../providers/auth_providers.dart';
import '../../providers/category_providers.dart';
import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_text.dart';
import '../../theme/taskara_tokens.dart';
import '../../widgets/taskara/calendar/category_art.dart';
import '../../widgets/taskara/frosted_card.dart';
import '../../widgets/taskara/sheet/sheet_pieces.dart';
import '../../widgets/taskara/sheet/taskara_sheet.dart';
import 'task_form_pickers.dart' show CategoryTileFace;

/// Opens the short sheet that makes a category. Gives the id of the category it
/// made, or of the one that already had the name, and null if it was closed.
Future<String?> showNewCategorySheet(BuildContext context) {
  return showTaskaraSheet<String>(
    context,
    builder: (_) => const _NewCategorySheet(),
  );
}

/// The colour a category made with [kind] takes.
Color _colourOf(CategoryArtKind kind) =>
    TaskaraAccents.categoryColours[kind.index];

/// [colour] as a category saves it, e.g. '#42A5F5'.
String _hex(Color colour) {
  final rgb = colour.toARGB32() & 0xFFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

class _NewCategorySheet extends ConsumerStatefulWidget {
  const _NewCategorySheet();

  @override
  ConsumerState<_NewCategorySheet> createState() => _NewCategorySheetState();
}

class _NewCategorySheetState extends ConsumerState<_NewCategorySheet> {
  final TextEditingController _name = TextEditingController();
  final FocusNode _nameFocus = FocusNode();
  final GlobalKey<ScaffoldMessengerState> _messenger = GlobalKey();

  late CategoryArtKind _kind;

  /// Set once "Add category" has been taken up, so that it is taken up once.
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _kind = _firstUnused(_categories);
  }

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  List<Category> get _categories =>
      ref.read(categoriesProvider).value ?? const <Category>[];

  /// The first art that none of [categories] shows, or the first of all when
  /// each is shown.
  static CategoryArtKind _firstUnused(List<Category> categories) {
    final shown = {
      for (final category in categories)
        categoryArtFor(category, fallback: _colourOf(CategoryArtKind.checklist))
            .kind,
    };
    return CategoryArtKind.values.firstWhere(
      (kind) => !shown.contains(kind),
      orElse: () => CategoryArtKind.values.first,
    );
  }

  Future<void> _add() async {
    final name = _name.text.trim();
    if (_saving || name.isEmpty) return;

    final key = name.toLowerCase();
    final existing = _categories
        .where((category) => category.name.trim().toLowerCase() == key)
        .firstOrNull;
    if (existing != null) {
      _saving = true;
      Navigator.of(context).pop(existing.id);
      return;
    }

    setState(() => _saving = true);
    final Category made;
    try {
      made = await ref.read(categoryNotifierProvider.notifier).createCategory(
            userId: ref.read(currentUserIdProvider) ?? 'guest',
            name: name,
            colour: _hex(_colourOf(_kind)),
            icon: _kind.name,
          );
    } catch (error) {
      debugPrint('Adding a category failed: $error');
      if (!mounted) return;
      setState(() => _saving = false);
      _showFailure();
      return;
    }
    // Not if the sheet is already on its way out: that pop would close the form.
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.of(context).pop(made.id);
    }
  }

  void _showFailure() {
    _messenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text("Couldn't add category. Try again."),
          // Clear of the button, so that it can be pressed again.
          behavior: SnackBarBehavior.floating,
          margin: EdgeInsets.fromLTRB(
            TaskaraMetrics.sheetSidePadding,
            0,
            TaskaraMetrics.sheetSidePadding,
            TaskaraMetrics.newCategoryPadding.bottom +
                TaskaraMetrics.sheetActionHeight +
                TaskaraMetrics.newCategoryMessageGap,
          ),
        ),
      );
  }

  void _choose(CategoryArtKind kind) {
    if (_saving) return;
    setState(() => _kind = kind);
  }

  @override
  Widget build(BuildContext context) {
    // Kept current for the check that "Add category" makes.
    ref.watch(categoriesProvider);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    // What the keyboard leaves for the content under the sheet's handle.
    final room = MediaQuery.sizeOf(context).height -
        keyboard -
        TaskaraMetrics.sheetTop -
        TaskaraMetrics.sheetTopLineWidth -
        TaskaraMetrics.sheetHandleTop -
        TaskaraMetrics.sheetHandleHeight;

    return PopScope<Object?>(
      // The scrim and Back wait for a save that is under way.
      canPop: !_saving,
      child: ScaffoldMessenger(
        key: _messenger,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // The sheet's bottom edge rides on the keyboard.
            Padding(
              padding: EdgeInsets.only(bottom: keyboard),
              child: TaskaraSheet.short(
                child: _content(math.max(0, room)),
              ),
            ),
            // Holds this sheet's snack bar. It takes no taps.
            const IgnorePointer(child: Scaffold()),
          ],
        ),
      ),
    );
  }

  Widget _content(double room) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    const padding = TaskaraMetrics.newCategoryPadding;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: room),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Scrolls only where the keyboard leaves too little room, so that the
          // button stays in sight. The padding is inside it, and nothing is
          // clipped while it all fits, so the cards keep their shadows.
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                padding.left,
                padding.top,
                padding.right,
                TaskaraMetrics.newCategoryButtonTop,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: TaskaraMetrics.detailInset,
                    ),
                    child: Semantics(
                      header: true,
                      child: Text(
                        'New category',
                        style: TaskaraText.newCategoryTitle.copyWith(
                          color: tokens.ink,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: TaskaraMetrics.newCategoryNameCardTop),
                  _NameCard(controller: _name, focusNode: _nameFocus),
                  const SizedBox(height: TaskaraMetrics.detailCardGap),
                  _IconCard(selected: _kind, onSelect: _choose),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              padding.left,
              0,
              padding.right,
              // Nothing while the keyboard covers the system's inset.
              padding.bottom + MediaQuery.paddingOf(context).bottom,
            ),
            // A node of its own, or a screen reader takes the whole sheet, which
            // listens for pulls, to be the button.
            child: Semantics(
              container: true,
              child: _AddButton(name: _name, onAdd: _add),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Name" over the field it is typed in, focused as the sheet opens.
class _NameCard extends StatelessWidget {
  const _NameCard({required this.controller, required this.focusNode});

  final TextEditingController controller;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final style = TaskaraText.newCategoryField.copyWith(color: tokens.ink);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: focusNode.requestFocus,
      child: FrostedCard(
        radius: TaskaraMetrics.detailCardRadius,
        padding: TaskaraMetrics.newCategoryNameCardPadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Name',
              style: TaskaraText.newCategoryLabel.copyWith(color: tokens.mut2),
            ),
            const SizedBox(height: TaskaraMetrics.newCategoryFieldTop),
            TextField(
              controller: controller,
              focusNode: focusNode,
              autofocus: true,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.done,
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: [
                FilteringTextInputFormatter.singleLineFormatter,
                LengthLimitingTextInputFormatter(
                  TaskaraMetrics.newCategoryNameMaxLength,
                ),
              ],
              style: style,
              cursorColor: tokens.indt,
              cursorWidth: TaskaraMetrics.taskFormCursorWidth,
              cursorRadius: const Radius.circular(
                TaskaraMetrics.taskFormCursorRadius,
              ),
              decoration: const InputDecoration.collapsed(hintText: null),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Icon" over the twelve arts, each in its own colour.
class _IconCard extends StatelessWidget {
  const _IconCard({required this.selected, required this.onSelect});

  final CategoryArtKind selected;
  final ValueChanged<CategoryArtKind> onSelect;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    const columns = TaskaraMetrics.newCategoryGridColumns;
    const kinds = CategoryArtKind.values;

    return FrostedCard(
      radius: TaskaraMetrics.detailCardRadius,
      padding: TaskaraMetrics.newCategoryIconCardPadding,
      // Press feedback shows over the card's fill.
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Icon',
              style: TaskaraText.newCategoryLabel.copyWith(color: tokens.mut2),
            ),
            const SizedBox(height: TaskaraMetrics.newCategoryGridTop),
            for (var first = 0; first < kinds.length; first += columns) ...[
              if (first > 0)
                const SizedBox(height: TaskaraMetrics.newCategoryGridRowGap),
              Row(
                children: [
                  for (final kind in kinds.sublist(first, first + columns))
                    Expanded(
                      child: Center(
                        child: _IconChoice(
                          kind: kind,
                          selected: kind == selected,
                          onTap: () => onSelect(kind),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _IconChoice extends StatelessWidget {
  const _IconChoice({
    required this.kind,
    required this.selected,
    required this.onTap,
  });

  final CategoryArtKind kind;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        // The tile has no name under it, so a screen reader is given one.
        label: '${kind.name} icon',
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(
            TaskaraMetrics.taskFormCategoryTileRadius,
          ),
          child: CategoryTileFace(
            kind: kind,
            color: _colourOf(kind),
            selected: selected,
          ),
        ),
      ),
    );
  }
}

/// "Add category", dimmed and off until the name says something.
class _AddButton extends StatelessWidget {
  const _AddButton({required this.name, required this.onAdd});

  final TextEditingController name;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: name,
      builder: (context, value, _) {
        final ready = value.text.trim().isNotEmpty;
        return Opacity(
          opacity: ready ? 1 : TaskaraMetrics.taskFormDisabledOpacity,
          child: SheetActionButton.primary(
            label: 'Add category',
            onTap: ready ? onAdd : null,
            flat: !ready,
          ),
        );
      },
    );
  }
}
