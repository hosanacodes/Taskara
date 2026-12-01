import 'package:flutter/material.dart';

import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_tokens.dart';
import 'taskara_shadow.dart';

/// Rounded-square icon button in a screen header.
class HeaderIconButton extends StatelessWidget {
  const HeaderIconButton({super.key, required this.icon, required this.onTap});

  final Widget icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return _SurfaceButton(
      size: TaskaraMetrics.headerIconButtonSize,
      radius: TaskaraMetrics.radiusHeaderIconButton,
      shadows: [
        for (final shadow in tokens.tileShadow)
          taskaraShadow(
            x: shadow.offset.dx,
            y: shadow.offset.dy,
            blur: shadow.blurRadius, // tokens hold the CSS blur value
            color: shadow.color,
          ),
      ],
      icon: icon,
      onTap: onTap,
    );
  }
}

/// Round arrow button in the title row of a section card.
class CardArrowButton extends StatelessWidget {
  const CardArrowButton({super.key, required this.icon, required this.onTap});

  final Widget icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _SurfaceButton(
      size: TaskaraMetrics.cardArrowButtonSize,
      radius: TaskaraMetrics.radiusCardArrowButton,
      icon: icon,
      onTap: onTap,
    );
  }
}

/// `btn` fill with a `btnline` border. The icon inherits `ink` from
/// [IconTheme].
class _SurfaceButton extends StatelessWidget {
  const _SurfaceButton({
    required this.size,
    required this.radius,
    required this.icon,
    required this.onTap,
    this.shadows = const [],
  });

  final double size;
  final double radius;
  final List<BoxShadow> shadows;
  final Widget icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final borderRadius = BorderRadius.circular(radius);

    return Semantics(
      button: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: tokens.btn,
          borderRadius: borderRadius,
          border: Border.all(
            color: tokens.btnline,
            width: TaskaraMetrics.buttonBorderWidth,
          ),
          boxShadow: shadows,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: borderRadius,
            child: Center(
              child: IconTheme.merge(
                data: IconThemeData(color: tokens.ink),
                child: icon,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
