import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:taskara/models/category.dart';
import 'package:taskara/models/subtask.dart';
import 'package:taskara/models/task.dart';
import 'package:taskara/models/task_detail_data.dart';
import 'package:taskara/providers/category_providers.dart';
import 'package:taskara/providers/task_providers.dart';
import 'package:taskara/screens/task/task_detail_screen.dart';
import 'package:taskara/screens/task/task_form_pickers.dart'
    show reminderLeadLabel;
import 'package:taskara/theme/taskara_metrics.dart';
import 'package:taskara/theme/taskara_text.dart';
import 'package:taskara/theme/taskara_tokens.dart';
import 'package:taskara/widgets/taskara/calendar/category_art.dart';
import 'package:taskara/widgets/taskara/frosted_card.dart';
import 'package:taskara/widgets/taskara/sheet/sheet_pieces.dart';
import 'package:taskara/widgets/taskara/sheet/taskara_sheet.dart';

/// A task in a tall sheet: what it is, when, its notes, sub-tasks and tags,
/// over the actions that move it on. An event's sheet is as tall as what it
/// says, and has no actions.
class TaskDetailSheet extends ConsumerStatefulWidget {
  const TaskDetailSheet({super.key, required this.taskId});

  final String taskId;

  /// Opens the sheet for the task over the whole app.
  static Future<void> show(BuildContext context, String taskId) {
    return showTaskaraSheet<void>(
      context,
      builder: (_) => TaskDetailSheet(taskId: taskId),
    );
  }

  @override
  ConsumerState<TaskDetailSheet> createState() => _TaskDetailSheetState();
}

class _TaskDetailSheetState extends ConsumerState<TaskDetailSheet> {
  /// True while a status change is being saved.
  bool _saving = false;

  /// The event last shown. It stays while the sheet closes after it is deleted,
  /// so that the sheet keeps its height on the way out.
  Task? _event;

