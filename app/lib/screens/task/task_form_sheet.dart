import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show listEquals, setEquals;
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
import '../../providers/notification_providers.dart'
    show notificationPreferencesProvider;
import '../../providers/task_providers.dart';
import '../../services/notification_service.dart' show notificationServiceProvider;
import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_text.dart';
import '../../theme/taskara_tokens.dart';
import '../../widgets/taskara/calendar/category_art.dart';
import '../../widgets/taskara/frosted_card.dart';
import '../../widgets/taskara/sheet/sheet_pieces.dart';
import '../../widgets/taskara/sheet/taskara_sheet.dart';
import '../../widgets/taskara/task_tiles.dart' show taskaraTileShadows;
import 'new_category_sheet.dart';
import 'task_form_entries.dart';
import 'task_form_pickers.dart';

/// Opens the sheet that adds a task or an event. The day of [initialDueDate]
/// fills in its date.
Future<void> showTaskFormSheet(
  BuildContext context, {
  DateTime? initialDueDate,
}) {
  return showTaskaraSheet<void>(
    context,
    builder: (_) => _TaskFormSheet(initialDueDate: initialDueDate),
  );
}

/// Task [taskId] as it is saved now, with its tags, sub-tasks and repeat rule.
/// Null when it no longer exists.
Future<Task?> readTaskNow(BuildContext context, String taskId) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final provider = taskDetailProvider(taskId);
  // What was read before may be old by now.
  container.invalidate(provider);
  final reading = container.listen(provider.future, (_, __) {});
  try {
    final task = (await reading.read())?.task;
    return task?.deletedAt == null ? task : null;
  } finally {
    reading.close();
  }
}

/// Opens the sheet that edits the task or event [taskId]. The task and the categories are
/// read first, so that every value is there as the sheet shows. Shows nothing
/// when the task no longer exists.
Future<void> showTaskEditSheet(BuildContext context, String taskId) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final categories = container.listen(categoriesProvider.future, (_, __) {});
  try {
    final task = await readTaskNow(context, taskId);
    await categories.read();
    if (task == null || !context.mounted) return;
    await showTaskaraSheet<void>(
      context,
      builder: (_) => _TaskFormSheet(task: task),
    );
  } finally {
    categories.close();
  }
}

/// Whether two repeats say the same.
bool _sameRepeat(RecurrenceSettings? a, RecurrenceSettings? b) {
  if (a == null || b == null) return a == b;
  return a.frequency == b.frequency &&
      a.interval == b.interval &&
      listEquals(a.daysOfWeek, b.daysOfWeek) &&
      a.weekOfMonth == b.weekOfMonth &&
      a.endDate == b.endDate &&
      a.maxCount == b.maxCount;
}

/// [text] as it is saved: trimmed, and null when nothing is left.
String? _trimmed(String? text) {
  final trimmed = text?.trim() ?? '';
  return trimmed.isEmpty ? null : trimmed;
}

/// What opens a picker: the header's category, and cells of the details card.
enum _Picker {
  category,
  date,
  time,
  duration,
  priority,
  repeat,
  reminder,
  starts,
  ends,
}

class _TaskFormSheet extends ConsumerStatefulWidget {
  const _TaskFormSheet({this.initialDueDate, this.task});

  final DateTime? initialDueDate;

  /// The saved task being edited; null while one is being added.
  final Task? task;

  @override
  ConsumerState<_TaskFormSheet> createState() => _TaskFormSheetState();
}

class _TaskFormSheetState extends ConsumerState<_TaskFormSheet> {
  /// What the form opened with for a saved task; null while adding one.
  late final TaskFormValues? _saved = switch (widget.task) {
    null => null,
    final task => TaskFormValues.fromTask(task, task.recurrence),
  };

  late final TextEditingController _title =
      TextEditingController(text: _saved?.title);
  late final TextEditingController _notes =
      TextEditingController(text: _saved?.description);
  final FocusNode _notesFocus = FocusNode();
  final GlobalKey<ScaffoldMessengerState> _messenger = GlobalKey();

