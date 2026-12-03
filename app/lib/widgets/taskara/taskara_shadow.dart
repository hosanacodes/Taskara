import 'dart:math' as math;

import 'package:flutter/painting.dart';

// Shadow.convertRadiusToSigma in dart:ui: sigma = radius * scale + offset.
const double _sigmaScale = 0.57735;
const double _sigmaOffset = 0.5;

/// Converts a CSS `box-shadow: x y blur color` to a [BoxShadow].
///
/// CSS blurs with a Gaussian sigma of half the [blur] value. [BoxShadow]
/// derives its sigma from `blurRadius` instead, so passing the CSS number
/// straight in draws a softer shadow. This picks the radius whose sigma is
/// `blur / 2`. A CSS blur of 1 or less becomes a hard shadow.
BoxShadow taskaraShadow({
  required double x,
  required double y,
  required double blur,
  required Color color,
}) {
  return BoxShadow(
    color: color,
    offset: Offset(x, y),
    blurRadius: math.max(0, (blur / 2 - _sigmaOffset) / _sigmaScale),
  );
}
