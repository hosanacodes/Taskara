// The sub-tasks and tags of the task form, each typed where it will sit.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/subtask.dart';
import '../../models/task_form_values.dart';
import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_text.dart';
import '../../theme/taskara_tokens.dart';
import '../../widgets/taskara/frosted_card.dart';
import '../../widgets/taskara/sheet/sheet_pieces.dart';

final RegExp _spaces = RegExp(r'\s+');

/// One item of such a list.
class _Item {
  _Item(this.name, {this.id, this.done = false})
      : saved = id == null ? null : name;

  String name;

  /// A saved sub-task's id, and its title as saved. Both are null for what was
  /// typed in the form and has not been written.
  String? id;
  String? saved;

  /// Whether a saved sub-task is done. The form does not change this.
  final bool done;
}

/// A list the form builds by typing: its items, and the one being typed.
class TaskFormEntries extends ChangeNotifier {
  /// Sub-task titles, trimmed. Two may be the same. A saved task's [saved]
  /// sub-tasks are there from the start, in the order given.
  TaskFormEntries.subtasks([List<Subtask> saved = const []])
      : maxLength = TaskaraMetrics.detailSubtaskMaxLength,
        _clean = _title,
        _unique = false,
        _items = [
          for (final subtask in saved)
            _Item(subtask.title, id: subtask.id, done: subtask.isDone),
        ],
        _savedIds = {for (final subtask in saved) subtask.id} {
    focus.addListener(_onFocus);
  }

  /// Tag names as they are saved, each once, starting with [saved].
  TaskFormEntries.tags([List<String> saved = const []])
      : maxLength = TaskaraMetrics.taskFormTagMaxLength,
        _clean = cleanTagName,
        _unique = true,
        _items = [for (final name in saved) _Item(name)],
        _savedIds = {} {
    focus.addListener(_onFocus);
  }

  static String? _title(String text) {
    final title = text.trim();
    return title.isEmpty ? null : title;
  }

  /// The most characters an item takes.
  final int maxLength;

  final String? Function(String text) _clean;
  final bool _unique;

  final TextEditingController text = TextEditingController();
  final FocusNode focus = FocusNode();

  final List<_Item> _items;

  /// The saved sub-tasks the list started with, and those written since.
  final Set<String> _savedIds;

  /// A copy, in the order the form shows them.
  List<String> get items => [for (final item in _items) item.name];

  /// Whether the item at [index] is a done sub-task.
  bool isDone(int index) => index < _items.length && _items[index].done;

  /// The saved sub-tasks no longer in the list.
  Set<String> get _removed =>
      _savedIds.difference({for (final item in _items) item.id});

  /// Whether a saved task's sub-tasks have been added to, renamed or removed.
  bool get changed =>
      _removed.isNotEmpty || _items.any((item) => item.name != item.saved);

  /// Writes what was done to a saved task's sub-tasks: the removed ones first,
  /// then the new titles, then the added ones in the order they were typed.
  /// What has been written is not written again, so that a save that failed
  /// part way can be tried once more.
  Future<void> write({
    required Future<void> Function(String id) delete,
    required Future<void> Function(String id, String title) rename,
    required Future<String?> Function(String title) add,
  }) async {
    final items = List.of(_items);
    for (final id in _removed) {
      await delete(id);
      _savedIds.remove(id);
    }
    for (final item in items) {
      final id = item.id;
      if (id == null || item.name == item.saved) continue;
      await rename(id, item.name);
      item.saved = item.name;
    }
    for (final item in items) {
      if (item.id != null) continue;
      final id = await add(item.name);
      if (id == null) continue;
      item
        ..id = id
        ..saved = item.name;
      _savedIds.add(id);
    }
  }

  /// The index of the item being typed, the number of [items] for a new one,
  /// or null while nothing is.
  int? get editing => _editing;
  int? _editing;

  /// Types the item at [index] again, or a new one when it is null. What was
  /// being typed is kept first.
  void open([int? index]) {
    var target = index;
    final left = _editing;
    if (left != null) {
      final before = _items.length;
      _keep();
      // An item removed above the one asked for moves that one up.
      if (target != null && _items.length < before && left < target) target--;
    }
    _editing = target ?? _items.length;
    _show(target == null ? '' : _items[target].name);
    focus.requestFocus();
    notifyListeners();
  }

  /// The keyboard's Done. After a new item the field stays for the next one.
  /// With nothing typed, or on an item typed again, it closes.
  void submit() {
    final index = _editing;
    if (index == null) return;
    if (index != _items.length || _clean(text.text) == null) {
      close();
      return;
    }
    _keep();
    _editing = _items.length;
    text.clear();
    notifyListeners();
  }