  Future<void> _setStatus(String status) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(taskNotifierProvider.notifier)
          .updateStatus(widget.taskId, status);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Closes the sheet, unless something is open over it or it is on its way
  /// out already.
  void _close() {
    if (!mounted) return;
    if (ModalRoute.of(context)?.isCurrent ?? false) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = taskDetailProvider(widget.taskId);
    // The task is gone.
    ref.listen(provider, (_, next) {
      if (next.hasValue && next.value == null) _close();
    });

    final read = ref.watch(provider).value?.task;
    if (read != null) _event = read.isEvent ? read : null;
    final task = read ?? _event;
    // Loading, failed or gone: the sheet alone.
    if (task == null) return const TaskaraSheet();

    final now = ref.watch(dashboardClockProvider);
    final category = task.categoryId == null
        ? null
        : (ref.watch(categoriesProvider).value ?? const <Category>[])
            .where((category) => category.id == task.categoryId)
            .firstOrNull;
    final notes = task.description?.trim() ?? '';
    final notifier = ref.read(taskNotifierProvider.notifier);
    void edit() => openTaskEditFromSheet(context, task.id);
    void delete() => showTaskDeleteSheet(context, ref, task);

    if (!detailHasActions(task)) {
      return _EventSheet(
        event: task,
        now: now,
        category: category,
        notes: notes,
        onEdit: edit,
        onDelete: delete,
      );
    }

    // A done task is only shown: nothing in it invites adding.
    final open = !task.isDone;
    final bare = notes.isEmpty && task.subtasks.isEmpty && task.tags.isEmpty;

    return TaskaraSheet(
      bottomBar: _Actions(
        task: task,
        onStatus: _saving ? null : _setStatus,
      ),
      // The header is wider than the rest: the bin's tap area reaches into the
      // sheet's side padding.
      child: _Bleed(
        right: TaskaraMetrics.detailHeaderBleed,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(
              task: task,
              category: category,
              onEdit: edit,
              onDelete: delete,
            ),
            Padding(
              padding: const EdgeInsets.only(
                right: TaskaraMetrics.detailHeaderBleed,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Title(task: task, now: now, category: category),
                  const SizedBox(height: TaskaraMetrics.detailCardGap),
                  _DetailsCard(task: task, now: now),
                  if (notes.isNotEmpty) ...[
                    const SizedBox(height: TaskaraMetrics.detailCardGap),
                    _NotesCard(notes: notes),
                  ],
                  if (open && bare)
                    _BareBlock(onAdd: edit)
                  else if (task.subtasks.isNotEmpty || open) ...[
                    const SizedBox(height: TaskaraMetrics.detailCardGap),
                    _SubtasksCard(
                      task: task,
                      canAdd: open,
                      onToggle: (subtask) =>
                          notifier.setSubtaskDone(subtask.id, !subtask.isDone),
                      onAdd: (title) => notifier.addSubtask(task.id, title),
                    ),
                  ],
                  if (task.tags.isNotEmpty) _Tags(task: task),
                  // Room to scroll the sub-task field clear of the keyboard.
                  SizedBox(height: MediaQuery.viewInsetsOf(context).bottom),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An event: what it is, when and where, its notes and its tags.
class _EventSheet extends StatelessWidget {
  const _EventSheet({
    required this.event,
    required this.now,
    required this.category,
    required this.notes,
    required this.onEdit,
    required this.onDelete,
  });

  final Task event;
  final DateTime now;
  final Category? category;

  /// Trimmed; empty for none.
  final String notes;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final location = event.location?.trim() ?? '';
    // The sheet's own height over its content: the line and the handle.
    const above = TaskaraMetrics.sheetTopLineWidth +
        TaskaraMetrics.sheetHandleTop +
        TaskaraMetrics.sheetHandleHeight;

    return TaskaraSheet.short(
      child: ConstrainedBox(
        // No taller than a task's sheet; what is longer scrolls.
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height -
              TaskaraMetrics.sheetTop -
              above,
        ),
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            TaskaraMetrics.sheetSidePadding,
            TaskaraMetrics.sheetContentTop,
            TaskaraMetrics.sheetSidePadding,
            TaskaraMetrics.detailEventBottomPadding +
                MediaQuery.viewPaddingOf(context).bottom,
          ),
          child: _Bleed(
            right: TaskaraMetrics.detailHeaderBleed,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Header(
                  task: event,
                  category: category,
                  onEdit: onEdit,
                  onDelete: onDelete,
                ),
                Padding(
                  padding: const EdgeInsets.only(
                    right: TaskaraMetrics.detailHeaderBleed,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Title(task: event, now: now, category: category),
                      const SizedBox(height: TaskaraMetrics.detailCardGap),
                      _DetailsCard(task: event, now: now),
                      if (location.isNotEmpty) ...[
                        const SizedBox(height: TaskaraMetrics.detailCardGap),
                        _LocationCard(location: location),
                      ],
                      if (notes.isNotEmpty) ...[
                        const SizedBox(height: TaskaraMetrics.detailCardGap),
                        _NotesCard(notes: notes),
                      ],
                      if (event.tags.isNotEmpty) _Tags(task: event),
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

class _Tags extends StatelessWidget {
  const _Tags({required this.task});

  final Task task;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        TaskaraMetrics.detailInset,
        TaskaraMetrics.detailCardGap,
        TaskaraMetrics.detailInset,
        0,
      ),
      child: Wrap(
        spacing: TaskaraMetrics.detailTagGap,
        runSpacing: TaskaraMetrics.detailTagGap,
        children: [
          for (final tag in task.tags) TagPill(label: '#${tag.name}'),
        ],
      ),
    );
  }
}

/// Lays its child out [right] wider than the room it is given, and lets taps
/// reach the part that sticks out.
class _Bleed extends SingleChildRenderObjectWidget {
  const _Bleed({required this.right, required super.child});

  final double right;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderBleed(right);

  @override
  void updateRenderObject(BuildContext context, _RenderBleed renderObject) {
    renderObject.right = right;
  }
}

class _RenderBleed extends RenderShiftedBox {
  _RenderBleed(this._right) : super(null);

  double _right;
  set right(double value) {
    if (value == _right) return;
    _right = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final child = this.child!;
    child.layout(
      constraints.copyWith(
        minWidth: constraints.minWidth + _right,
        maxWidth: constraints.maxWidth + _right,
      ),
      parentUsesSize: true,
    );
    size = constraints.constrain(
      Size(child.size.width - _right, child.size.height),
    );
  }

  // No check against this box's own size: the child is wider.
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      hitTestChildren(result, position: position);
}

/// The art tile, and the pencil and the bin across from it.
class _Header extends StatelessWidget {
  const _Header({
    required this.task,
    required this.category,
    required this.onEdit,
    required this.onDelete,
  });

  final Task task;
  final Category? category;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final art = task.isEvent
        ? eventArtFor(category, tokens)
        : categoryArtFor(category, fallback: tokens.indt);
    final noun = task.isEvent ? 'event' : 'task';

    return Padding(
      padding: const EdgeInsets.only(left: TaskaraMetrics.detailInset),
      child: Row(
        children: [
          Opacity(
            opacity: task.isDone ? TaskaraMetrics.detailDoneOpacity : 1,
            child: SheetArtTile(
              kind: art.kind,
              color: art.color,
              tinted: task.isEvent,
            ),
          ),
          const Spacer(),
          SheetIconButton(
            onTap: onEdit,
            icon: SheetIcon(SheetIconKind.pencil, label: 'Edit $noun'),
          ),
          SheetIconButton(
            onTap: onDelete,
            icon: SheetIcon(SheetIconKind.bin, label: 'Delete $noun'),
          ),
        ],
      ),
    );
  }
}

/// The title over the status, with the category name across from it.
class _Title extends StatelessWidget {
  const _Title({
    required this.task,
    required this.now,
    required this.category,
  });

  final Task task;
  final DateTime now;
  final Category? category;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final category = this.category;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        TaskaraMetrics.detailInset,
        TaskaraMetrics.detailTitleTop,
        TaskaraMetrics.detailInset,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Opacity(
            opacity: task.isDone ? TaskaraMetrics.detailDoneOpacity : 1,
            child: Text(
              task.title,
              maxLines: TaskaraMetrics.detailTitleMaxLines,
              overflow: TextOverflow.ellipsis,
              style: TaskaraText.detailTitle.copyWith(
                color: tokens.ink,
                decoration: task.isDone ? TextDecoration.lineThrough : null,
                decorationColor: tokens.ink,
                decorationThickness: TaskaraMetrics.detailTitleStrike,
              ),
            ),
          ),
          const SizedBox(height: TaskaraMetrics.detailStatusTop),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  detailStatusLabel(task, now),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TaskaraText.detailStatus.copyWith(color: tokens.mut),
                ),
              ),
              if (category != null) ...[
                const SizedBox(width: TaskaraMetrics.detailStatusGap),
                Flexible(
                  child: Text(
                    category.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TaskaraText.detailCategory.copyWith(
                      color: tokens.mut2,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// When the task is due, over its duration, priority and repeat. For an event,
/// when it is, over its length, repeat and reminder.
class _DetailsCard extends StatelessWidget {
  const _DetailsCard({required this.task, required this.now});

  final Task task;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final (date, time) = task.isEvent
        ? detailEventWhen(task, now)
        : (detailDateLabel(task, now), detailTimeLabel(task));
    final reminder = task.reminderMins;
    final start = task.dueAt;
    final end = task.endAt;
    // First to last day, which is too long for half of the row.
    final isRange = task.isEvent &&
        task.isAllDay &&
        start != null &&
        end != null &&
        end.isAfter(start);
    // "No date set" is drawn weaker than a date.
    final when = TaskaraText.detailWhen.copyWith(
      color: task.dueAt == null ? tokens.mut2 : tokens.ink,
    );

    return FrostedCard(
      radius: TaskaraMetrics.detailCardRadius,
      padding: const EdgeInsets.symmetric(
        horizontal: TaskaraMetrics.detailCardSidePadding,
      ),
      child: Opacity(
        opacity: task.isDone ? TaskaraMetrics.detailDoneCardOpacity : 1,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                vertical: TaskaraMetrics.detailBlockPadding,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: TaskaraMetrics.detailWhenLabelHeight,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'When',
                          style: TaskaraText.detailLabel.copyWith(
                            color: tokens.mut2,
                          ),
                        ),
                        if (detailIsOverdue(task, now))
                          Text(
                            'Overdue',
                            style: TaskaraText.detailOverdue.copyWith(
                              color: TaskaraAccents.coralDot,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: TaskaraMetrics.detailWhenValueTop),
                  _Columns(
                    line: tokens.btnline,
                    fitFirst: isRange,
                    children: [
                      _OneLine(date, style: when),
                      if (time != null) _OneLine(time, style: when),
                    ],
                  ),
                ],
              ),
            ),
            Container(
              height: TaskaraMetrics.detailHairline,
              color: tokens.btnline,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                vertical: TaskaraMetrics.detailBlockPadding,
              ),
              child: _Columns(
                line: tokens.btnline,
                children: task.isEvent
                    ? [
                        _Fact(label: 'Length', value: detailEventLength(task)),
                        _Fact(label: 'Repeats', value: detailRepeatLabel(task)),
                        _Fact(
                          label: 'Reminder',
                          value: reminder == null
                              ? 'None'
                              : reminderLeadLabel(reminder),
                        ),
                      ]
                    : [
                        _Fact(
                          label: 'Duration',
                          value: detailDurationLabel(task),
                        ),
                        _Fact(
                          label: 'Priority',
                          value: detailPriorityLabel(task),
                        ),
                        _Fact(label: 'Repeats', value: detailRepeatLabel(task)),
                      ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Equal columns, each after the first behind an upright hairline.
class _Columns extends StatelessWidget {
  const _Columns({
    required this.line,
    this.fitFirst = false,
    required this.children,
  });

  final Color line;

  /// Whether the first column is as wide as what it holds, with the same space
  /// on both sides of the hairline, and the second takes the rest.
  final bool fitFirst;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (fitFirst) return _fitted();
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, child) in children.indexed) ...[
            if (index > 0) ...[
              Container(width: TaskaraMetrics.detailHairline, color: line),
              const SizedBox(width: TaskaraMetrics.detailColumnInset),
            ],
            Expanded(child: child),
          ],
        ],
      ),
    );
  }

  Widget _fitted() {
    final [first, second] = children;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(child: first),
          const SizedBox(width: TaskaraMetrics.detailColumnInset),
          Container(width: TaskaraMetrics.detailHairline, color: line),
          const SizedBox(width: TaskaraMetrics.detailColumnInset),
          second,
        ],
      ),
    );
  }
}

/// A small label over its value.
class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _OneLine(
          label,
          style: TaskaraText.detailLabel.copyWith(color: tokens.mut2),
        ),
        const SizedBox(height: TaskaraMetrics.detailFactValueTop),
        _OneLine(
          value,
          style: TaskaraText.detailFact.copyWith(color: tokens.ink),
        ),
      ],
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
      // Takes the column's width when that is set, and the text's when not.
      widthFactor: 1,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(text, maxLines: 1, style: style),
      ),
    );
  }
}

