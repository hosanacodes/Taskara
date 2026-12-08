import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/category.dart';
import '../../models/recurrence_rule.dart';
import '../../models/task.dart';
import '../../models/task_detail_data.dart';
import '../../models/task_form_values.dart';
import '../../providers/auth_providers.dart';
import '../../providers/category_providers.dart';
import '../../providers/task_providers.dart';
import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_text.dart';
import '../../theme/taskara_tokens.dart';
import '../../widgets/taskara/calendar/category_art.dart';
import '../../widgets/taskara/frosted_card.dart';
import '../../widgets/taskara/sheet/sheet_pieces.dart';
import '../../widgets/taskara/sheet/taskara_sheet.dart';
import 'new_category_sheet.dart';
import 'task_form_pickers.dart';

/// Opens the sheet that adds a task. The day of [initialDueDate] fills in its
/// date.
Future<void> showTaskFormSheet(
  BuildContext context, {
  DateTime? initialDueDate,
}) {
  return showTaskaraSheet<void>(
    context,
    builder: (_) => _TaskFormSheet(initialDueDate: initialDueDate),
  );
}

/// What opens a picker: the header's category, and cells of the details card.
enum _Picker { category, date, time, duration, priority, repeat }

class _TaskFormSheet extends ConsumerStatefulWidget {
  const _TaskFormSheet({this.initialDueDate});

  final DateTime? initialDueDate;

  @override
  ConsumerState<_TaskFormSheet> createState() => _TaskFormSheetState();
}