  /// For tags, whose names hold no spaces: a typed space does what Done does.
  void takeSpaces(String value) {
    final index = _editing;
    if (index == null || !value.contains(_spaces)) return;
    if (index != _items.length) {
      _show(value.replaceAll(_spaces, ''));
      if (_clean(text.text) != null) close();
      return;
    }
    // Several words arrive together when they are pasted; the last one is
    // still being typed.
    final words = value.split(_spaces);
    final rest = words.removeLast();
    for (final word in words) {
      _add(_clean(word.characters.take(maxLength).toString()));
    }
    _editing = _items.length;
    _show(rest.characters.take(maxLength).toString());
    notifyListeners();
  }

  /// Keeps what is typed and closes the field.
  void close() {
    if (_editing == null) return;
    _keep();
    _editing = null;
    text.clear();
    if (focus.hasFocus) focus.unfocus();
    notifyListeners();
  }

  void _onFocus() {
    if (!focus.hasFocus) close();
  }

  void _show(String value) {
    text.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  int _indexOf(String name) => _items.indexWhere((item) => item.name == name);

  void _add(String? name) {
    if (name == null || (_unique && _indexOf(name) >= 0)) return;
    _items.add(_Item(name));
  }

  /// Puts what is typed where it belongs. An item with its text cleared goes,
  /// and so does one typed into the same as another that must be the only one.
  void _keep() {
    final index = _editing!;
    final name = _clean(text.text);
    if (index == _items.length) {
      _add(name);
      return;
    }
    final other = _unique && name != null ? _indexOf(name) : -1;
    if (name == null || (other >= 0 && other != index)) {
      _items.removeAt(index);
    } else {
      _items[index].name = name;
    }
  }

  @override
  void dispose() {
    focus
      ..removeListener(_onFocus)
      ..dispose();
    text.dispose();
    super.dispose();
  }
}

/// The task's sub-tasks, and the quiet row that adds one. A tap on a row types
/// it again; its ring does nothing.
class TaskFormSubtasks extends StatefulWidget {
  const TaskFormSubtasks({
    super.key,
    required this.entries,
    required this.onStart,
  });

  final TaskFormEntries entries;

  /// Called before a row is typed in.
  final VoidCallback onStart;

  @override
  State<TaskFormSubtasks> createState() => _TaskFormSubtasksState();
}

class _TaskFormSubtasksState extends State<TaskFormSubtasks> {
  /// Moves the field from row to row with its keyboard.
  final GlobalKey _entry = GlobalKey();

