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

/// Opens the short sheet that edits [category]: the same sheet as the new one,
/// filled in. Its "Delete category" closes it and asks before deleting.
Future<void> showEditCategorySheet(
  BuildContext context,
  Category category,
) async {
  final delete = await showTaskaraSheet<bool>(
    context,
    builder: (_) => _NewCategorySheet(editing: category),
  );
  if (delete != true || !context.mounted) return;
  await showTaskaraSheet<void>(
    context,
    builder: (_) => _DeleteCategorySheet(category: category),
  );
}

/// The colour a category made with [kind] takes.
Color _colourOf(CategoryArtKind kind) =>
    TaskaraAccents.categoryColours[kind.index];

/// The art [category] shows: its saved icon, or what its name gives it.
CategoryArtKind _kindOf(Category category) =>
    categoryArtFor(category, fallback: _colourOf(CategoryArtKind.checklist))
        .kind;

/// [colour] as a category saves it, e.g. '#42A5F5'.
String _hex(Color colour) {
  final rgb = colour.toARGB32() & 0xFFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

/// The sheet that makes a category and, with [editing], changes one.
class _NewCategorySheet extends ConsumerStatefulWidget {
  const _NewCategorySheet({this.editing});

  /// The category being changed; null for a new one.
  final Category? editing;

  @override
  ConsumerState<_NewCategorySheet> createState() => _NewCategorySheetState();
}

class _NewCategorySheetState extends ConsumerState<_NewCategorySheet> {
  final TextEditingController _name = TextEditingController();
  final FocusNode _nameFocus = FocusNode();
  final GlobalKey<ScaffoldMessengerState> _messenger = GlobalKey();

  late CategoryArtKind _kind;

  /// The art the sheet opened on, when editing.
  CategoryArtKind? _openedKind;

  /// Set once "Add category" has been taken up, so that it is taken up once.
  bool _saving = false;

  /// Set when "Save changes" found the name on another category, until the name
  /// changes.
  bool _nameTaken = false;

  /// The name the field held at the last change, to tell a change of the text
  /// from a move of the cursor.
  String _lastName = '';

  bool get _isEdit => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    if (editing == null) {
      _kind = _firstUnused(_categories);
      return;
    }
    _kind = _kindOf(editing);
    _openedKind = _kind;
    _lastName = editing.name;
    _name.value = TextEditingValue(
      text: editing.name,
      selection: TextSelection.collapsed(offset: editing.name.length),
    );
    _name.addListener(_nameChanged);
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
    final shown = {for (final category in categories) _kindOf(category)};
    return CategoryArtKind.values.firstWhere(
      (kind) => !shown.contains(kind),
      orElse: () => CategoryArtKind.values.first,
    );
  }

  void _nameChanged() {
    if (_name.text == _lastName) return;
    _lastName = _name.text;
    if (_nameTaken) setState(() => _nameTaken = false);
  }

  /// Whether the button can be pressed with [text] in the name field. A new
  /// category needs a name; a changed one a name that is not empty and a change
  /// from what the sheet opened on.
  bool _ready(String text) {
    final name = text.trim();
    if (name.isEmpty) return false;
    final editing = widget.editing;
    if (editing == null) return true;
    return name != editing.name.trim() || _kind != _openedKind;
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

  /// Takes up "Save changes": keeps the new name, art and colour, unless
  /// another category has the name.
  Future<void> _save() async {
    final editing = widget.editing;
    final name = _name.text.trim();
    if (editing == null || _saving || !_ready(name)) return;

    final key = name.toLowerCase();
    final taken = _categories.any(
      (category) =>
          category.id != editing.id &&
          category.name.trim().toLowerCase() == key,
    );
    if (taken) {
      setState(() => _nameTaken = true);
      return;
    }

    setState(() => _saving = true);
    try {
      await ref.read(categoryNotifierProvider.notifier).updateCategory(
            editing.copyWith(
              name: name,
              colour: _hex(_colourOf(_kind)),
              icon: _kind.name,
            ),
          );
    } catch (error) {
      debugPrint('Saving a category failed: $error');
      if (!mounted) return;
      setState(() => _saving = false);
      _showFailure("Couldn't save changes. Try again.");
      return;
    }
    // Not if the sheet is already on its way out.
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.of(context).pop();
    }
  }

  /// Closes the sheet, asking its opener to ask whether to delete.
  void _delete() {
    if (_saving) return;
    Navigator.of(context).pop(true);
  }

  void _showFailure([String message = "Couldn't add category. Try again."]) {
    _messenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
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
                        _isEdit ? 'Edit category' : 'New category',
                        style: TaskaraText.newCategoryTitle.copyWith(
                          color: tokens.ink,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: TaskaraMetrics.newCategoryNameCardTop),
                  _NameCard(
                    controller: _name,
                    focusNode: _nameFocus,
                    // Editing a name is not what the sheet is mostly for, and
                    // the keyboard would cover "Delete category".
                    autofocus: !_isEdit,
                    errorText: _nameTaken
                        ? 'You already have a category with this name.'
                        : null,
                  ),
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // A node of its own, or a screen reader takes the whole sheet,
                // which listens for pulls, to be the button.
                Semantics(
                  container: true,
                  child: _SaveButton(
                    name: _name,
                    label: _isEdit ? 'Save changes' : 'Add category',
                    isReady: _ready,
                    onTap: _isEdit ? _save : _add,
                  ),
                ),
                if (_isEdit) ...[
                  const SizedBox(height: TaskaraMetrics.deleteSheetActionGap),
                  _RedTextButton(label: 'Delete category', onTap: _delete),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Name" over the field it is typed in, focused as the sheet opens unless
/// [autofocus] is false. A line under the field says what is wrong with the
/// name, when [errorText] is given.
class _NameCard extends StatelessWidget {
  const _NameCard({
    required this.controller,
    required this.focusNode,
    this.autofocus = true,
    this.errorText,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool autofocus;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final style = TaskaraText.newCategoryField.copyWith(color: tokens.ink);
    final errorText = this.errorText;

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
              autofocus: autofocus,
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
            if (errorText != null) ...[
              const SizedBox(height: TaskaraMetrics.fieldErrorGap),
              // The line the auth fields show under a field that needs fixing.
              Semantics(
                liveRegion: true,
                child: Text(
                  errorText,
                  style: TaskaraText.fieldError.copyWith(color: tokens.red),
                ),
              ),
            ],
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

/// "Add category" or "Save changes", dimmed and off until [isReady] says the
/// sheet has something to take up for the name it is given.
class _SaveButton extends StatelessWidget {
  const _SaveButton({
    required this.name,
    required this.label,
    required this.isReady,
    required this.onTap,
  });

  final TextEditingController name;
  final String label;
  final bool Function(String name) isReady;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: name,
      builder: (context, value, _) {
        final ready = isReady(value.text);
        return Opacity(
          opacity: ready ? 1 : TaskaraMetrics.taskFormDisabledOpacity,
          child: SheetActionButton.primary(
            label: label,
            onTap: ready ? onTap : null,
            flat: !ready,
          ),
        );
      },
    );
  }
}

/// A red text button under a sheet's main one, as "Delete account" is drawn
/// on the delete-account mockup's sheet.
class _RedTextButton extends StatelessWidget {
  const _RedTextButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Semantics(
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(TaskaraMetrics.sheetActionRadius),
          child: SizedBox(
            height: TaskaraMetrics.deleteSheetRowHeight,
            child: Center(
              child: Text(
                label,
                style: TaskaraText.sheetTextAction.copyWith(color: tokens.red),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Delete this category?", laid out as the delete-account mockup's sheet is.
class _DeleteCategorySheet extends ConsumerStatefulWidget {
  const _DeleteCategorySheet({required this.category});

  final Category category;

  @override
  ConsumerState<_DeleteCategorySheet> createState() =>
      _DeleteCategorySheetState();
}

class _DeleteCategorySheetState extends ConsumerState<_DeleteCategorySheet> {
  /// Set once a button has been pressed, so that a second press cannot close
  /// whatever is under the sheet.
  bool _closing = false;

  void _keep() {
    if (_closing) return;
    _closing = true;
    Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    if (_closing) return;
    _closing = true;
    // Read before the sheet goes, which takes its ref with it.
    final categories = ref.read(categoryNotifierProvider.notifier);
    Navigator.of(context).pop();
    try {
      await categories.deleteCategory(widget.category.id);
    } catch (error) {
      debugPrint('Deleting a category failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return TaskaraSheet.short(
      child: Padding(
        padding: TaskaraMetrics.deleteSheetPadding +
            EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Delete this category?',
                style: TaskaraText.sheetTitle.copyWith(color: tokens.ink),
              ),
            ),
            const SizedBox(height: TaskaraMetrics.deleteSheetBodyTop),
            Text(
              'Tasks in it are kept, without a category.',
              style: TaskaraText.sheetBody.copyWith(color: tokens.mut),
            ),
            const SizedBox(height: TaskaraMetrics.deleteSheetActionsTop),
            SheetActionButton.primary(label: 'Keep category', onTap: _keep),
            const SizedBox(height: TaskaraMetrics.deleteSheetActionGap),
            _RedTextButton(label: 'Delete category', onTap: _delete),
          ],
        ),
      ),
    );
  }
}
