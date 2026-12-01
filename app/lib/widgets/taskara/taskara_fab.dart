import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_tokens.dart';
import 'taskara_shadow.dart';

// The plus from the mockup.
const String _plus = '<svg viewBox="0 0 24 24" fill="none" '
    'stroke="currentColor" stroke-width="2.3" stroke-linecap="round">'
    '<path d="M12 5v14M5 12h14"/>'
    '</svg>';

/// The floating add button.
class TaskaraFab extends StatelessWidget {
  const TaskaraFab({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final borderRadius = BorderRadius.circular(TaskaraMetrics.radiusFab);

    return Semantics(
      button: true,
      child: Container(
        width: TaskaraMetrics.fabSize,
        height: TaskaraMetrics.fabSize,
        decoration: BoxDecoration(
          color: tokens.ind,
          borderRadius: borderRadius,
          boxShadow: [
            for (final shadow in TaskaraMetrics.fabShadow)
              taskaraShadow(
                x: shadow.offset.dx,
                y: shadow.offset.dy,
                blur: shadow.blurRadius, // the metrics hold the CSS blur value
                color: shadow.color,
              ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: borderRadius,
            child: Center(
              child: SvgPicture.string(
                _plus,
                width: TaskaraMetrics.fabIconSize,
                height: TaskaraMetrics.fabIconSize,
                // White in both themes.
                theme: const SvgTheme(currentColor: TaskaraAccents.heroText),
                semanticsLabel: 'New task',
              ),
            ),
          ),
        ),
      ),
    );
  }
}