class _LocationCard extends StatelessWidget {
  const _LocationCard({required this.location});

  final String location;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return FrostedCard(
      radius: TaskaraMetrics.detailCardRadius,
      padding: TaskaraMetrics.detailNotesPadding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Location',
            style: TaskaraText.detailCardHeading.copyWith(color: tokens.mut),
          ),
          const SizedBox(height: TaskaraMetrics.taskFormNotesTextTop),
          Text(
            location,
            style: TaskaraText.detailSubtask.copyWith(color: tokens.ink),
          ),
        ],
      ),
    );
  }
}

class _NotesCard extends StatelessWidget {
  const _NotesCard({required this.notes});

  final String notes;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return FrostedCard(
      radius: TaskaraMetrics.detailCardRadius,
      padding: TaskaraMetrics.detailNotesPadding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Notes',
            style: TaskaraText.detailCardHeading.copyWith(color: tokens.mut),
          ),
          const SizedBox(height: TaskaraMetrics.detailNotesTextTop),
          Text(
            notes,
            style: TaskaraText.detailNotes.copyWith(color: tokens.mut),
          ),
        ],
      ),
    );
  }
}

/// What a task with a title alone shows under its details: two lines and the
/// way to add the rest.
class _BareBlock extends StatelessWidget {
  const _BareBlock({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Padding(
      padding: TaskaraMetrics.detailBarePadding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Nothing else added yet',
            textAlign: TextAlign.center,
            style: TaskaraText.detailEmptyTitle.copyWith(color: tokens.mut),
          ),
          const SizedBox(height: TaskaraMetrics.detailBareLineTop),
          Text(
            'Notes, sub-tasks and tags show here once you add them.',
            textAlign: TextAlign.center,
            style: TaskaraText.detailBareLine.copyWith(color: tokens.mut2),
          ),
          const SizedBox(height: TaskaraMetrics.detailBarePillTop),
          SheetPill(label: 'Add details', onTap: onAdd),
        ],
      ),
    );
  }
}