  void _start([int? index]) {
    widget.onStart();
    widget.entries.open(index);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final entries = widget.entries;

    return _EntryHost(
      entries: entries,
      entry: _entry,
      builder: (context) {
        final titles = entries.items;
        final editing = entries.editing;
        final field = _SubtaskLine(
          key: _entry,
          leading: SubtaskCircle(
            done: editing != null && entries.isDone(editing),
          ),
          child: _EntryField(
            entries: entries,
            label: 'Sub-task',
            style: TaskaraText.taskFormSubtask.copyWith(color: tokens.ink),
            textCapitalization: TextCapitalization.sentences,
          ),
        );

        return FrostedCard(
          radius: TaskaraMetrics.detailCardRadius,
          padding: TaskaraMetrics.taskFormSubtasksPadding,
          // Press feedback shows over the card's fill.
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Sub-tasks',
                      style: TaskaraText.taskFormCardHeading.copyWith(
                        color: tokens.mut,
                      ),
                    ),
                    if (titles.isNotEmpty)
                      Text(
                        '${titles.length}',
                        style: TaskaraText.taskFormCardCount.copyWith(
                          color: tokens.mut2,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: TaskaraMetrics.taskFormSubtaskRowsTop),
                for (final (index, title) in titles.indexed)
                  if (editing == index)
                    field
                  else
                    _SubtaskButton(
                      onTap: () => _start(index),
                      leading: SubtaskCircle(done: entries.isDone(index)),
                      title: title,
                      color: tokens.ink,
                    ),
                if (editing == titles.length)
                  field
                else
                  _SubtaskButton(
                    onTap: _start,
                    leading: const _AddCircle(),
                    title: 'Add a sub-task',
                    color: tokens.indt,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The task's tags, and the quiet pill that adds one, which is always last. A
/// tap on a tag types it again.
class TaskFormTags extends StatefulWidget {
  const TaskFormTags({
    super.key,
    required this.entries,
    required this.onStart,
  });

  final TaskFormEntries entries;

  /// Called before a pill is typed in.
  final VoidCallback onStart;

  @override
  State<TaskFormTags> createState() => _TaskFormTagsState();
}

class _TaskFormTagsState extends State<TaskFormTags> {
  /// Moves the field from pill to pill with its keyboard.
  final GlobalKey _entry = GlobalKey();

  void _start([int? index]) {
    widget.onStart();
    widget.entries.open(index);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final entries = widget.entries;
    const style = TaskaraText.tagPill;

    return _EntryHost(
      entries: entries,
      entry: _entry,
      builder: (context) {
        final names = entries.items;
        final editing = entries.editing;
        final field = _Pill(
          key: _entry,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('#', style: style.copyWith(color: tokens.mut2)),
              Flexible(
                child: IntrinsicWidth(
                  child: _EntryField(
                    entries: entries,
                    label: 'Tag',
                    style: style.copyWith(color: tokens.ink),
                    plain: true,
                  ),
                ),
              ),
            ],
          ),
        );

        return Padding(
          padding: const EdgeInsets.fromLTRB(
            TaskaraMetrics.detailInset,
            TaskaraMetrics.taskFormTagsTop,
            TaskaraMetrics.detailInset,
            0,
          ),
          child: Wrap(
            spacing: TaskaraMetrics.detailTagGap,
            runSpacing: TaskaraMetrics.detailTagGap,
            children: [
              for (final (index, name) in names.indexed)
                if (editing == index)
                  field
                else
                  _PillButton(
                    onTap: () => _start(index),
                    child: TagPill(
                      label: '#$name',
                      height: TaskaraMetrics.taskFormTagHeight,
                    ),
                  ),
              if (editing == names.length)
                field
              else
                _PillButton(onTap: _start, child: const _AddTagPill()),
            ],
          ),
        );
      },
    );
  }
}

/// Rebuilds a list as it changes, keeps the field in view above the keyboard,
/// and closes it when the keyboard is put away.
class _EntryHost extends StatefulWidget {
  const _EntryHost({
    required this.entries,
    required this.entry,
    required this.builder,
  });

  final TaskFormEntries entries;

  /// On what is scrolled into view.
  final GlobalKey entry;

  final WidgetBuilder builder;

  @override
  State<_EntryHost> createState() => _EntryHostState();
}

class _EntryHostState extends State<_EntryHost> {
  /// Scrolls again once a picker that was open has closed.
  Timer? _again;

  /// Where the field was, and the keyboard's height, when last built.
  (int?, int) _at = (null, 0);
  double _keyboard = 0;

  /// True once the keyboard has come up for the field.
  bool _keyboardUp = false;

  @override
  void dispose() {
    _again?.cancel();
    super.dispose();
  }

  void _reveal() {
    if (!mounted) return;
    final box = widget.entry.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    const gap = TaskaraMetrics.detailInputKeyboardGap;
    box.showOnScreen(
      rect: Rect.fromLTRB(0, -gap, box.size.width, box.size.height + gap),
    );
  }

  void _watch(double keyboard) {
    final at = (widget.entries.editing, widget.entries.items.length);
    final open = at.$1 != null;

    if (!open) {
      _again?.cancel();
      _keyboardUp = false;
    } else if (keyboard > 0) {
      _keyboardUp = true;
    } else if (_keyboardUp) {
      // Put away by hand, the keyboard leaves the field its focus.
      _keyboardUp = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.entries.close();
      });
    }

    if (open && (at != _at || keyboard != _keyboard)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
      if (_at.$1 == null) {
        _again?.cancel();
        _again = Timer(
          const Duration(milliseconds: TaskaraMetrics.taskFormEntryRevealMs),
          _reveal,
        );
      }
    }
    _at = at;
    _keyboard = keyboard;
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return ListenableBuilder(
      listenable: widget.entries,
      builder: (context, _) {
        _watch(keyboard);
        return widget.builder(context);
      },
    );
  }
}

/// The text being typed, with no box and no hint round it.
class _EntryField extends StatelessWidget {
  const _EntryField({
    required this.entries,
    required this.label,
    required this.style,
    this.textCapitalization = TextCapitalization.none,
    this.plain = false,
  });

  final TaskFormEntries entries;

  /// What a screen reader calls the field.
  final String label;

  final TextStyle style;
  final TextCapitalization textCapitalization;

  /// For a tag: the keyboard is asked not to correct, suggest or fill in, and
  /// a space ends the word.
  final bool plain;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Semantics(
      label: label,
      child: TextField(
        controller: entries.text,
        focusNode: entries.focus,
        style: style,
        cursorColor: tokens.indt,
        cursorWidth: TaskaraMetrics.taskFormCursorWidth,
        cursorRadius: const Radius.circular(TaskaraMetrics.taskFormCursorRadius),
        cursorHeight: MediaQuery.textScalerOf(context).scale(style.fontSize!) *
            TaskaraMetrics.taskFormCursorHeightFactor,
        decoration: const InputDecoration.collapsed(hintText: null),
        maxLines: 1,
        keyboardType: TextInputType.text,
        textInputAction: TextInputAction.done,
        textCapitalization: textCapitalization,
        autocorrect: !plain,
        enableSuggestions: !plain,
        autofillHints: plain ? null : const <String>[],
        inputFormatters: [
          if (plain)
            _WordLimit(entries.maxLength)
          else
            LengthLimitingTextInputFormatter(entries.maxLength),
        ],
        onChanged: plain ? entries.takeSpaces : null,
        scrollPadding: const EdgeInsets.all(
          TaskaraMetrics.detailInputKeyboardGap,
        ),
        // Done is the list's to answer; the default would drop the focus.
        onEditingComplete: entries.submit,
      ),
    );
  }
}

/// Limits one word's length. Text with a space in it is let through, to be
/// split into words.
class _WordLimit extends TextInputFormatter {
  _WordLimit(this.maxLength);

