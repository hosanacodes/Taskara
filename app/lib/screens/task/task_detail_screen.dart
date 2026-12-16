// lib/screens/task/task_detail_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:taskara/models/task.dart';
import 'package:taskara/models/recurrence_rule.dart';
import 'package:taskara/providers/task_providers.dart';
import 'package:taskara/theme/taskara_metrics.dart';
import 'package:taskara/theme/taskara_text.dart';
import 'package:taskara/theme/taskara_tokens.dart';
import 'package:taskara/screens/task/task_detail_sheet.dart';
import 'package:taskara/screens/task/task_form_sheet.dart';
import 'package:taskara/widgets/taskara/sheet/sheet_pieces.dart';
import 'package:taskara/widgets/taskara/sheet/taskara_sheet.dart';

/// Opens a task's detail sheet:
///   TaskDetailScreen.show(context, task.id);
abstract final class TaskDetailScreen {
  static Future<void> show(BuildContext context, String taskId) {
    return TaskDetailSheet.show(context, taskId);
  }
}

/// Closes the task sheet [context] is in and edits the task in the form sheet.
/// Once that is saved or closed, the task's sheet opens again, unless the task
/// no longer exists.
Future<void> openTaskEditFromSheet(BuildContext context, String taskId) async {
  // The sheet's own context goes with it; the navigator's stays.
  final navigator = Navigator.of(context, rootNavigator: true);
  final root = navigator.context;
  navigator.pop();
  await showTaskEditSheet(root, taskId);
  if (!root.mounted) return;
  final task = await readTaskNow(root, taskId);
  if (task == null || !root.mounted) return;
  await TaskDetailSheet.show(root, taskId);
}

/// Asks whether to delete [task], which may be an event, and for an open
/// repeating one whether its later ones go too. On yes it closes the
/// confirmation and the task view [context] is in, then deletes.
void showTaskDeleteSheet(BuildContext context, WidgetRef ref, Task task) {
  // Only an open task of a running series has later tasks to ask about, and an
  // event that is over goes alone.
  final rule = task.recurrence;
  final repeats = task.isRecurring &&
          !task.isDone &&
          !task.hasEnded(DateTime.now()) &&
          rule != null
      ? _repeatPhrase(rule)
      : null;

  showTaskaraSheet<void>(
    context,
    builder: (_) => _DeleteSheet(
      noun: task.isEvent ? 'event' : 'task',
      repeats: repeats,
      onConfirm: (thisOnly) async {
        final tasks = ref.read(taskNotifierProvider.notifier);
        Navigator.pop(context);  // close delete confirmation
        Navigator.pop(context);  // close task detail sheet
        await (thisOnly
            ? tasks.deleteTaskOnly(task.id)
            : repeats != null && task.isEvent
                ? tasks.deleteEventAndFuture(task.id)
                : tasks.deleteTask(task.id));
      },
    ),
  );
}

/// How often [rule] repeats, as in "every week" or "every 3 days".
String _repeatPhrase(RecurrenceRule rule) {
  final unit = switch (rule.frequency) {
    'daily' => 'day',
    'weekly' => 'week',
    _ => 'month',
  };
  return rule.interval <= 1 ? 'every $unit' : 'every ${rule.interval} ${unit}s';
}

// ─────────────────────────────────────────────────────────────────────────────
// Delete confirmation bottom sheet
// ─────────────────────────────────────────────────────────────────────────────

class _DeleteSheet extends StatefulWidget {
  const _DeleteSheet({
    required this.noun,
    required this.repeats,
    required this.onConfirm,
  });

  /// What is deleted: "task" or "event".
  final String noun;

  /// How often the task repeats, such as "every week", when the sheet asks
  /// which tasks to delete. Null for a plain confirmation.
  final String? repeats;

  /// Given true to delete this task alone and keep its series going.
  final ValueChanged<bool> onConfirm;

  @override
  State<_DeleteSheet> createState() => _DeleteSheetState();
}

class _DeleteSheetState extends State<_DeleteSheet> {
  late final String _noun = widget.noun;

  late final List<SheetChoice> _choices = [
    (title: 'This $_noun only', line: 'The next one still appears on its day'),
    (title: 'This and all future ${_noun}s', line: 'Stops the repeat'),
  ];

  /// The place in [_choices] of the chosen one.
  int _chosen = 0;

  @override
  Widget build(BuildContext context) {
    final repeats = widget.repeats;
    return repeats == null ? _plain(context) : _choice(context, repeats);
  }

  Widget _plain(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return TaskaraSheet.short(
      child: Padding(
        padding: TaskaraMetrics.deleteSheetPadding +
            EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _title(TaskaraText.sheetTitle.copyWith(color: tokens.ink)),
            const SizedBox(height: TaskaraMetrics.deleteSheetBodyTop),
            Text(
              'This cannot be undone.',
              style: TaskaraText.sheetBody.copyWith(color: tokens.mut),
            ),
            const SizedBox(height: TaskaraMetrics.deleteSheetActionsTop),
            _keep(context),
            const SizedBox(height: TaskaraMetrics.deleteSheetActionGap),
            _delete(
              TaskaraText.sheetTextAction.copyWith(color: tokens.red),
              () => widget.onConfirm(false),
            ),
          ],
        ),
      ),
    );
  }

  Widget _choice(BuildContext context, String repeats) {
    final theme = Theme.of(context);
    final tokens = theme.extension<TaskaraTokens>()!;
    const inset = EdgeInsets.symmetric(horizontal: TaskaraMetrics.detailInset);

    // This sheet's fill is flat, where the usual short sheet's shades.
    return Theme(
      data: theme.copyWith(
        extensions: {
          ...theme.extensions,
          TaskaraTokens: tokens.copyWith(
            sheetFillTop: tokens.sheetChoiceFill,
            sheetFillBottom: tokens.sheetChoiceFill,
          ),
        }.values,
      ),
      child: TaskaraSheet.short(
        child: Padding(
          padding: TaskaraMetrics.deleteChoicePadding +
              EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: inset,
                child: _title(
                  TaskaraText.sheetChoiceHeading.copyWith(color: tokens.ink),
                ),
              ),
              const SizedBox(height: TaskaraMetrics.deleteChoiceBodyTop),
              Padding(
                padding: inset,
                child: Text(
                  'This $_noun repeats $repeats. This cannot be undone.',
                  style: TaskaraText.sheetChoiceBody.copyWith(
                    color: tokens.mut,
                  ),
                ),
              ),
              const SizedBox(height: TaskaraMetrics.deleteChoiceCardTop),
              SheetChoiceCard(
                choices: _choices,
                selected: _chosen,
                onSelect: (index) => setState(() => _chosen = index),
              ),
              const SizedBox(height: TaskaraMetrics.deleteChoiceActionsTop),
              _keep(context),
              _delete(
                TaskaraText.sheetChoiceDelete.copyWith(
                  color: TaskaraAccents.sheetDeleteText,
                ),
                () => widget.onConfirm(_chosen == 0),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _title(TextStyle style) {
    return Semantics(
      header: true,
      child: Text('Delete this $_noun?', style: style),
    );
  }

  Widget _keep(BuildContext context) {
    return SheetActionButton.primary(
      label: 'Keep $_noun',
      onTap: () => Navigator.pop(context),
    );
  }

  Widget _delete(TextStyle style, VoidCallback onTap) {
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(TaskaraMetrics.sheetActionRadius),
        child: SizedBox(
          height: TaskaraMetrics.deleteSheetRowHeight,
          child: Center(child: Text('Delete $_noun', style: style)),
        ),
      ),
    );
  }
}
