// lib/screens/task/task_form_screen.dart
//
// Used for both Add Task (taskId == null) and Edit Task (taskId != null).
// All state is local — only committed on Save tap.

import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import 'package:taskara/models/task.dart';
import 'package:taskara/models/category.dart';
import 'package:taskara/models/subtask.dart';
import 'package:taskara/providers/task_providers.dart';
import 'package:taskara/providers/category_providers.dart';
import 'package:taskara/providers/auth_providers.dart';
import 'package:taskara/theme/app_colors.dart';
import 'package:taskara/widgets/glass_container.dart';
import 'package:taskara/widgets/status_badge.dart';
import 'package:taskara/widgets/priority_badge.dart';
import 'package:taskara/widgets/category_chip.dart';
import 'package:taskara/widgets/taskara/calendar/category_art.dart';

const _uuid = Uuid();

// ─────────────────────────────────────────────────────────────────────────────
// Local reminder model
// ─────────────────────────────────────────────────────────────────────────────

class _Reminder {
  final String id;
  final int offsetMins; // minutes before start/due

  const _Reminder({required this.id, required this.offsetMins});

  String get label {
    if (offsetMins < 60) return '${offsetMins} min before';
    if (offsetMins == 60) return '1 hour before';
    if (offsetMins < 1440) return '${offsetMins ~/ 60} hours before';
    return '1 day before';
  }

  static const presets = [15, 30, 60, 120, 1440];
}

// ─────────────────────────────────────────────────────────────────────────────
// Local subtask draft model
// ─────────────────────────────────────────────────────────────────────────────

class _SubtaskDraft {
  final String id;
  String title;
  bool isDone;

  _SubtaskDraft({required this.id, required this.title, this.isDone = false});
}

// ─────────────────────────────────────────────────────────────────────────────
// Screen
// ─────────────────────────────────────────────────────────────────────────────

class TaskFormScreen extends ConsumerStatefulWidget {
  /// null → Add mode. Non-null → Edit mode.
  final String? taskId;

  /// The day a new task is due, with no time. Ignored in Edit mode.
  final DateTime? initialDueDate;

  const TaskFormScreen({super.key, this.taskId, this.initialDueDate});

  bool get isEditing => taskId != null;

  @override
  ConsumerState<TaskFormScreen> createState() => _TaskFormScreenState();
}

class _TaskFormScreenState extends ConsumerState<TaskFormScreen> {
  // ── Controllers ──────────────────────────────────────────────────────────
  final _titleCtrl = TextEditingController();
  final _descCtrl  = TextEditingController();
  final _titleFocus = FocusNode();

  // ── Core fields ───────────────────────────────────────────────────────────
  String _status   = 'pending';
  String _priority = 'medium';

  DateTime? _startDate;
  TimeOfDay? _startTime;
  DateTime? _dueDate;
  TimeOfDay? _dueTime;
  int?      _durationMins;

  String?   _categoryId;

  // ── Tags ─────────────────────────────────────────────────────────────────
  final List<String> _tags = [];
  final _tagCtrl = TextEditingController();

  // ── Recurrence ────────────────────────────────────────────────────────────
  bool   _recurEnabled    = false;
  String _recurFrequency  = 'daily';   // daily | weekly | monthly
  int    _recurInterval   = 1;
  final Set<String> _recurDays = {}; // mon tue wed thu fri sat sun
  String _recurEnd        = 'never';  // never | date | count
  DateTime? _recurEndDate;
  int    _recurMaxCount   = 5;

  // ── Reminders ────────────────────────────────────────────────────────────
  final List<_Reminder> _reminders = [];

  // ── Subtasks ──────────────────────────────────────────────────────────────
  final List<_SubtaskDraft> _subtasks = [];
  bool _subtasksExpanded = false;

  // ── UI state ──────────────────────────────────────────────────────────────
  bool _isSaving = false;
  bool _hasChanges = false;
  Task? _originalTask; // used in edit mode

  // ─────────────────────────────────────────────────────────────────────────
  // Lifecycle
  // ─────────────────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _titleCtrl.addListener(_markChanged);
    _descCtrl.addListener(_markChanged);