  final int maxLength;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.contains(_spaces)) return newValue;
    return LengthLimitingTextInputFormatter(maxLength)
        .formatEditUpdate(oldValue, newValue);
  }
}

/// A sub-task's row: its circle, then its title.
class _SubtaskLine extends StatelessWidget {
  const _SubtaskLine({super.key, required this.leading, required this.child});

  final Widget leading;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: TaskaraMetrics.detailSubtaskRowPadding,
      ),
      child: Row(
        children: [
          leading,
          const SizedBox(width: TaskaraMetrics.detailSubtaskGap),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// A row that can be tapped.
class _SubtaskButton extends StatelessWidget {
  const _SubtaskButton({
    required this.onTap,
    required this.leading,
    required this.title,
    required this.color,
  });

  final VoidCallback onTap;
  final Widget leading;
  final String title;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(
            TaskaraMetrics.taskPickerCellInkRadius,
          ),
          child: _SubtaskLine(
            leading: leading,
            child: Text(
              title,
              style: TaskaraText.taskFormSubtask.copyWith(color: color),
            ),
          ),
        ),
      ),
    );
  }
}

/// The plus in a circle, before "Add a sub-task".
class _AddCircle extends StatelessWidget {
  const _AddCircle();

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Container(
      width: TaskaraMetrics.subtaskCircleSize,
      height: TaskaraMetrics.subtaskCircleSize,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: tokens.chipind, shape: BoxShape.circle),
      child: IconTheme(
        data: IconThemeData(color: tokens.indt),
        child: const SheetIcon(
          SheetIconKind.plus,
          size: TaskaraMetrics.taskFormAddIconSize,
          strokeWidth: TaskaraMetrics.taskFormAddIconStroke,
        ),
      ),
    );
  }
}

/// A pill that can be tapped.
class _PillButton extends StatelessWidget {
  const _PillButton({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: child,
        ),
      ),
    );
  }
}

/// The frame of a tag's pill, round what is not a plain tag.
class _Pill extends StatelessWidget {
  const _Pill({
    super.key,
    this.start = TaskaraMetrics.tagPillSidePadding,
    required this.child,
  });

  /// Left of the child.
  final double start;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Container(
      height: TaskaraMetrics.taskFormTagHeight,
      padding: EdgeInsets.only(
        left: start,
        right: TaskaraMetrics.tagPillSidePadding,
      ),
      decoration: BoxDecoration(
        color: tokens.btn,
        borderRadius: BorderRadius.circular(TaskaraMetrics.tagPillRadius),
        border: Border.all(
          color: tokens.btnline,
          width: TaskaraMetrics.buttonBorderWidth,
        ),
      ),
      child: child,
    );
  }
}

/// The "+ Tag" pill.
class _AddTagPill extends StatelessWidget {
  const _AddTagPill();

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return _Pill(
      start: TaskaraMetrics.taskFormAddTagStart,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconTheme(
            data: IconThemeData(color: tokens.indt),
            child: const SheetIcon(
              SheetIconKind.plus,
              size: TaskaraMetrics.taskFormAddTagIconSize,
              strokeWidth: TaskaraMetrics.taskFormAddTagIconStroke,
            ),
          ),
          const SizedBox(width: TaskaraMetrics.taskFormAddTagGap),
          Text('Tag', style: TaskaraText.tagPill.copyWith(color: tokens.indt)),
        ],
      ),
    );
  }
}