  late String _priority = _saved?.priority ?? 'medium';
  late DateTime? _date =
      _saved == null ? _dayOf(widget.initialDueDate) : _saved.date;
  late int? _startMinutes = _saved?.startMinutes;
  late int? _durationMins = _saved?.durationMins;
  late int? _reminderMins = _saved?.reminderMins;

  /// Whether a choice was made in the Reminder picker, None included. From
  /// then on the form never sets the reminder itself.
  bool _reminderChosen = false;

  /// Whether a new task has had its first day, which is when it takes the
  /// default reminder. That happens once.
  bool _reminderDefaulted = false;

  late String? _categoryId = _saved?.categoryId;

  late final TaskRepeat _openedRepeat =
      TaskRepeat.saved(_saved?.repeat, _saved?.event?.startDay ?? _saved?.date);
  late TaskRepeat _repeat = _openedRepeat;

  late final TaskFormEntries _subtasks =
      TaskFormEntries.subtasks(widget.task?.subtasks ?? const []);
  late final TaskFormEntries _tags =
      TaskFormEntries.tags(_saved?.tagNames ?? const []);

  /// Whether the form holds an event. Only a new one is switched; what it holds
  /// that a task also has, but for the title, category, notes and tags, is its
  /// own.
  late bool _isEvent = _saved?.isEvent ?? false;

  /// When the event is: as saved, or from the first time the form is switched
  /// to one. What a new one opened with tells whether it was changed.
  late EventTimes? _event = _saved?.event;
  EventTimes? _openedEvent;

  late final TextEditingController _location =
      TextEditingController(text: _saved?.location);
  final FocusNode _locationFocus = FocusNode();
  late TaskRepeat _eventRepeat = _isEvent ? _openedRepeat : TaskRepeat.never;
  late int? _eventReminderMins = _isEvent ? _saved?.reminderMins : null;