    if (widget.isEditing) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadTask());
    } else {
      // Pre-filled, not typed: it does not count as a change to discard.
      _dueDate = widget.initialDueDate;
      // Auto-focus title in add mode
      WidgetsBinding.instance.addPostFrameCallback((_) =>
          _titleFocus.requestFocus());
    }
  }

  void _markChanged() => _hasChanges = true;

  Future<void> _loadTask() async {
    final task = await ref
        .read(taskRepositoryProvider)
        .watchTaskById(widget.taskId!)
        .first;
    if (task == null || !mounted) return;
    _originalTask = task;
    setState(() {
      _titleCtrl.text = task.title;
      _descCtrl.text  = task.description ?? '';
      _status   = task.status;
      _priority = task.priority;
      if (task.startAt != null) {
        _startDate = task.startAt;
        _startTime = TimeOfDay.fromDateTime(task.startAt!);
      }
      if (task.dueAt != null) {
        _dueDate = task.dueAt;
        _dueTime = TimeOfDay.fromDateTime(task.dueAt!);
      }
      _durationMins = task.durationMins;
      _categoryId   = task.categoryId;
      _tags.addAll(task.tags.map((t) => t.name));
      _subtasks.addAll(task.subtasks.map((s) => _SubtaskDraft(
            id: s.id,
            title: s.title,
            isDone: s.isDone,
          )));
      if (_subtasks.isNotEmpty) _subtasksExpanded = true;

      // A task whose series was stopped keeps its rule: the card shows its
      // settings with Repeat off.
      _recurEnabled = task.isRecurring;
      if (task.recurrence != null) {
        _recurFrequency = task.recurrence!.frequency;
        _recurInterval  = task.recurrence!.interval;
        _recurDays.addAll(task.recurrence!.daysOfWeek ?? []);
        if (task.recurrence!.endDate != null) {
          _recurEnd     = 'date';
          _recurEndDate = task.recurrence!.endDate;
        } else if (task.recurrence!.maxCount != null) {
          _recurEnd       = 'count';
          _recurMaxCount  = task.recurrence!.maxCount!;
        }
      }
    });
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _titleFocus.dispose();
    _tagCtrl.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Save
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      _titleFocus.requestFocus();
      return;
    }
    if (_isSaving) return;

    final startAt = _buildDateTime(_startDate, _startTime);
    final dueAt   = _buildDateTime(_dueDate, _dueTime);
    if (_recurEnabled && dueAt == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Set a due date to repeat this task')),
      );
      return;
    }
    final repeat = _recurEnabled ? _repeatSettings() : null;

    setState(() => _isSaving = true);

    try {
      final userId = ref.read(currentUserIdProvider) ?? 'guest';
      final notifier = ref.read(taskNotifierProvider.notifier);
      final repo     = ref.read(taskRepositoryProvider);

      if (widget.isEditing && _originalTask != null) {
        final updated = _originalTask!.copyWith(
          title:        title,
          description:  _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
          status:       _status,
          priority:     _priority,
          startAt:      startAt,
          dueAt:        dueAt,
          durationMins: _durationMins,
          categoryId:   _categoryId,
        );
        await notifier.updateTask(
          updated,
          repeatOn: _recurEnabled,
          repeat: repeat,
        );
      } else {
        await notifier.createTask(
          userId:      userId,
          title:       title,
          description: _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
          status:      _status,
          priority:    _priority,
          startAt:     startAt,
          dueAt:       dueAt,
          durationMins: _durationMins,
          categoryId:  _categoryId,
          repeat:      repeat,
        );
      }

      if (mounted) context.pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Couldn't save task. Try again.")),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  /// The Repeat card's values. "On date" with no date picked never ends.
  RecurrenceSettings _repeatSettings() {
    const weekOrder = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
    return RecurrenceSettings(
      frequency: _recurFrequency,
      interval:  _recurInterval,
      daysOfWeek: _recurFrequency == 'weekly'
          ? weekOrder.where(_recurDays.contains).toList()
          : null,
      endDate:  _recurEnd == 'date' ? _recurEndDate : null,
      maxCount: _recurEnd == 'count' ? _recurMaxCount : null,
    );
  }

  static DateTime? _buildDateTime(DateTime? date, TimeOfDay? time) {
    if (date == null) return null;
    final t = time ?? const TimeOfDay(hour: 0, minute: 0);
    return DateTime(date.year, date.month, date.day, t.hour, t.minute);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Cancel guard
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _onCancel() async {
    if (!_hasChanges && _titleCtrl.text.isEmpty) {
      context.pop();
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (_) => _DiscardDialog(),
    );
    if (discard == true && mounted) context.pop();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Build
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark     = Theme.of(context).brightness == Brightness.dark;
    final primary    = isDark ? AppColors.textPrimaryDark   : AppColors.textPrimaryLight;
    final secondary  = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: _FormAppBar(
        isEditing: widget.isEditing,
        isSaving: _isSaving,
        onCancel: _onCancel,
        onSave: _save,
        isDark: isDark,
      ),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Title ────────────────────────────────────────────────────
              _TitleInput(
                controller: _titleCtrl,
                focusNode: _titleFocus,
                primary: primary,
                secondary: secondary,
              ),
              const SizedBox(height: 4),

              // ── Description ───────────────────────────────────────────────
              _DescriptionInput(
                controller: _descCtrl,
                primary: primary,
                secondary: secondary,
              ),
              const SizedBox(height: 16),

              // ── Status & Priority ─────────────────────────────────────────
              _StatusPriorityCard(
                status: _status,
                priority: _priority,
                isDark: isDark,
                onStatusChanged: (s) => setState(() { _status = s; _hasChanges = true; }),
                onPriorityChanged: (p) => setState(() { _priority = p; _hasChanges = true; }),
              ),
              const SizedBox(height: 12),

              // ── Date & Time ───────────────────────────────────────────────
              _DateTimeCard(
                startDate: _startDate,
                startTime: _startTime,
                dueDate: _dueDate,
                dueTime: _dueTime,
                durationMins: _durationMins,
                isDark: isDark,
                secondary: secondary,
                onStartDateTap: () => _pickDate(isStart: true),
                onStartTimeTap: () => _pickTime(isStart: true),
                onDueDateTap: () => _pickDate(isStart: false),
                onDueTimeTap: () => _pickTime(isStart: false),
                onDurationTap: _pickDuration,
                onClearStart: () => setState(() { _startDate = null; _startTime = null; }),
                onClearDue:   () => setState(() { _dueDate = null; _dueTime = null; }),
              ),
              const SizedBox(height: 12),

              // ── Category & Tags ────────────────────────────────────────────
              _CategoryTagsCard(
                categoryId: _categoryId,
                tags: List.unmodifiable(_tags),
                isDark: isDark,
                secondary: secondary,
                onCategorySelected: (id) => setState(() { _categoryId = id; _hasChanges = true; }),
                onTagAdded: _addTag,
                onTagRemoved: (tag) => setState(() { _tags.remove(tag); _hasChanges = true; }),
              ),
              const SizedBox(height: 12),

              // ── Recurrence ────────────────────────────────────────────────
              _RecurrenceCard(
                enabled: _recurEnabled,
                frequency: _recurFrequency,
                interval: _recurInterval,
                days: Set.unmodifiable(_recurDays),
                endMode: _recurEnd,
                endDate: _recurEndDate,
                maxCount: _recurMaxCount,
                isDark: isDark,
                secondary: secondary,
                onToggle: (v) => setState(() { _recurEnabled = v; _hasChanges = true; }),
                onFrequencyChanged: (f) => setState(() { _recurFrequency = f; _hasChanges = true; }),
                onIntervalChanged: (i) => setState(() { _recurInterval = i; _hasChanges = true; }),
                onDayToggled: (d) => setState(() {
                  _recurDays.contains(d) ? _recurDays.remove(d) : _recurDays.add(d);
                  _hasChanges = true;
                }),
                onEndModeChanged: (m) => setState(() { _recurEnd = m; _hasChanges = true; }),
                onEndDateTap: _pickRecurEndDate,
                onMaxCountChanged: (n) => setState(() { _recurMaxCount = n; _hasChanges = true; }),
              ),
              const SizedBox(height: 12),

              // ── Reminders ─────────────────────────────────────────────────
              _RemindersCard(
                reminders: List.unmodifiable(_reminders),
                isDark: isDark,
                secondary: secondary,
                onAdd: _addReminder,
                onRemove: (id) => setState(() {
                  _reminders.removeWhere((r) => r.id == id);
                  _hasChanges = true;
                }),
              ),
              const SizedBox(height: 12),

              // ── Subtasks ──────────────────────────────────────────────────
              _SubtasksCard(
                subtasks: List.unmodifiable(_subtasks),
                expanded: _subtasksExpanded,
                isDark: isDark,
                secondary: secondary,
                onExpand: () => setState(() => _subtasksExpanded = true),
                onAdd: _addSubtask,
                onTitleChanged: (id, title) {
                  final s = _subtasks.firstWhere((s) => s.id == id);
                  s.title = title;
                  _hasChanges = true;
                },
                onRemove: (id) => setState(() {
                  _subtasks.removeWhere((s) => s.id == id);
                  _hasChanges = true;
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Pickers
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _pickDate({required bool isStart}) async {
    final initial = isStart
        ? (_startDate ?? DateTime.now())
        : (_dueDate ?? DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: ColorScheme.fromSeed(
            seedColor: AppColors.accent,
            brightness: Theme.of(ctx).brightness,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        if (isStart) _startDate = picked; else _dueDate = picked;
        _hasChanges = true;
      });
    }
  }

  Future<void> _pickTime({required bool isStart}) async {
    final initial = isStart
        ? (_startTime ?? TimeOfDay.now())
        : (_dueTime ?? TimeOfDay.now());
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: ColorScheme.fromSeed(
            seedColor: AppColors.accent,
            brightness: Theme.of(ctx).brightness,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        if (isStart) _startTime = picked; else _dueTime = picked;
        _hasChanges = true;
      });
    }
  }

  Future<void> _pickDuration() async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _DurationSheet(current: _durationMins),
    );
    if (picked != null) {
      setState(() { _durationMins = picked; _hasChanges = true; });
    }
  }

  Future<void> _pickRecurEndDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _recurEndDate ?? DateTime.now().add(const Duration(days: 30)),
      firstDate: DateTime.now(),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() { _recurEndDate = picked; _hasChanges = true; });
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Tag helpers
  // ─────────────────────────────────────────────────────────────────────────

  void _addTag(String tag) {
    final clean = tag.trim().replaceAll('#', '').toLowerCase();
    if (clean.isEmpty || _tags.contains(clean)) return;
    setState(() { _tags.add(clean); _hasChanges = true; });
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Reminder helpers
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _addReminder() async {
    final mins = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _ReminderSheet(),
    );
    if (mins != null) {
      setState(() {
        _reminders.add(_Reminder(id: _uuid.v4(), offsetMins: mins));
        _hasChanges = true;
      });
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Subtask helpers
  // ─────────────────────────────────────────────────────────────────────────

  void _addSubtask() {
    setState(() {
      _subtasks.add(_SubtaskDraft(id: _uuid.v4(), title: ''));
      _subtasksExpanded = true;
      _hasChanges = true;
    });
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// App bar
// ─────────────────────────────────────────────────────────────────────────────

class _FormAppBar extends StatelessWidget implements PreferredSizeWidget {
  final bool isEditing;
  final bool isSaving;
  final VoidCallback onCancel;
  final VoidCallback onSave;
  final bool isDark;

  const _FormAppBar({
    required this.isEditing,
    required this.isSaving,
    required this.onCancel,
    required this.onSave,
    required this.isDark,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final primary = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    return AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false,
      title: Text(
        isEditing ? 'Edit Task' : 'Add Task',
        style: TextStyle(
          fontFamily: 'Nunito',
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: primary,
        ),
      ),
      centerTitle: true,
      leading: TextButton(
        onPressed: onCancel,
        child: Text(
          'Cancel',
          style: TextStyle(
            fontFamily: 'Nunito',
            fontWeight: FontWeight.w600,
            color: primary.withOpacity(0.6),
            fontSize: 15,
          ),
        ),
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: isSaving
              ? const SizedBox(
                  width: 20, height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2, color: AppColors.accent,
                  ),
                )
              : TextButton(
                  onPressed: onSave,
                  child: const Text(
                    'Save',
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontWeight: FontWeight.w800,
                      color: AppColors.accent,
                      fontSize: 16,
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Title input
// ─────────────────────────────────────────────────────────────────────────────

class _TitleInput extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final Color primary;
  final Color secondary;

  const _TitleInput({
    required this.controller,
    required this.focusNode,
    required this.primary,
    required this.secondary,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      style: TextStyle(
        fontFamily: 'Nunito',
        fontSize: 22,
        fontWeight: FontWeight.w600,
        color: primary,
      ),
      decoration: InputDecoration(
        hintText: 'What needs to be done?',
        hintStyle: TextStyle(
          fontFamily: 'Nunito',
          fontSize: 22,
          fontWeight: FontWeight.w600,
          color: secondary.withOpacity(0.5),
        ),
        border: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
      ),
      maxLines: null,
      textInputAction: TextInputAction.next,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Description input
// ─────────────────────────────────────────────────────────────────────────────

class _DescriptionInput extends StatelessWidget {
  final TextEditingController controller;
  final Color primary;
  final Color secondary;

  const _DescriptionInput({
    required this.controller,
    required this.primary,
    required this.secondary,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      style: TextStyle(
        fontFamily: 'Nunito',
        fontSize: 15,
        color: primary,
        height: 1.5,
      ),
      decoration: InputDecoration(
        hintText: 'Add notes, links or context...',
        hintStyle: TextStyle(
          fontFamily: 'Nunito',
          fontSize: 15,
          color: secondary.withOpacity(0.45),
        ),
        border: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(vertical: 4),
      ),
      maxLines: null,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Status & Priority selector
// ─────────────────────────────────────────────────────────────────────────────

class _StatusPriorityCard extends StatelessWidget {
  final String status;
  final String priority;
  final bool isDark;
  final void Function(String) onStatusChanged;
  final void Function(String) onPriorityChanged;

  const _StatusPriorityCard({
    required this.status,
    required this.priority,
    required this.isDark,
    required this.onStatusChanged,
    required this.onPriorityChanged,
  });

  static const _statuses = [
    ('pending', 'Pending', AppColors.statusPending),
    ('ongoing', 'Ongoing', AppColors.statusOngoing),
    ('done',    'Done',    AppColors.statusDone),
  ];

  static const _priorities = [
    ('low',    'Low',    AppColors.priorityLow),
    ('medium', 'Medium', AppColors.priorityMedium),
    ('high',   'High',   AppColors.priorityHigh),
    ('urgent', 'Urgent', AppColors.priorityUrgent),
  ];

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Status row
          _PillRow(
            options: _statuses.map((s) => (
              id: s.$1,
              label: s.$2,
              color: s.$3,
            )).toList(),
            selected: status,
            onSelected: onStatusChanged,
          ),
          const SizedBox(height: 10),
          // Priority row
          _PillRow(
            options: _priorities.map((p) => (
              id: p.$1,
              label: p.$2,
              color: p.$3,
            )).toList(),
            selected: priority,
            onSelected: onPriorityChanged,
          ),
        ],
      ),
    );
  }
}

class _PillRow extends StatelessWidget {
  final List<({String id, String label, Color color})> options;
  final String selected;
  final void Function(String) onSelected;

  const _PillRow({
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: options.expand((opt) {
        final isActive = opt.id == selected;
        return [
          Expanded(
            child: GestureDetector(
              onTap: () => onSelected(opt.id),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: isActive ? opt.color.withOpacity(0.20) : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isActive ? opt.color.withOpacity(0.6) : opt.color.withOpacity(0.25),
                    width: 1.5,
                  ),
                ),
                child: Text(
                  opt.label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isActive ? opt.color : opt.color.withOpacity(0.6),
                  ),
                ),
              ),
            ),
          ),
          if (opt != options.last) const SizedBox(width: 6),
        ];
      }).toList(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Date & Time card
// ─────────────────────────────────────────────────────────────────────────────

class _DateTimeCard extends StatelessWidget {
  final DateTime? startDate;
  final TimeOfDay? startTime;
  final DateTime? dueDate;
  final TimeOfDay? dueTime;
  final int? durationMins;
  final bool isDark;
  final Color secondary;
  final VoidCallback onStartDateTap;
  final VoidCallback onStartTimeTap;
  final VoidCallback onDueDateTap;
  final VoidCallback onDueTimeTap;
  final VoidCallback onDurationTap;
  final VoidCallback onClearStart;
  final VoidCallback onClearDue;

  const _DateTimeCard({
    required this.startDate,
    required this.startTime,
    required this.dueDate,
    required this.dueTime,
    required this.durationMins,
    required this.isDark,
    required this.secondary,
    required this.onStartDateTap,
    required this.onStartTimeTap,
    required this.onDueDateTap,
    required this.onDueTimeTap,
    required this.onDurationTap,
    required this.onClearStart,
    required this.onClearDue,
  });

  @override
  Widget build(BuildContext context) {
    final divider = Divider(
      color: secondary.withOpacity(0.15),
      height: 16,
      thickness: 1,
    );

    return GlassCard(
      child: Column(
        children: [
          _DateTimeRow(
            label: 'Start',
            date: startDate,
            time: startTime,
            onDateTap: onStartDateTap,
            onTimeTap: onStartTimeTap,
            onClear: startDate != null ? onClearStart : null,
            secondary: secondary,
          ),
          divider,
          _DateTimeRow(
            label: 'Due',
            date: dueDate,
            time: dueTime,
            onDateTap: onDueDateTap,
            onTimeTap: onDueTimeTap,
            onClear: dueDate != null ? onClearDue : null,
            secondary: secondary,
          ),
          divider,
          _DurationRow(
            durationMins: durationMins,
            onTap: onDurationTap,
            secondary: secondary,
          ),
        ],
      ),
    );
  }
}

class _DateTimeRow extends StatelessWidget {
  final String label;
  final DateTime? date;
  final TimeOfDay? time;
  final VoidCallback onDateTap;
  final VoidCallback onTimeTap;
  final VoidCallback? onClear;
  final Color secondary;

  const _DateTimeRow({
    required this.label,
    required this.date,
    required this.time,
    required this.onDateTap,
    required this.onTimeTap,
    required this.secondary,
    this.onClear,
  });

  static String _formatDate(DateTime dt) {
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  static String _formatTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2,'0')}:${t.minute.toString().padLeft(2,'0')}';

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 52,
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: secondary,
            ),
          ),
        ),
        _Chip(
          label: date != null ? _formatDate(date!) : 'Date',
          isSet: date != null,
          onTap: onDateTap,
          secondary: secondary,
        ),
        const SizedBox(width: 6),
        _Chip(
          label: time != null ? _formatTime(time!) : 'Time',
          isSet: time != null,
          onTap: onTimeTap,
          secondary: secondary,
        ),
        if (onClear != null) ...[
          const Spacer(),
          GestureDetector(
            onTap: onClear,
            child: Icon(Icons.close_rounded, size: 16, color: secondary.withOpacity(0.5)),
          ),
        ],
      ],
    );
  }
}

class _DurationRow extends StatelessWidget {
  final int? durationMins;
  final VoidCallback onTap;
  final Color secondary;

  const _DurationRow({
    required this.durationMins,
    required this.onTap,
    required this.secondary,
  });

  static String _label(int mins) {
    if (mins < 60) return '${mins}m';
    final h = mins ~/ 60; final m = mins % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}m';
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 52,
          child: Text(
            'Duration',
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: secondary,
            ),
          ),
        ),
        _Chip(
          label: durationMins != null ? _label(durationMins!) : 'Estimate',
          isSet: durationMins != null,
          onTap: onTap,
          secondary: secondary,
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final bool isSet;
  final VoidCallback onTap;
  final Color secondary;

  const _Chip({
    required this.label,
    required this.isSet,
    required this.onTap,
    required this.secondary,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSet
              ? AppColors.accent.withOpacity(0.12)
              : secondary.withOpacity(0.08),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: isSet
                ? AppColors.accent.withOpacity(0.4)
                : secondary.withOpacity(0.2),
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: isSet ? AppColors.accent : secondary,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Category & Tags card
// ─────────────────────────────────────────────────────────────────────────────

class _CategoryTagsCard extends ConsumerWidget {
  final String? categoryId;
  final List<String> tags;
  final bool isDark;
  final Color secondary;
  final void Function(String?) onCategorySelected;
  final void Function(String) onTagAdded;
  final void Function(String) onTagRemoved;

  const _CategoryTagsCard({
    required this.categoryId,
    required this.tags,
    required this.isDark,
    required this.secondary,
    required this.onCategorySelected,
    required this.onTagAdded,
    required this.onTagRemoved,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoriesAsync = ref.watch(categoriesProvider);
    final categories = categoriesAsync.value ?? [];
    final dividerColor = secondary.withOpacity(0.15);

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Category row
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ...categories.map((cat) {
                  final isSelected = cat.id == categoryId;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: GestureDetector(
                      onTap: () => onCategorySelected(
                        isSelected ? null : cat.id,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? cat.flutterColor.withOpacity(0.2)
                              : cat.flutterColor.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: isSelected
                                ? cat.flutterColor.withOpacity(0.7)
                                : cat.flutterColor.withOpacity(0.3),
                            width: 1.5,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7, height: 7,
                              decoration: BoxDecoration(
                                color: cat.flutterColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              cat.name,
                              style: TextStyle(
                                fontFamily: 'Nunito',
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: cat.flutterColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
                // + New category
                GestureDetector(
                  onTap: () => _showNewCategorySheet(context, ref),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: secondary.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                          color: secondary.withOpacity(0.2), width: 1),
                    ),
                    child: Text(
                      '+ New',
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: secondary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(color: dividerColor, height: 16, thickness: 1),
          // Tags row
          _TagsRow(
            tags: tags,
            secondary: secondary,
            onTagAdded: onTagAdded,
            onTagRemoved: onTagRemoved,
          ),
        ],
      ),
    );
  }

  void _showNewCategorySheet(BuildContext ctx, WidgetRef ref) {
    showModalBottomSheet(
      context: ctx,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _NewCategorySheet(
        onCreated: (name, colour, icon) async {
          final userId = ref.read(currentUserIdProvider) ?? 'guest';
          final cat = await ref
              .read(categoryNotifierProvider.notifier)
              .createCategory(
                userId: userId, name: name, colour: colour, icon: icon);
          onCategorySelected(cat.id);
        },
      ),
    );
  }
}

class _TagsRow extends StatefulWidget {
  final List<String> tags;
  final Color secondary;
  final void Function(String) onTagAdded;
  final void Function(String) onTagRemoved;

  const _TagsRow({
    required this.tags,
    required this.secondary,
    required this.onTagAdded,
    required this.onTagRemoved,
  });

  @override
  State<_TagsRow> createState() => _TagsRowState();
}

class _TagsRowState extends State<_TagsRow> {
  final _ctrl = TextEditingController();
  bool _editing = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ...widget.tags.map((tag) => _TagPill(
              tag: tag,
              secondary: widget.secondary,
              onRemove: () => widget.onTagRemoved(tag),
            )),
        if (_editing)
          SizedBox(
            width: 100,
            child: TextField(
              controller: _ctrl,
              autofocus: true,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 12,
                color: widget.secondary,
              ),
              decoration: InputDecoration(
                hintText: 'tag name',
                hintStyle: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 12,
                    color: widget.secondary.withOpacity(0.4)),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8, vertical: 5),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide(
                      color: widget.secondary.withOpacity(0.3)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: const BorderSide(color: AppColors.accent),
                ),
              ),
              onSubmitted: (v) {
                widget.onTagAdded(v);
                _ctrl.clear();
                setState(() => _editing = false);
              },
            ),
          )
        else
          GestureDetector(
            onTap: () => setState(() => _editing = true),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: widget.secondary.withOpacity(0.06),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                    color: widget.secondary.withOpacity(0.2), width: 1),
              ),
              child: Text(
                '+ add tag',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: widget.secondary,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _TagPill extends StatelessWidget {
  final String tag;
  final Color secondary;
  final VoidCallback onRemove;

  const _TagPill({
    required this.tag,
    required this.secondary,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(left: 8, right: 4, top: 4, bottom: 4),
      decoration: BoxDecoration(
        color: secondary.withOpacity(0.06),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: secondary.withOpacity(0.25), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '#$tag',
            style: TextStyle(
              fontFamily: 'Nunito', fontSize: 11,
              fontWeight: FontWeight.w600, color: secondary,
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onRemove,
            child: Icon(Icons.close_rounded, size: 13, color: secondary.withOpacity(0.5)),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Recurrence card
// ─────────────────────────────────────────────────────────────────────────────

class _RecurrenceCard extends StatelessWidget {
  final bool enabled;
  final String frequency;
  final int interval;
  final Set<String> days;
  final String endMode;
  final DateTime? endDate;
  final int maxCount;
  final bool isDark;
  final Color secondary;
  final void Function(bool) onToggle;
  final void Function(String) onFrequencyChanged;
  final void Function(int) onIntervalChanged;
  final void Function(String) onDayToggled;
  final void Function(String) onEndModeChanged;
  final VoidCallback onEndDateTap;
  final void Function(int) onMaxCountChanged;

  const _RecurrenceCard({
    required this.enabled,
    required this.frequency,
    required this.interval,
    required this.days,
    required this.endMode,
    required this.endDate,
    required this.maxCount,
    required this.isDark,
    required this.secondary,
    required this.onToggle,
    required this.onFrequencyChanged,
    required this.onIntervalChanged,
    required this.onDayToggled,
    required this.onEndModeChanged,
    required this.onEndDateTap,
    required this.onMaxCountChanged,
  });

  static const _freqs = [('daily','Daily'),('weekly','Weekly'),('monthly','Monthly')];
  static const _weekDays = ['mon','tue','wed','thu','fri','sat','sun'];
  static const _weekDayLabels = ['M','T','W','T','F','S','S'];

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Toggle row
          Row(
            children: [
              Icon(Icons.repeat_rounded, size: 16, color: secondary),
              const SizedBox(width: 10),
              Text(
                'Repeat',
                style: TextStyle(
                  fontFamily: 'Nunito', fontSize: 14,
                  fontWeight: FontWeight.w600, color: secondary,
                ),
              ),
              const Spacer(),
              Switch.adaptive(
                value: enabled,
                onChanged: onToggle,
                activeColor: AppColors.accent,
              ),
            ],
          ),

          // Expanded options
          if (enabled) ...[
            const SizedBox(height: 12),

            // Frequency segment
            Row(
              children: _freqs.map((f) {
                final isActive = f.$1 == frequency;
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: f.$1 != _freqs.last.$1 ? 6 : 0,
                    ),
                    child: GestureDetector(
                      onTap: () => onFrequencyChanged(f.$1),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        decoration: BoxDecoration(
                          color: isActive
                              ? AppColors.accent.withOpacity(0.15)
                              : secondary.withOpacity(0.06),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isActive
                                ? AppColors.accent.withOpacity(0.5)
                                : secondary.withOpacity(0.15),
                          ),
                        ),
                        child: Text(
                          f.$2,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isActive ? AppColors.accent : secondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),

            // Interval row
            Row(
              children: [
                Text(
                  'Every',
                  style: TextStyle(fontFamily: 'Nunito', fontSize: 13, color: secondary),
                ),
                const SizedBox(width: 10),
                _IntervalStepper(
                  value: interval,
                  onChanged: onIntervalChanged,
                  secondary: secondary,
                ),
                const SizedBox(width: 10),
                Text(
                  frequency == 'daily' ? 'days'
                      : frequency == 'weekly' ? 'weeks'
                      : 'months',
                  style: TextStyle(fontFamily: 'Nunito', fontSize: 13, color: secondary),
                ),
              ],
            ),

            // Weekly day picker
            if (frequency == 'weekly') ...[
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(7, (i) {
                  final day = _weekDays[i];
                  final isActive = days.contains(day);
                  return GestureDetector(
                    onTap: () => onDayToggled(day),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 36, height: 36,
                      decoration: BoxDecoration(
                        color: isActive
                            ? AppColors.accent.withOpacity(0.2)
                            : secondary.withOpacity(0.06),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isActive
                              ? AppColors.accent.withOpacity(0.6)
                              : secondary.withOpacity(0.2),
                        ),
                      ),
                      child: Center(
                        child: Text(
                          _weekDayLabels[i],
                          style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isActive ? AppColors.accent : secondary,
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],

            const SizedBox(height: 10),

            // End condition
            Row(
              children: [
                Text(
                  'Ends',
                  style: TextStyle(fontFamily: 'Nunito', fontSize: 13, color: secondary),
                ),
                const SizedBox(width: 10),
                ...[('never','Never'),('date','On date'),('count','After N times')]
                    .map((e) => Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: GestureDetector(
                    onTap: () => onEndModeChanged(e.$1),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: endMode == e.$1
                            ? AppColors.accent.withOpacity(0.15)
                            : secondary.withOpacity(0.06),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: endMode == e.$1
                              ? AppColors.accent.withOpacity(0.5)
                              : secondary.withOpacity(0.2),
                        ),
                      ),
                      child: Text(
                        e.$2,
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: endMode == e.$1 ? AppColors.accent : secondary,
                        ),
                      ),
                    ),
                  ),
                )),
              ],
            ),

            if (endMode == 'date') ...[
              const SizedBox(height: 8),
              GestureDetector(
                onTap: onEndDateTap,
                child: _Chip(
                  label: endDate != null
                      ? '${endDate!.day}/${endDate!.month}/${endDate!.year}'
                      : 'Pick date',
                  isSet: endDate != null,
                  onTap: onEndDateTap,
                  secondary: secondary,
                ),
              ),
            ],
            if (endMode == 'count') ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    'After',
                    style: TextStyle(fontFamily: 'Nunito', fontSize: 13, color: secondary),
                  ),
                  const SizedBox(width: 10),
                  _IntervalStepper(
                    value: maxCount,
                    onChanged: onMaxCountChanged,
                    secondary: secondary,
                    min: 1,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'occurrences',
                    style: TextStyle(fontFamily: 'Nunito', fontSize: 13, color: secondary),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _IntervalStepper extends StatelessWidget {
  final int value;
  final void Function(int) onChanged;
  final Color secondary;
  final int min;

  const _IntervalStepper({
    required this.value,
    required this.onChanged,
    required this.secondary,
    this.min = 1,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: secondary.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: secondary.withOpacity(0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: value > min ? () => onChanged(value - 1) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Icon(Icons.remove_rounded, size: 14, color: secondary),
            ),
          ),
          Text(
            '$value',
            style: TextStyle(
              fontFamily: 'Nunito', fontSize: 14,
              fontWeight: FontWeight.w700, color: secondary,
            ),
          ),
          GestureDetector(
            onTap: () => onChanged(value + 1),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Icon(Icons.add_rounded, size: 14, color: secondary),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Reminders card
// ─────────────────────────────────────────────────────────────────────────────

class _RemindersCard extends StatelessWidget {
  final List<_Reminder> reminders;
  final bool isDark;
  final Color secondary;
  final VoidCallback onAdd;
  final void Function(String) onRemove;

  const _RemindersCard({
    required this.reminders,
    required this.isDark,
    required this.secondary,
    required this.onAdd,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.notifications_outlined, size: 16, color: secondary),
              const SizedBox(width: 8),
              Text(
                'Reminders',
                style: TextStyle(
                  fontFamily: 'Nunito', fontSize: 14,
                  fontWeight: FontWeight.w600, color: secondary,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: onAdd,
                child: const Text(
                  '+ Add',
                  style: TextStyle(
                    fontFamily: 'Nunito', fontSize: 13,
                    fontWeight: FontWeight.w700, color: AppColors.accent,
                  ),
                ),
              ),
            ],
          ),
          if (reminders.isNotEmpty) ...[
            const SizedBox(height: 8),
            ...reminders.map((r) => Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppColors.accent.withOpacity(0.10),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.accent.withOpacity(0.3)),
                    ),
                    child: Text(
                      r.label,
                      style: const TextStyle(
                        fontFamily: 'Nunito', fontSize: 12,
                        fontWeight: FontWeight.w600, color: AppColors.accent,
                      ),
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => onRemove(r.id),
                    child: Icon(Icons.close_rounded,
                        size: 16, color: secondary.withOpacity(0.5)),
                  ),
                ],
              ),
            )),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Subtasks card
// ─────────────────────────────────────────────────────────────────────────────

class _SubtasksCard extends StatelessWidget {
  final List<_SubtaskDraft> subtasks;
  final bool expanded;
  final bool isDark;
  final Color secondary;
  final VoidCallback onExpand;
  final VoidCallback onAdd;
  final void Function(String id, String title) onTitleChanged;
  final void Function(String id) onRemove;

  const _SubtasksCard({
    required this.subtasks,
    required this.expanded,
    required this.isDark,
    required this.secondary,
    required this.onExpand,
    required this.onAdd,
    required this.onTitleChanged,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!expanded && subtasks.isEmpty)
            GestureDetector(
              onTap: () { onExpand(); onAdd(); },
              child: Row(
                children: [
                  Icon(Icons.add_rounded, size: 16, color: secondary),
                  const SizedBox(width: 8),
                  Text(
                    '+ Add sub-tasks',
                    style: TextStyle(
                      fontFamily: 'Nunito', fontSize: 14,
                      fontWeight: FontWeight.w600, color: secondary,
                    ),
                  ),
                ],
              ),
            )
          else ...[
            Row(
              children: [
                Icon(Icons.checklist_rounded, size: 16, color: secondary),
                const SizedBox(width: 8),
                Text(
                  'Sub-tasks',
                  style: TextStyle(
                    fontFamily: 'Nunito', fontSize: 14,
                    fontWeight: FontWeight.w600, color: secondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...subtasks.map((s) => _SubtaskDraftRow(
                  draft: s,
                  secondary: secondary,
                  onTitleChanged: (t) => onTitleChanged(s.id, t),
                  onRemove: () => onRemove(s.id),
                )),
            const SizedBox(height: 4),
            GestureDetector(
              onTap: onAdd,
              child: Text(
                '+ Add another',
                style: const TextStyle(
                  fontFamily: 'Nunito', fontSize: 13,
                  fontWeight: FontWeight.w600, color: AppColors.accent,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SubtaskDraftRow extends StatelessWidget {
  final _SubtaskDraft draft;
  final Color secondary;
  final void Function(String) onTitleChanged;
  final VoidCallback onRemove;

  const _SubtaskDraftRow({
    required this.draft,
    required this.secondary,
    required this.onTitleChanged,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(Icons.drag_handle_rounded, size: 16, color: secondary.withOpacity(0.3)),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: TextEditingController(text: draft.title),
              onChanged: onTitleChanged,
              autofocus: draft.title.isEmpty,
              style: TextStyle(
                fontFamily: 'Nunito', fontSize: 14, color: secondary,
              ),
              decoration: InputDecoration(
                hintText: 'Subtask title',
                hintStyle: TextStyle(
                  fontFamily: 'Nunito', fontSize: 14,
                  color: secondary.withOpacity(0.35),
                ),
                isDense: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          GestureDetector(
            onTap: onRemove,
            child: Icon(Icons.close_rounded, size: 16, color: secondary.withOpacity(0.4)),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Bottom sheet — Duration picker
// ─────────────────────────────────────────────────────────────────────────────

class _DurationSheet extends StatelessWidget {
  final int? current;
  const _DurationSheet({this.current});

  static const _options = [
    (15, '15 min'), (30, '30 min'), (45, '45 min'),
    (60, '1 hour'), (90, '1h 30m'), (120, '2 hours'),
    (180, '3 hours'), (240, '4 hours'),
  ];

  @override
  Widget build(BuildContext context) {
    return _BottomSheet(
      title: 'Duration',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: _options.map((o) {
          final isSelected = current == o.$1;
          return GestureDetector(
            onTap: () => Navigator.pop(context, o.$1),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: isSelected
                    ? AppColors.accent.withOpacity(0.15)
                    : Colors.white.withOpacity(0.06),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isSelected
                      ? AppColors.accent.withOpacity(0.5)
                      : Colors.white.withOpacity(0.15),
                ),
              ),
              child: Text(
                o.$2,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: isSelected ? AppColors.accent : Colors.white70,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Bottom sheet — Reminder picker
// ─────────────────────────────────────────────────────────────────────────────

class _ReminderSheet extends StatelessWidget {
  const _ReminderSheet();

  @override
  Widget build(BuildContext context) {
    return _BottomSheet(
      title: 'Remind me',
      child: Column(
        children: [15, 30, 60, 120, 1440].map((mins) {
          final label = switch (mins) {
            15    => '15 minutes before',
            30    => '30 minutes before',
            60    => '1 hour before',
            120   => '2 hours before',
            1440  => '1 day before',
            _     => '$mins minutes before',
          };
          return ListTile(
            title: Text(
              label,
              style: const TextStyle(
                fontFamily: 'Nunito',
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            onTap: () => Navigator.pop(context, mins),
            contentPadding: EdgeInsets.zero,
          );
        }).toList(),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Bottom sheet — New category
// ─────────────────────────────────────────────────────────────────────────────

class _NewCategorySheet extends StatefulWidget {
  final void Function(String name, String colour, String icon) onCreated;
  const _NewCategorySheet({required this.onCreated});

  @override
  State<_NewCategorySheet> createState() => _NewCategorySheetState();
}

class _NewCategorySheetState extends State<_NewCategorySheet> {
  final _ctrl = TextEditingController();
  String _colour = '#7C4DFF';
  CategoryArtKind _icon = CategoryArtKind.checklist;

  static const _colours = [
    '#7C4DFF','#EF5350','#FF7043','#FFA726',
    '#66BB6A','#42A5F5','#AB47BC','#26C6DA',
  ];

  @override
  Widget build(BuildContext context) {
    return _BottomSheet(
      title: 'New Category',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _ctrl,
            autofocus: true,
            style: const TextStyle(
              fontFamily: 'Nunito', color: Colors.white, fontSize: 16,
            ),
            decoration: InputDecoration(
              hintText: 'Category name',
              hintStyle: TextStyle(
                fontFamily: 'Nunito', color: Colors.white54, fontSize: 16,
              ),
              filled: true,
              fillColor: Colors.white.withOpacity(0.08),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: _colours.map((c) {
              final hex = c.replaceAll('#', '');
              final color = Color(int.parse('FF$hex', radix: 16));
              return GestureDetector(
                onTap: () => setState(() => _colour = c),
                child: Container(
                  width: 36, height: 36,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _colour == c ? Colors.white : Colors.transparent,
                      width: 2.5,
                    ),
                  ),
                  child: _colour == c
                      ? const Icon(Icons.check_rounded, color: Colors.white, size: 18)
                      : null,
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          const Text(
            'Icon',
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Colors.white60,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: CategoryArtKind.values.map((kind) {
              final hex = _colour.replaceAll('#', '');
              final color = Color(int.parse('FF$hex', radix: 16));
              return Semantics(
                button: true,
                selected: _icon == kind,
                label: '${kind.name} icon',
                child: GestureDetector(
                  onTap: () => setState(() => _icon = kind),
                  child: Container(
                    width: 48, height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _icon == kind
                            ? AppColors.accent
                            : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                    // The sheet is dark in both themes.
                    child: CategoryArt(
                      kind: kind,
                      color: color,
                      ink: Colors.white,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () {
              final name = _ctrl.text.trim();
              if (name.isEmpty) return;
              Navigator.pop(context);
              widget.onCreated(name, _colour, _icon.name);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Create',
              style: TextStyle(fontFamily: 'Nunito', fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Shared bottom sheet shell
// ─────────────────────────────────────────────────────────────────────────────

class _BottomSheet extends StatelessWidget {
  final String title;
  final Widget child;

  const _BottomSheet({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.of(context).padding.bottom;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomPad),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.55),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(
              top: BorderSide(
                color: Colors.white.withOpacity(0.12), width: 1.5,
              ),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36, height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: const TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 16),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Discard changes dialog
// ─────────────────────────────────────────────────────────────────────────────

class _DiscardDialog extends StatelessWidget {
  const _DiscardDialog();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        'Discard changes?',
        style: TextStyle(fontFamily: 'Nunito', fontWeight: FontWeight.w700),
      ),
      content: const Text(
        'Your changes will not be saved.',
        style: TextStyle(fontFamily: 'Nunito'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Keep editing',
              style: TextStyle(fontFamily: 'Nunito')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          style: TextButton.styleFrom(
              foregroundColor: AppColors.statusOverdue),
          child: const Text('Discard',
              style: TextStyle(fontFamily: 'Nunito', fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}