/// How many sub-tasks are done, over one row for each, and the way to add
/// one. With none, two lines and the pill that adds the first.
class _SubtasksCard extends StatefulWidget {
  const _SubtasksCard({
    required this.task,
    required this.canAdd,
    required this.onToggle,
    required this.onAdd,
  });

  final Task task;

  /// False for a done task, which shows its sub-tasks and no more.
  final bool canAdd;

  final ValueChanged<Subtask> onToggle;
  final ValueChanged<String> onAdd;

  @override
  State<_SubtasksCard> createState() => _SubtasksCardState();
}

class _SubtasksCardState extends State<_SubtasksCard> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  /// Keeps the field, and the keyboard with it, as the first sub-task turns
  /// the empty card into a list.
  final _field = GlobalKey();

  /// True while the field shows in place of the pill or the add row.
  bool _adding = false;

  /// True once the keyboard has come up for the field.
  bool _keyboardUp = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  @override
  void dispose() {
    _focus
      ..removeListener(_onFocus)
      ..dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(_SubtasksCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A sub-task just added pushes the field down, towards the keyboard.
    if (_adding &&
        widget.task.subtasks.length != oldWidget.task.subtasks.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
    }
  }

  /// Scrolls the sheet until the field is clear of the keyboard.
  void _reveal() {
    final box = _field.currentContext?.findRenderObject();
    if (!mounted || box is! RenderBox || !box.hasSize) return;
    const gap = TaskaraMetrics.detailInputKeyboardGap;
    box.showOnScreen(
      rect: Rect.fromLTRB(
        0,
        -gap,
        box.size.width,
        box.size.height + MediaQuery.viewInsetsOf(context).bottom + gap,
      ),
    );
  }

  void _onFocus() {
    if (_focus.hasFocus || !_adding) return;
    setState(() => _adding = false);
    _text.clear();
  }

  void _open() {
    setState(() {
      _adding = true;
      _keyboardUp = false;
    });
    _focus.requestFocus();
  }

  /// The keyboard's Done: adds what was typed and stays for the next one, or
  /// closes on nothing.
  void _submit() {
    final title = _text.text.trim();
    if (title.isEmpty) {
      _focus.unfocus();
      return;
    }
    widget.onAdd(title);
    _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final task = widget.task;
    final adding = _adding && widget.canAdd;

    // The keyboard put away by hand leaves the field its focus: close it.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    if (adding && keyboard > 0) {
      _keyboardUp = true;
    } else if (adding && _keyboardUp) {
      _keyboardUp = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => _focus.unfocus());
    }

    final field = _SubtaskField(
      key: _field,
      controller: _text,
      focusNode: _focus,
      keyboard: keyboard,
      onSubmit: _submit,
    );

    return FrostedCard(
      radius: TaskaraMetrics.detailCardRadius,
      padding: TaskaraMetrics.detailSubtasksPadding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Sub-tasks',
                style: TaskaraText.detailCardHeading.copyWith(
                  color: tokens.mut,
                ),
              ),
              if (task.subtasks.isNotEmpty)
                Text(
                  detailSubtaskCount(task),
                  style: TaskaraText.detailCardCount.copyWith(
                    color: tokens.mut2,
                  ),
                ),
            ],
          ),
          if (task.subtasks.isEmpty)
            Padding(
              padding: TaskaraMetrics.detailNoSubtasksPadding,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'No sub-tasks yet',
                    textAlign: TextAlign.center,
                    style: TaskaraText.detailEmptyTitle.copyWith(
                      color: tokens.mut,
                    ),
                  ),
                  const SizedBox(
                    height: TaskaraMetrics.detailNoSubtasksLineTop,
                  ),
                  Text(
                    'Break this task into smaller steps',
                    textAlign: TextAlign.center,
                    style: TaskaraText.detailNoSubtasksLine.copyWith(
                      color: tokens.mut2,
                    ),
                  ),
                  const SizedBox(
                    height: TaskaraMetrics.detailNoSubtasksPillTop,
                  ),
                  // The field takes the pill's place, and its height.
                  SizedBox(
                    height: TaskaraMetrics.sheetPillHeight,
                    child: adding
                        ? Center(child: field)
                        : SheetPill(label: 'Add a sub-task', onTap: _open),
                  ),
                ],
              ),
            )
          else ...[
            const SizedBox(height: TaskaraMetrics.detailSubtaskRowsTop),
            for (final subtask in task.subtasks)
              _SubtaskRow(
                subtask: subtask,
                onTap: () => widget.onToggle(subtask),
              ),
            if (adding)
              field
            else if (widget.canAdd)
              _AddSubtaskRow(onTap: _open),
          ],
        ],
      ),
    );
  }
}