  /// The open picker, if any.
  _Picker? _open;

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    // A new task opened on a day, from the calendar, has its first day now.
    if (_date != null) _defaultReminder();
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    _notesFocus.dispose();
    _location.dispose();
    _locationFocus.dispose();
    _subtasks.dispose();
    _tags.dispose();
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
    _fillDate(DateUtils.dateOnly(now));
    _startMinutes = defaultStartMinutes(_date!, now);
    _durationMins ??= taskDefaultDurationMins;
  }

  /// Gives the task [day] when it has none.
  void _fillDate(DateTime day) {
    if (_date != null) return;
    _date = day;
    _defaultReminder();
  }

  /// Gives a new task the Settings reminder as it gets its first day, unless
  /// the Reminder picker was used. A saved task is never given one.
  void _defaultReminder() {
    if (widget.task != null || _reminderChosen || _reminderDefaulted) return;
    _reminderDefaulted = true;
    _reminderMins = _settingsReminder();
  }

  /// The reminder Settings gives new tasks, and events.
  int? _settingsReminder() {
    final mins = ref.read(notificationPreferencesProvider).defaultReminderMins;
    // 0 is what Settings stores for None.
    return mins > 0 ? mins : null;
  }

  /// Switches a new one between a task and an event. Each keeps what was set
  /// for it, should the form be switched back.
  void _setEvent(bool isEvent) {
    if (isEvent == _isEvent) return;
    // The sub-tasks leave the form, with the field one is typed in.
    _subtasks.close();
    setState(() {
      _isEvent = isEvent;
      _open = null;
      if (!isEvent || _event != null) return;
      _event = _openedEvent =
          EventTimes.opening(widget.initialDueDate, DateTime.now());
      _eventReminderMins = _settingsReminder();
    });
  }

  /// Takes what the wheels of [picker] report. They may still be spinning after
  /// it was told to close.
  void _moveEvent(_Picker picker, EventTimes Function(EventTimes event) move) {
    if (_open != picker) return;
    setState(() => _event = move(_event!));
  }

  /// Sets what was chosen in a picker that one choice closes.
  void _choose(VoidCallback change) => setState(() {
        change();
        _open = null;
      });

  /// Moves the task to [day], and its repeat with it.
  void _setDate(DateTime day) {
    final first = _date == null;
    _date = day;
    _repeat = _repeat.movedTo(day);
    if (first) _defaultReminder();
  }

  /// Takes what the repeat picker reports. "Never" closes it; any other repeat
  /// needs a day.
  void _setRepeat(TaskRepeat repeat) {
    if (repeat.frequency == null) {
      _choose(() => _repeat = repeat);
      return;
    }
    setState(() {
      _fillDate(DateUtils.dateOnly(DateTime.now()));
      _repeat = repeat;
    });
  }

  /// Takes what the Reminder picker reports. A reminder is before a start, so
  /// one needs a day; None does not.
  void _setReminder(int? minutes) {
    _choose(() {
      if (_isEvent) {
        _eventReminderMins = minutes;
        return;
      }
      _reminderChosen = true;
      _reminderMins = minutes;
      if (minutes != null) _date ??= DateUtils.dateOnly(DateTime.now());
    });
    // A reminder the user picked needs the notification and alarm permissions;
    // the one a new task takes from Settings does not ask.
    if (minutes != null) {
      unawaited(ref.read(notificationServiceProvider).ensureReminderPermissions());
    }
  }

  /// Asks for a new category on a sheet of its own, and chooses what comes
  /// back. Closed without one, the form stays as it was.
  Future<void> _newCategory() async {
    final id = await showNewCategorySheet(context);
    if (id == null || !mounted) return;
    _choose(() => _categoryId = id);
  }

  /// Before a sub-task or a tag is typed in, any picker closes. The other
  /// list's field closes itself as the focus moves from it to the new one.
  /// Closing it first would leave no field focused, and drop the keyboard.
  void _startEntry() => setState(() => _open = null);

  /// Takes what is still being typed into its list.
  void _keepEntries() {
    _subtasks.close();
    _tags.close();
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

  /// The repeat to save. One that was not changed is passed on as it was
  /// loaded, so that its rule is not written again.
  RecurrenceSettings? get _repeatSettings {
    final settings = _repeat.settingsFor(_date);
    final saved = _saved;
    if (saved == null || _date == null) return settings;
    final opened = _openedRepeat.settingsFor(saved.date);
    return _sameRepeat(settings, opened) ? saved.repeat : settings;
  }

  /// The event's repeat. An end date that its start has passed does not count.
  TaskRepeat get _eventRepeatNow => _eventRepeat.movedTo(_event!.startDay);

  /// The event's repeat to save, as [_repeatSettings] is a task's.
  RecurrenceSettings? get _eventRepeatSettings {
    final settings = _eventRepeatNow.settingsFor(_event!.startDay);
    final saved = _saved;
    if (saved == null) return settings;
    final opened = _openedRepeat.settingsFor(saved.event!.startDay);
    return _sameRepeat(settings, opened) ? saved.repeat : settings;
  }

  TaskFormValues get _values {
    if (_isEvent) {
      return TaskFormValues(
        title: _title.text.trim(),
        description: _trimmed(_notes.text),
        event: _event,
        location: _trimmed(_location.text),
        reminderMins: _eventReminderMins,
        categoryId: _categoryId,
        tagNames: _tags.items,
        repeat: _eventRepeatSettings,
      );
    }
    return TaskFormValues(
      title: _title.text.trim(),
      description: _trimmed(_notes.text),
      priority: _priority,
      date: _date,
      startMinutes: _startMinutes,
      durationMins: _durationMins,
      reminderMins: _reminderMins,
      categoryId: _categoryId,
      tagNames: _tags.items,
      subtaskTitles: _subtasks.items,
      repeat: _repeatSettings,
    );
  }

  /// Whether anything differs from what the saved task was opened with.
  bool get _changed {
    final saved = _saved!;
    final values = _values;
    if (_isEvent) return !values.sameEventAs(saved);
    return values.title != saved.title.trim() ||
        values.description != _trimmed(saved.description) ||
        values.priority != saved.priority ||
        values.date != saved.date ||
        values.startMinutes != saved.startMinutes ||
        values.durationMins != saved.durationMins ||
        values.reminderMins != saved.reminderMins ||
        values.categoryId != saved.categoryId ||
        !setEquals(values.tagNames.toSet(), saved.tagNames.toSet()) ||
        !identical(values.repeat, saved.repeat) ||
        _subtasks.changed;
  }

  /// The form as a task, to be put into the words the detail sheet uses. For an
  /// event, [at] is the moment to put into words: its start or its end.
  Task _preview(DateTime now, {DateTime? at}) {
    final values = _values;
    final repeat = _isEvent ? values.repeat : _repeat.settingsFor(_date);
    return Task(
      id: '',
      userId: '',
      title: '',
      status: 'pending',
      priority: _priority,
      kind: values.kind,
      eventAllDay: values.eventAllDay,
      dueAt: at ?? values.dueAt,
      durationMins: values.durationMins,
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
    _keepEntries();
    final notifier = ref.read(taskNotifierProvider.notifier);
    final task = widget.task;
    try {
      if (task == null) {
        await notifier.createTaskFromForm(
          userId: ref.read(currentUserIdProvider) ?? 'guest',
          values: _values,
        );
      } else if (_changed) {
        // With nothing changed, nothing is written.
        await notifier.updateTaskFromForm(taskId: task.id, values: _values);
        await _subtasks.write(
          delete: notifier.deleteSubtask,
          rename: notifier.renameSubtask,
          add: (title) async =>
              (await notifier.addSubtask(task.id, title))?.id,
        );
      }
    } catch (error) {
      debugPrint('Saving a task failed: $error');
      if (!mounted) return;
      _saving = false;
      _messenger.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              _isEvent
                  ? "Couldn't save event. Try again."
                  : "Couldn't save task. Try again.",
            ),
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

  /// Whether the sheet may close now. It asks first if something would be
  /// lost: for a new task, what was typed in the title or notes, or as a
  /// sub-task or tag, and an event's place, times, repeat and reminder; for a
  /// saved one, any change.
  Future<bool> _mayClose() async {
    // The save closes the sheet itself.
    if (_saving) return false;
    _keepEntries();
    final adding = widget.task == null;
    final untouched = adding
        ? _title.text.trim().isEmpty &&
            _notes.text.trim().isEmpty &&
            _subtasks.items.isEmpty &&
            _tags.items.isEmpty &&
            _location.text.trim().isEmpty &&
            _event == _openedEvent &&
            _eventRepeat.frequency == null &&
            (_event == null || _eventReminderMins == _settingsReminder())
        : !_changed;
    if (untouched) return true;
    final discard = await showTaskaraSheet<bool>(
      context,
      builder: (_) => adding
          ? _DiscardSheet(
              title: _isEvent ? 'Discard this event?' : 'Discard this task?',
              body: 'What you typed will be lost.',
            )
          : const _DiscardSheet(
              title: 'Discard changes?',
              body: 'Your changes will be lost.',
            ),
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
            bottomBar: _SaveButton(
              label: widget.task != null
                  ? 'Save changes'
                  : _isEvent
                      ? 'Add event'
                      : 'Add task',
              title: _title,
              onTap: _save,
            ),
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
    final adding = widget.task == null;
    void close() => Navigator.of(context).maybePop();

    // The header is wider than the rest: the X's tap area reaches into the
    // sheet's side padding.
    return SheetBleed(
      right: TaskaraMetrics.taskFormCloseBleed,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (adding) ...[
            _KindRow(isEvent: _isEvent, onSelect: _setEvent, onClose: close),
            const SizedBox(height: TaskaraMetrics.taskFormTitleTop),
          ],
          _Header(
            category: category,
            tinted: _isEvent,
            open: _open == _Picker.category,
            onCategory: () => _toggle(_Picker.category),
            onClose: adding ? null : close,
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
                _TitleField(
                  hint: _isEvent
                      ? "What's happening?"
                      : 'What needs to be done?',
                  controller: _title,
                  autofocus: widget.task == null,
                ),
                const SizedBox(height: TaskaraMetrics.taskFormDetailsTop),
                if (_isEvent) _eventCard(tokens) else _detailsCard(tokens),
                const SizedBox(height: TaskaraMetrics.detailCardGap),
                if (_isEvent) ...[
                  _LocationCard(
                    controller: _location,
                    focusNode: _locationFocus,
                  ),
                  const SizedBox(height: TaskaraMetrics.detailCardGap),
                ],
                // Keyed, as a field keeps its focus when the form is switched.
                _NotesCard(
                  key: const ValueKey('notes'),
                  controller: _notes,
                  focusNode: _notesFocus,
                ),
                if (!_isEvent) ...[
                  const SizedBox(height: TaskaraMetrics.detailCardGap),
                  TaskFormSubtasks(entries: _subtasks, onStart: _startEntry),
                ],
                TaskFormTags(
                  key: const ValueKey('tags'),
                  entries: _tags,
                  onStart: _startEntry,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  _CellData _cell(
    String label,
    String value,
    Color color,
    _Picker picker, {
    String? line,
  }) =>
      (
        label: label,
        value: value,
        line: line,
        color: color,
        open: _open == picker,
        onTap: () => _toggle(picker),
      );

  Widget _reveal(_Picker picker, WidgetBuilder builder) =>
      PickerReveal(open: _open == picker, builder: builder);

  /// An event's details: when it starts and ends, its repeat and its reminder.
  Widget _eventCard(TaskaraTokens tokens) {
    final now = DateTime.now();
    final event = _event!;
    final repeat = _eventRepeatNow;

    _CellData moment(String label, DateTime at, _Picker picker) {
      final task = _preview(now, at: at);
      return _cell(
        label,
        detailDateLabel(task, now),
        tokens.ink,
        picker,
        line: detailTimeLabel(task),
      );
    }

    return _DetailsCard(
      key: const ValueKey('event'),
      rows: [
        (
          left: moment('Starts', event.start, _Picker.starts),
          right: moment('Ends', event.end, _Picker.ends),
          pickers: [
            _reveal(
              _Picker.starts,
              (_) => EventMomentPicker(
                day: event.startDay,
                minutes: event.startMinutes,
                allDay: event.allDay,
                onAllDay: (allDay) =>
                    _moveEvent(_Picker.starts, (e) => e.withAllDay(allDay)),
                onDay: (day) =>
                    _moveEvent(_Picker.starts, (e) => e.startingAt(day: day)),
                onMinutes: (minutes) => _moveEvent(
                  _Picker.starts,
                  (e) => e.startingAt(minutes: minutes),
                ),
              ),
            ),
            _reveal(
              _Picker.ends,
              (_) => EventMomentPicker(
                day: event.endDay,
                minutes: event.endMinutes,
                allDay: event.allDay,
                onDay: (day) =>
                    _moveEvent(_Picker.ends, (e) => e.endingAt(day: day)),
                onMinutes: (minutes) => _moveEvent(
                  _Picker.ends,
                  (e) => e.endingAt(minutes: minutes),
                ),
              ),
            ),
          ],
        ),
        (
          left: _cell(
            'Repeats',
            detailRepeatLabel(_preview(now)),
            repeat.frequency == null ? tokens.mut : tokens.ink,
            _Picker.repeat,
          ),
          right: _cell(
            'Reminder',
            reminderCellLabel(_eventReminderMins),
            _eventReminderMins == null ? tokens.mut : tokens.ink,
            _Picker.reminder,
          ),
          pickers: [
            _reveal(
              _Picker.repeat,
              (_) => TaskRepeatPicker(
                repeat: repeat,
                date: event.startDay,
                today: DateUtils.dateOnly(now),
                open: _open == _Picker.repeat,
                onChanged: (repeat) {
                  if (repeat.frequency == null) {
                    _choose(() => _eventRepeat = repeat);
                  } else {
                    setState(() => _eventRepeat = repeat);
                  }
                },
              ),
            ),
            _reveal(
              _Picker.reminder,
              (_) => TaskReminderPicker(
                reminderMins: _eventReminderMins,
                note: 'Before the event starts',
                onPick: _setReminder,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _detailsCard(TaskaraTokens tokens) {
    final now = DateTime.now();
    final task = _preview(now);
    final time = _startMinutes == null ? null : detailTimeLabel(task);

    return _DetailsCard(
      key: const ValueKey('task'),
      rows: [
        (
          left: _date == null
              ? _cell('Date', 'Add date', tokens.indt, _Picker.date)
              : _cell(
                  'Date',
                  detailDateLabel(task, now),
                  tokens.ink,
                  _Picker.date,
                ),
          right: time == null
              ? _cell('Time', 'Add time', tokens.indt, _Picker.time)
              : _cell('Time', time, tokens.ink, _Picker.time),
          pickers: [
            _reveal(
              _Picker.date,
              (_) => TaskDatePicker(
                selected: _date,
                today: DateUtils.dateOnly(now),
                onPick: (day) => _choose(() => _setDate(day)),
                // A time, a repeat and a reminder need a day, so they go with
                // the date.
                onClear: () => _choose(() {
                  _date = null;
                  _startMinutes = null;
                  _repeat = TaskRepeat.never;
                  _reminderMins = null;
                }),
              ),
            ),
            _reveal(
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
          left: _cell(
            'Duration',
            detailDurationLabel(task),
            _durationMins == null ? tokens.mut : tokens.ink,
            _Picker.duration,
          ),
          right: _cell(
            'Priority',
            detailPriorityLabel(task),
            tokens.ink,
            _Picker.priority,
          ),
          pickers: [
            _reveal(
              _Picker.duration,
              (_) => TaskDurationPicker(
                durationMins: _durationMins,
                onPick: (minutes) => _choose(() => _durationMins = minutes),
              ),
            ),
            _reveal(
              _Picker.priority,
              (_) => TaskPriorityPicker(
                priority: _priority,
                onPick: (priority) => _choose(() => _priority = priority),
              ),
            ),
          ],
        ),
        (
          left: _cell(
            'Repeats',
            detailRepeatLabel(task),
            _repeat.frequency == null ? tokens.mut : tokens.ink,
            _Picker.repeat,
          ),
          right: _cell(
            'Reminder',
            reminderCellLabel(_reminderMins),
            _reminderMins == null ? tokens.mut : tokens.ink,
            _Picker.reminder,
          ),
          pickers: [
            _reveal(
              _Picker.repeat,
              (_) => TaskRepeatPicker(
                repeat: _repeat,
                date: _date ?? DateUtils.dateOnly(now),
                today: DateUtils.dateOnly(now),
                open: _open == _Picker.repeat,
                onChanged: _setRepeat,
              ),
            ),
            _reveal(
              _Picker.reminder,
              (_) => TaskReminderPicker(
                reminderMins: _reminderMins,
                onPick: _setReminder,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The Task and Event switch over a form that adds, and the close X across from
/// it.
class _KindRow extends StatelessWidget {
  const _KindRow({
    required this.isEvent,
    required this.onSelect,
    required this.onClose,
  });

  final bool isEvent;
  final ValueChanged<bool> onSelect;
  final VoidCallback onClose;

  /// The switch's border and the room round its segments.
  static const double _edge =
      TaskaraFrost.borderWidth + TaskaraMetrics.calendarSwitchPadding;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Padding(
      // The X stands a little further in here than in the header.
      padding: const EdgeInsets.only(
        left: TaskaraMetrics.detailInset,
        right: TaskaraMetrics.taskFormCloseBleed - TaskaraMetrics.detailInset,
      ),
      child: SizedBox(
        height: TaskaraMetrics.taskPickerShortcutHeight + 2 * _edge,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Stack(
              children: [
                // Behind the segments rather than round them: the card clips
                // what is in it, and the pill's shadow reaches past its edge.
                const Positioned.fill(
                  child: FrostedCard(
                    radius: TaskaraMetrics.calendarSunTileRadius,
                    blurSigma: TaskaraMetrics.calendarSwitchBlurSigma,
                    child: SizedBox.expand(),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: _edge),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _segment(tokens, 'Task', event: false),
                      _segment(tokens, 'Event', event: true),
                    ],
                  ),
                ),
              ],
            ),
            SheetIconButton(
              onTap: onClose,
              icon: const SheetIcon(SheetIconKind.close, label: 'Close'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _segment(TaskaraTokens tokens, String label, {required bool event}) {
    final active = event == isEvent;

    return Semantics(
      button: true,
      selected: active,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onSelect(event),
        // The padding above and below the pill takes the tap too.
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: _edge),
          child: Container(
            height: TaskaraMetrics.taskPickerShortcutHeight,
            padding: const EdgeInsets.symmetric(
              horizontal: TaskaraMetrics.detailCardSidePadding,
            ),
            alignment: Alignment.center,
            decoration: active
                ? BoxDecoration(
                    color: tokens.thumbSolid,
                    borderRadius: BorderRadius.circular(
                      TaskaraMetrics.taskPickerCellInkRadius,
                    ),
                    boxShadow: taskaraTileShadows(tokens),
                  )
                : null,
            child: Text(
              label,
              maxLines: 1,
              style: active
                  ? TaskaraText.taskPickerChoice.copyWith(color: tokens.indt)
                  : TaskaraText.taskRepeatLabel.copyWith(color: tokens.mut),
            ),
          ),
        ),
      ),
    );
  }
}

/// The art tile and the category, which open the category card, and the close
/// X across from them, unless it is in a row above.
class _Header extends StatelessWidget {
  const _Header({
    required this.category,
    required this.tinted,
    required this.open,
    required this.onCategory,
    required this.onClose,
  });

  final Category? category;

  /// Whether the tile is an event's.
  final bool tinted;
  final bool open;
  final VoidCallback onCategory;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final category = this.category;
    final onClose = this.onClose;
    final art = categoryArtFor(category, fallback: tokens.indt);

    final tile = category == null && !tinted
        ? const SheetArtTile.empty()
        : SheetArtTile(kind: art.kind, color: art.color, tinted: tinted);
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
          if (onClose != null)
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

/// The title, which wraps but holds no line breaks. A new task's is focused as
/// the sheet opens.
class _TitleField extends StatelessWidget {
  const _TitleField({
    required this.hint,
    required this.controller,
    required this.autofocus,
  });

  /// Shown while the title is empty.
  final String hint;
  final TextEditingController controller;
  final bool autofocus;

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
        autofocus: autofocus,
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
              hint,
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

  /// Under the value, such as an event's time.
  String? line,
  Color color,
  bool open,
  VoidCallback? onTap,
});

/// Two cells side by side, and the pickers that open under them.
typedef _RowData = ({_CellData left, _CellData right, List<Widget> pickers});

/// Two columns of labelled values, with hairlines between them.
class _DetailsCard extends StatelessWidget {
  const _DetailsCard({super.key, required this.rows});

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
                if (data.line case final line?) ...[
                  const SizedBox(height: TaskaraMetrics.calendarTextInset),
                  _OneLine(
                    line,
                    style: TaskaraText.taskRepeatLabel.copyWith(
                      color: tokens.mut,
                    ),
                  ),
                ],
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

/// An event's place, on one line under its heading. A tap anywhere on the card
/// goes to it.
class _LocationCard extends StatelessWidget {
  const _LocationCard({required this.controller, required this.focusNode});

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
              'Location',
              style: TaskaraText.taskFormCardHeading.copyWith(color: tokens.mut),
            ),
            const SizedBox(height: TaskaraMetrics.taskFormNotesTextTop),
            TextField(
              controller: controller,
              focusNode: focusNode,
              maxLines: 1,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.done,
              textCapitalization: TextCapitalization.words,
              inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
              style: TaskaraText.taskFormSubtask.copyWith(color: tokens.ink),
              cursorColor: tokens.indt,
              decoration: InputDecoration.collapsed(
                hintText: 'Add a place',
                hintStyle: TaskaraText.taskFormNotes.copyWith(color: tokens.mut2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The notes under their heading. A tap anywhere on the card goes to them.
class _NotesCard extends StatelessWidget {
  const _NotesCard({
    super.key,
    required this.controller,
    required this.focusNode,
  });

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

/// The button that saves, dimmed and off until the title says something.
class _SaveButton extends StatelessWidget {
  const _SaveButton({
    required this.label,
    required this.title,
    required this.onTap,
  });

  final String label;
  final TextEditingController title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: title,
      builder: (context, value, _) {
        final ready = value.text.trim().isNotEmpty;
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

/// Asks before what was typed is thrown away. Pops true to discard it.
class _DiscardSheet extends StatelessWidget {
  const _DiscardSheet({required this.title, required this.body});

  final String title;
  final String body;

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
                title,
                style: TaskaraText.sheetTitle.copyWith(color: tokens.ink),
              ),
            ),
            const SizedBox(height: TaskaraMetrics.deleteSheetBodyTop),
            Text(
              body,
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