class _TaskFormSheetState extends ConsumerState<_TaskFormSheet> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _notes = TextEditingController();
  final FocusNode _notesFocus = FocusNode();
  final GlobalKey<ScaffoldMessengerState> _messenger = GlobalKey();

  String _priority = 'medium';
  late DateTime? _date = _dayOf(widget.initialDueDate);
  int? _startMinutes;
  int? _durationMins;

  String? _categoryId;

  TaskRepeat _repeat = TaskRepeat.never;

  // The entry rows that change these are not built yet.
  final List<String> _tagNames = const [];
  final List<String> _subtaskTitles = const [];

  /// The open picker, if any.
  _Picker? _open;

  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    _notesFocus.dispose();
    super.dispose();
  }

  static DateTime? _dayOf(DateTime? time) =>
      time == null ? null : DateTime(time.year, time.month, time.day);

  /// Opens [picker] in place of any other, or closes it if it is the open one.
  void _toggle(_Picker picker) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _open = _open == picker ? null : picker;
      if (_open == _Picker.time) _fillTime();
    });
  }

  /// Gives the time wheels a day and a start to show, when there is no start.
  void _fillTime() {
    if (_startMinutes != null) return;
    final now = DateTime.now();
    final date = _date ??= DateUtils.dateOnly(now);
    _startMinutes = defaultStartMinutes(date, now);
    _durationMins ??= taskDefaultDurationMins;
  }

  /// Sets what was chosen in a picker that one choice closes.
  void _choose(VoidCallback change) => setState(() {
        change();
        _open = null;
      });

  /// Moves the task to [day], and its repeat with it.
  void _setDate(DateTime day) {
    _date = day;
    _repeat = _repeat.movedTo(day);
  }

  /// Takes what the repeat picker reports. "Never" closes it; any other repeat
  /// needs a day.
  void _setRepeat(TaskRepeat repeat) {
    if (repeat.frequency == null) {
      _choose(() => _repeat = repeat);
      return;
    }
    setState(() {
      _date ??= DateUtils.dateOnly(DateTime.now());
      _repeat = repeat;
    });
  }

  /// Asks for a new category on a sheet of its own, and chooses what comes
  /// back. Closed without one, the form stays as it was.
  Future<void> _newCategory() async {
    final id = await showNewCategorySheet(context);
    if (id == null || !mounted) return;
    _choose(() => _categoryId = id);
  }

  // A wheel may still be spinning after its picker was told to close.
  void _moveStart(int minutes) {
    if (_open != _Picker.time) return;
    setState(() => _startMinutes = minutes);
  }

  void _moveEnd(int minutes) {
    final start = _startMinutes;
    if (_open != _Picker.time || start == null) return;
    setState(() => _durationMins = durationFromRange(start, minutes));
  }

  TaskFormValues get _values {
    final notes = _notes.text.trim();
    return TaskFormValues(
      title: _title.text.trim(),
      description: notes.isEmpty ? null : notes,
      priority: _priority,
      date: _date,
      startMinutes: _startMinutes,
      durationMins: _durationMins,
      categoryId: _categoryId,
      tagNames: _tagNames,
      subtaskTitles: _subtaskTitles,
      repeat: _repeat.settingsFor(_date),
    );
  }

  /// The form as a task, to be put into the words the detail sheet uses.
  Task _preview(DateTime now) {
    final repeat = _repeat.settingsFor(_date);
    return Task(
      id: '',
      userId: '',
      title: '',
      status: 'pending',
      priority: _priority,
      dueAt: _values.dueAt,
      durationMins: _durationMins,
      isRecurring: repeat != null,
      createdAt: now,
      updatedAt: now,
      recurrence: repeat == null
          ? null
          : RecurrenceRule(
              id: '',
              userId: '',
              frequency: repeat.frequency,
              interval: repeat.interval,
              createdAt: now,
            ),
    );
  }

  Future<void> _save() async {
    if (_saving || _title.text.trim().isEmpty) return;
    _saving = true;
    try {
      await ref.read(taskNotifierProvider.notifier).createTaskFromForm(
            userId: ref.read(currentUserIdProvider) ?? 'guest',
            values: _values,
          );
    } catch (error) {
      debugPrint('Saving a new task failed: $error');
      if (!mounted) return;
      _saving = false;
      _messenger.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text("Couldn't save task. Try again."),
            // Clear of the button, so that it can be pressed again.
            behavior: SnackBarBehavior.floating,
            margin: EdgeInsets.fromLTRB(
              TaskaraMetrics.sheetSidePadding,
              0,
              TaskaraMetrics.sheetSidePadding,
              TaskaraMetrics.sheetBarPadding.vertical +
                  TaskaraMetrics.sheetActionHeight,
            ),
          ),
        );
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  /// Whether the sheet may close now. It asks first if something was typed.
  Future<bool> _mayClose() async {
    // The save closes the sheet itself.
    if (_saving) return false;
    if (_title.text.trim().isEmpty && _notes.text.trim().isEmpty) return true;
    final discard = await showTaskaraSheet<bool>(
      context,
      builder: (_) => const _DiscardSheet(),
    );
    return discard ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    // Read from the start, so that they are there when the card opens.
    final categories =
        ref.watch(categoriesProvider).value ?? const <Category>[];

    // The fade is drawn over the bar as the mockup has it, which has no system
    // inset under it.
    final drawn = TaskaraMetrics.sheetBarPadding.vertical +
        TaskaraMetrics.sheetActionHeight;
    final share = drawn / (drawn + MediaQuery.viewPaddingOf(context).bottom);

    return ScaffoldMessenger(
      key: _messenger,
      child: Stack(
        fit: StackFit.expand,
        children: [
          TaskaraSheet(
            keyboardMode: true,
            mayClose: _mayClose,
            fill: (top: tokens.taskFormFillTop, bottom: tokens.taskFormFillBottom),
            barFade: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                tokens.sheetFade.withValues(alpha: 0),
                tokens.sheetFade,
                tokens.sheetFade.withValues(alpha: 1),
              ],
              stops: [
                0,
                TaskaraMetrics.taskFormBarFadeStop * share,
                TaskaraMetrics.taskFormBarSolidStop * share,
              ],
            ),
            bottomBar: _AddButton(title: _title, onAdd: _save),
            child: _content(tokens, categories),
          ),
          // Holds this sheet's snack bar, as one of the screen's would show
          // behind the sheet. It takes no taps.
          const IgnorePointer(child: Scaffold()),
        ],
      ),
    );
  }

  Widget _content(TaskaraTokens tokens, List<Category> categories) {
    final category = categories
        .where((category) => category.id == _categoryId)
        .firstOrNull;

    // The header is wider than the rest: the X's tap area reaches into the
    // sheet's side padding.
    return SheetBleed(
      right: TaskaraMetrics.taskFormCloseBleed,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(
            category: category,
            open: _open == _Picker.category,
            onCategory: () => _toggle(_Picker.category),
            onClose: () => Navigator.of(context).maybePop(),
          ),
          Padding(
            padding: const EdgeInsets.only(
              right: TaskaraMetrics.taskFormCloseBleed,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PickerReveal(
                  open: _open == _Picker.category,
                  builder: (_) => Padding(
                    padding: const EdgeInsets.only(
                      top: TaskaraMetrics.taskFormCategoryCardTop,
                    ),
                    child: TaskCategoryPicker(
                      categories: categories,
                      selectedId: _categoryId,
                      onPick: (id) => _choose(() => _categoryId = id),
                      onNew: _newCategory,
                    ),
                  ),
                ),
                _TitleField(controller: _title),
                const SizedBox(height: TaskaraMetrics.taskFormDetailsTop),
                _detailsCard(tokens),
                const SizedBox(height: TaskaraMetrics.detailCardGap),
                _NotesCard(controller: _notes, focusNode: _notesFocus),
                const SizedBox(height: TaskaraMetrics.detailCardGap),
                _SubtasksCard(titles: _subtaskTitles),
                _Tags(names: _tagNames),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailsCard(TaskaraTokens tokens) {
    final now = DateTime.now();
    final task = _preview(now);
    final time = _startMinutes == null ? null : detailTimeLabel(task);

    _CellData cell(String label, String value, Color color, [_Picker? picker]) =>
        (
          label: label,
          value: value,
          color: color,
          open: picker != null && _open == picker,
          onTap: picker == null ? null : () => _toggle(picker),
        );
    Widget reveal(_Picker picker, WidgetBuilder builder) =>
        PickerReveal(open: _open == picker, builder: builder);

    return _DetailsCard(
      rows: [
        (
          left: _date == null
              ? cell('Date', 'Add date', tokens.indt, _Picker.date)
              : cell(
                  'Date',
                  detailDateLabel(task, now),
                  tokens.ink,
                  _Picker.date,
                ),
          right: time == null
              ? cell('Time', 'Add time', tokens.indt, _Picker.time)
              : cell('Time', time, tokens.ink, _Picker.time),
          pickers: [
            reveal(
              _Picker.date,
              (_) => TaskDatePicker(
                selected: _date,
                today: DateUtils.dateOnly(now),
                onPick: (day) => _choose(() => _setDate(day)),
                // A time and a repeat need a day, so they go with the date.
                onClear: () => _choose(() {
                  _date = null;
                  _startMinutes = null;
                  _repeat = TaskRepeat.never;
                }),
              ),
            ),
            reveal(
              _Picker.time,
              (_) => TaskTimePicker(
                startMinutes: _startMinutes,
                durationMins: _durationMins,
                durationLabel: detailDurationLabel(task),
                onStart: _moveStart,
                onEnd: _moveEnd,
                onClear: () => _choose(() => _startMinutes = null),
              ),
            ),
          ],
        ),
        (
          left: cell(
            'Duration',
            detailDurationLabel(task),
            _durationMins == null ? tokens.mut : tokens.ink,
            _Picker.duration,
          ),
          right: cell(
            'Priority',
            detailPriorityLabel(task),
            tokens.ink,
            _Picker.priority,
          ),
          pickers: [
            reveal(
              _Picker.duration,
              (_) => TaskDurationPicker(
                durationMins: _durationMins,
                onPick: (minutes) => _choose(() => _durationMins = minutes),
              ),
            ),
            reveal(
              _Picker.priority,
              (_) => TaskPriorityPicker(
                priority: _priority,
                onPick: (priority) => _choose(() => _priority = priority),
              ),
            ),
          ],
        ),
        (
          left: cell(
            'Repeats',
            detailRepeatLabel(task),
            _repeat.frequency == null ? tokens.mut : tokens.ink,
            _Picker.repeat,
          ),
          // A task holds no reminder yet.
          right: cell('Reminder', 'None', tokens.mut),
          pickers: [
            reveal(
              _Picker.repeat,
              (_) => TaskRepeatPicker(
                repeat: _repeat,
                date: _date ?? DateUtils.dateOnly(now),
                today: DateUtils.dateOnly(now),
                open: _open == _Picker.repeat,
                onChanged: _setRepeat,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The art tile and the category, which open the category card, and the close
/// X across from them.
class _Header extends StatelessWidget {
  const _Header({
    required this.category,
    required this.open,
    required this.onCategory,
    required this.onClose,
  });

  final Category? category;
  final bool open;
  final VoidCallback onCategory;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final category = this.category;
    final art = categoryArtFor(category, fallback: tokens.indt);

    final tile = category == null
        ? const SheetArtTile.empty()
        : SheetArtTile(kind: art.kind, color: art.color);
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Category',
          style: TaskaraText.taskFormLabel.copyWith(color: tokens.mut2),
        ),
        const SizedBox(height: TaskaraMetrics.taskFormCategoryValueTop),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                category?.name ?? 'Choose',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TaskaraText.taskFormValue.copyWith(
                  color: category == null ? tokens.indt : tokens.ink,
                ),
              ),
            ),
            const SizedBox(width: TaskaraMetrics.taskFormCategoryChevronGap),
            _Chevron(open: open),
          ],
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.only(left: TaskaraMetrics.detailInset),
      child: Row(
        children: [
          Expanded(
            // The tap area ends with the words, short of the X.
            child: Align(
              alignment: Alignment.centerLeft,
              heightFactor: 1,
              child: MergeSemantics(
                child: Semantics(
                  button: true,
                  expanded: open,
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      onTap: onCategory,
                      borderRadius: BorderRadius.circular(
                        TaskaraMetrics.sheetTileRadius,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          tile,
                          const SizedBox(
                            width: TaskaraMetrics.taskFormHeaderGap,
                          ),
                          Flexible(child: words),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SheetIconButton(
            onTap: onClose,
            icon: const SheetIcon(SheetIconKind.close, label: 'Close'),
          ),
        ],
      ),
    );
  }
}

/// The chevron after a value that can be changed: down, or up and indigo while
/// its picker is open.
class _Chevron extends StatelessWidget {
  const _Chevron({this.open = false});

  final bool open;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return IconTheme(
      data: IconThemeData(color: open ? tokens.indt : tokens.mut2),
      // Half a turn of the down chevron is the up one.
      child: RotatedBox(
        quarterTurns: open ? 2 : 0,
        child: const SheetIcon(
          SheetIconKind.chevronDown,
          size: TaskaraMetrics.taskFormChevronSize,
          strokeWidth: TaskaraMetrics.taskFormChevronStroke,
        ),
      ),
    );
  }
}

/// The title, focused as the sheet opens. It wraps, but holds no line breaks.
class _TitleField extends StatelessWidget {
  const _TitleField({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final style = TaskaraText.taskFormTitle.copyWith(color: tokens.ink);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        TaskaraMetrics.detailInset,
        TaskaraMetrics.taskFormTitleTop,
        TaskaraMetrics.detailInset,
        0,
      ),
      child: TextField(
        controller: controller,
        autofocus: true,
        minLines: 1,
        maxLines: TaskaraMetrics.detailTitleMaxLines,
        keyboardType: TextInputType.text,
        textInputAction: TextInputAction.done,
        textCapitalization: TextCapitalization.sentences,
        inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
        style: style,
        cursorColor: tokens.indt,
        cursorWidth: TaskaraMetrics.taskFormCursorWidth,
        cursorRadius: const Radius.circular(TaskaraMetrics.taskFormCursorRadius),
        cursorHeight: MediaQuery.textScalerOf(context).scale(style.fontSize!) *
            TaskaraMetrics.taskFormCursorHeightFactor,
        decoration: InputDecoration.collapsed(
          hintText: null,
          hint: Padding(
            padding: const EdgeInsets.only(left: TaskaraMetrics.taskFormHintInset),
            child: Text(
              'What needs to be done?',
              style: style.copyWith(
                color: tokens.mut2.withValues(
                  alpha: TaskaraMetrics.taskFormHintOpacity,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

typedef _CellData = ({
  String label,
  String value,
  Color color,
  bool open,
  VoidCallback? onTap,
});

/// Two cells side by side, and the pickers that open under them.
typedef _RowData = ({_CellData left, _CellData right, List<Widget> pickers});

/// Two columns of labelled values, with hairlines between them.
class _DetailsCard extends StatelessWidget {
  const _DetailsCard({required this.rows});

  final List<_RowData> rows;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return FrostedCard(
      radius: TaskaraMetrics.detailCardRadius,
      padding: const EdgeInsets.symmetric(
        horizontal: TaskaraMetrics.detailCardSidePadding,
      ),
      // Press feedback shows over the card's fill.
      child: Material(
        type: MaterialType.transparency,
        child: LayoutBuilder(
          builder: (context, box) {
            // The columns' text is equally wide; the right one is also inset.
            final column = (box.maxWidth -
                    TaskaraMetrics.detailHairline -
                    TaskaraMetrics.detailColumnInset) /
                2;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, row) in rows.indexed) ...[
                  if (index > 0)
                    Container(
                      height: TaskaraMetrics.detailHairline,
                      color: tokens.btnline,
                    ),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: column,
                          child: _Cell(
                            row.left,
                            end: TaskaraMetrics.taskFormCellEnd,
                          ),
                        ),
                        Container(
                          width: TaskaraMetrics.detailHairline,
                          color: tokens.btnline,
                        ),
                        Expanded(
                          child: _Cell(
                            row.right,
                            start: TaskaraMetrics.detailColumnInset,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ...row.pickers,
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A small label over its value and a chevron. The label and chevron turn
/// indigo while the cell's picker is open.
class _Cell extends StatelessWidget {
  const _Cell(this.data, {this.start = 0, this.end = 0});

  final _CellData data;

  /// Left of the text.
  final double start;

  /// Right of the chevron.
  final double end;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return MergeSemantics(
      child: Semantics(
        button: data.onTap != null,
        expanded: data.onTap == null ? null : data.open,
        child: InkWell(
          onTap: data.onTap,
          borderRadius: BorderRadius.circular(
            TaskaraMetrics.taskPickerCellInkRadius,
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              start,
              TaskaraMetrics.taskFormCellPadding,
              0,
              TaskaraMetrics.taskFormCellPadding,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _OneLine(
                  data.label,
                  style: TaskaraText.taskFormLabel.copyWith(
                    color: data.open ? tokens.indt : tokens.mut2,
                  ),
                ),
                const SizedBox(height: TaskaraMetrics.detailFactValueTop),
                Padding(
                  padding: EdgeInsets.only(right: end),
                  child: Row(
                    children: [
                      Expanded(
                        child: _OneLine(
                          data.value,
                          style: TaskaraText.taskFormValue.copyWith(
                            color: data.color,
                          ),
                        ),
                      ),
                      _Chevron(open: data.open),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Text on one line, made smaller when its column is too narrow for it.
class _OneLine extends StatelessWidget {
  const _OneLine(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(text, maxLines: 1, style: style),
      ),
    );
  }
}

/// The notes under their heading. A tap anywhere on the card goes to them.
class _NotesCard extends StatelessWidget {
  const _NotesCard({required this.controller, required this.focusNode});

  final TextEditingController controller;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: focusNode.requestFocus,
      child: FrostedCard(
        radius: TaskaraMetrics.detailCardRadius,
        padding: TaskaraMetrics.detailNotesPadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Notes',
              style: TaskaraText.taskFormCardHeading.copyWith(color: tokens.mut),
            ),
            const SizedBox(height: TaskaraMetrics.taskFormNotesTextTop),
            TextField(
              controller: controller,
              focusNode: focusNode,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              style: TaskaraText.taskFormNotes.copyWith(color: tokens.ink),
              cursorColor: tokens.indt,
              decoration: InputDecoration.collapsed(
                hintText: 'Add notes, links or context',
                hintStyle: TaskaraText.taskFormNotes.copyWith(color: tokens.mut2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The sub-tasks to be made with the task, and the quiet row that will add
/// one.
class _SubtasksCard extends StatelessWidget {
  const _SubtasksCard({required this.titles});

  final List<String> titles;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return FrostedCard(
      radius: TaskaraMetrics.detailCardRadius,
      padding: TaskaraMetrics.taskFormSubtasksPadding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Sub-tasks',
                style: TaskaraText.taskFormCardHeading.copyWith(color: tokens.mut),
              ),
              if (titles.isNotEmpty)
                Text(
                  '${titles.length}',
                  style: TaskaraText.taskFormCardCount.copyWith(color: tokens.mut2),
                ),
            ],
          ),
          const SizedBox(height: TaskaraMetrics.taskFormSubtaskRowsTop),
          for (final title in titles)
            _SubtaskLine(
              leading: const SubtaskCircle(done: false),
              title: title,
              color: tokens.ink,
            ),
          _SubtaskLine(
            leading: Container(
              width: TaskaraMetrics.subtaskCircleSize,
              height: TaskaraMetrics.subtaskCircleSize,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: tokens.chipind,
                shape: BoxShape.circle,
              ),
              child: IconTheme(
                data: IconThemeData(color: tokens.indt),
                child: const SheetIcon(
                  SheetIconKind.plus,
                  size: TaskaraMetrics.taskFormAddIconSize,
                  strokeWidth: TaskaraMetrics.taskFormAddIconStroke,
                ),
              ),
            ),
            title: 'Add a sub-task',
            color: tokens.indt,
          ),
        ],
      ),
    );
  }
}

class _SubtaskLine extends StatelessWidget {
  const _SubtaskLine({
    required this.leading,
    required this.title,
    required this.color,
  });

  final Widget leading;
  final String title;
  final Color color;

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
          Expanded(
            child: Text(
              title,
              style: TaskaraText.taskFormSubtask.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// The task's tags, and the quiet pill that will add one.
class _Tags extends StatelessWidget {
  const _Tags({required this.names});

  final List<String> names;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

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
          for (final name in names)
            TagPill(label: '#$name', height: TaskaraMetrics.taskFormTagHeight),
          Container(
            height: TaskaraMetrics.taskFormTagHeight,
            padding: const EdgeInsets.only(
              left: TaskaraMetrics.taskFormAddTagStart,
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
                Text(
                  'Tag',
                  style: TaskaraText.tagPill.copyWith(color: tokens.indt),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Add task", dimmed and off until the title says something.
class _AddButton extends StatelessWidget {
  const _AddButton({required this.title, required this.onAdd});

  final TextEditingController title;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: title,
      builder: (context, value, _) {
        final ready = value.text.trim().isNotEmpty;
        return Opacity(
          opacity: ready ? 1 : TaskaraMetrics.taskFormDisabledOpacity,
          child: SheetActionButton.primary(
            label: 'Add task',
            onTap: ready ? onAdd : null,
            flat: !ready,
          ),
        );
      },
    );
  }
}

/// Asks before what was typed is thrown away. Pops true to discard it.
class _DiscardSheet extends StatelessWidget {
  const _DiscardSheet();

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
                'Discard this task?',
                style: TaskaraText.sheetTitle.copyWith(color: tokens.ink),
              ),
            ),
            const SizedBox(height: TaskaraMetrics.deleteSheetBodyTop),
            Text(
              'What you typed will be lost.',
              style: TaskaraText.sheetBody.copyWith(color: tokens.mut),
            ),
            const SizedBox(height: TaskaraMetrics.deleteSheetActionsTop),
            SheetActionButton.primary(
              label: 'Keep editing',
              onTap: () => Navigator.pop(context, false),
            ),
            const SizedBox(height: TaskaraMetrics.deleteSheetActionGap),
            Semantics(
              button: true,
              child: InkWell(
                onTap: () => Navigator.pop(context, true),
                borderRadius: BorderRadius.circular(
                  TaskaraMetrics.sheetActionRadius,
                ),
                child: SizedBox(
                  height: TaskaraMetrics.deleteSheetRowHeight,
                  child: Center(
                    child: Text(
                      'Discard',
                      style: TaskaraText.sheetTextAction.copyWith(
                        color: tokens.red,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