/// A sub-task's row: what comes first, in the circle's column, then the rest.
class _SubtaskLine extends StatelessWidget {
  const _SubtaskLine({required this.leading, required this.child});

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
          SizedBox.square(
            dimension: TaskaraMetrics.subtaskCircleSize,
            child: Center(child: leading),
          ),
          const SizedBox(width: TaskaraMetrics.detailSubtaskGap),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _SubtaskRow extends StatelessWidget {
  const _SubtaskRow({required this.subtask, required this.onTap});

  final Subtask subtask;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final done = subtask.isDone;

    return Semantics(
      checked: done,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: _SubtaskLine(
          leading: SubtaskCircle(done: done),
          child: Opacity(
            opacity: done ? TaskaraMetrics.detailSubtaskDoneOpacity : 1,
            child: Text(
              subtask.title,
              style: TaskaraText.detailSubtask.copyWith(
                color: tokens.ink,
                decoration: done ? TextDecoration.lineThrough : null,
                decorationColor: tokens.ink,
                decorationThickness: TaskaraMetrics.detailSubtaskStrike,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The quiet last row of the list: a plus and "Add a sub-task".
class _AddSubtaskRow extends StatelessWidget {
  const _AddSubtaskRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: _SubtaskLine(
          leading: IconTheme(
            data: IconThemeData(color: tokens.mut2),
            child: const SheetIcon(
              SheetIconKind.plus,
              size: TaskaraMetrics.detailAddIconSize,
              strokeWidth: TaskaraMetrics.detailAddIconStroke,
            ),
          ),
          child: Text(
            'Add a sub-task',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TaskaraText.detailSubtask.copyWith(color: tokens.mut2),
          ),
        ),
      ),
    );
  }
}

/// The row a new sub-task is typed in: a faint open circle and the field.
class _SubtaskField extends StatelessWidget {
  const _SubtaskField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.keyboard,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final FocusNode focusNode;

  /// How high the keyboard stands over the bottom of the screen.
  final double keyboard;

  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return _SubtaskLine(
      leading: const Opacity(
        opacity: TaskaraMetrics.detailInputCircleOpacity,
        child: SubtaskCircle(done: false),
      ),
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        style: TaskaraText.detailSubtask.copyWith(color: tokens.ink),
        cursorColor: tokens.indt,
        decoration: InputDecoration.collapsed(
          hintText: 'Sub-task name',
          hintStyle: TaskaraText.detailSubtask.copyWith(color: tokens.mut2),
        ),
        maxLines: 1,
        textInputAction: TextInputAction.done,
        textCapitalization: TextCapitalization.sentences,
        inputFormatters: [
          LengthLimitingTextInputFormatter(
            TaskaraMetrics.detailSubtaskMaxLength,
          ),
        ],
        // The sheet does not move for the keyboard, so the field asks for
        // room down to the keyboard's top when it scrolls into view.
        scrollPadding: EdgeInsets.only(
          top: TaskaraMetrics.detailInputKeyboardGap,
          bottom: keyboard + TaskaraMetrics.detailInputKeyboardGap,
        ),
        // Done adds and keeps the field; the default would drop its focus.
        onEditingComplete: onSubmit,
      ),
    );
  }
}

/// The pinned actions: Start and Complete for a pending task, Complete for an
/// ongoing one, Re-open for a done one.
class _Actions extends StatelessWidget {
  const _Actions({required this.task, required this.onStatus});

  final Task task;

  /// Null while a change is being saved.
  final ValueChanged<String>? onStatus;

  @override
  Widget build(BuildContext context) {
    final onStatus = this.onStatus;
    VoidCallback? to(String status) =>
        onStatus == null ? null : () => onStatus(status);

    final complete = SheetActionButton.primary(
      icon: const SheetIcon(
        SheetIconKind.tick,
        size: TaskaraMetrics.sheetActionTickSize,
        strokeWidth: TaskaraMetrics.sheetActionTickStroke,
      ),
      label: 'Complete',
      onTap: to('done'),
    );

    if (task.isDone) {
      return SheetActionButton.frosted(
        icon: const SheetIcon(
          SheetIconKind.reopen,
          size: TaskaraMetrics.sheetActionIconSize,
          strokeWidth: TaskaraMetrics.sheetActionIconStroke,
        ),
        label: 'Re-open',
        onTap: to('pending'),
      );
    }
    if (task.isOngoing) return complete;

    return LayoutBuilder(
      builder: (context, constraints) {
        // As the mockup's flex row shares it out: the gap and the frosted
        // button's border come off first, and the rest is split 1 to 1.25.
        const border = TaskaraFrost.borderWidth * 2;
        final share = (constraints.maxWidth -
                TaskaraMetrics.detailActionGap -
                border) /
            (TaskaraMetrics.detailStartFlex +
                TaskaraMetrics.detailCompleteFlex);

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: share * TaskaraMetrics.detailStartFlex + border,
              child: SheetActionButton.frosted(
                icon: const SheetIcon(
                  SheetIconKind.play,
                  size: TaskaraMetrics.sheetActionIconSize,
                  strokeWidth: TaskaraMetrics.sheetActionIconStroke,
                ),
                label: 'Start',
                onTap: to('ongoing'),
              ),
            ),
            const SizedBox(width: TaskaraMetrics.detailActionGap),
            Expanded(child: complete),
          ],
        );
      },
    );
  }
}
