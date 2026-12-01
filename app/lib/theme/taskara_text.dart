import 'package:flutter/painting.dart';

/// Redesign type styles (Figtree, tabular figures).
///
/// No colours here: apply them at the call site from `TaskaraTokens`.
abstract class TaskaraText {
  static const String fontFamily = 'Figtree';

  static const List<FontFeature> _figures = [FontFeature.tabularFigures()];

  static const TextStyle greeting = TextStyle(
    fontFamily: fontFamily,
    fontSize: 22,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.22, // -0.01em
    height: 1.2,
    fontFeatures: _figures,
  );

  static const TextStyle greetingDate = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w500,
    fontFeatures: _figures,
  );

  /// Title on the welcome (login) screen.
  static const TextStyle authTitleWelcome = TextStyle(
    fontFamily: fontFamily,
    fontSize: 30,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.6, // -0.02em
    height: 1.15,
    fontFeatures: _figures,
  );

  /// Title on email sign-in and create account.
  static const TextStyle authTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 28,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.56, // -0.02em
    height: 1.15,
    fontFeatures: _figures,
  );

  static const TextStyle splashWordmark = TextStyle(
    fontFamily: fontFamily,
    fontSize: 38,
    fontWeight: FontWeight.w800,
    letterSpacing: -1.14, // -0.03em
    height: 1,
    fontFeatures: _figures,
  );

  static const TextStyle emptyStateTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 21,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.21, // -0.01em
    fontFeatures: _figures,
  );

  static const TextStyle sectionTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 19,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.19, // -0.01em
    fontFeatures: _figures,
  );

  static const TextStyle heroCardTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 18,
    fontWeight: FontWeight.w700,
    fontFeatures: _figures,
  );

  /// Row titles and buttons.
  static const TextStyle rowTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w700,
    fontFeatures: _figures,
  );

  /// Body text and inputs.
  static const TextStyle body = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w500,
    fontFeatures: _figures,
  );

  /// Hero subtitles and row meta lines.
  static const TextStyle meta = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    fontFeatures: _figures,
  );

  static const TextStyle fieldLabel = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w700,
    fontFeatures: _figures,
  );

  static const TextStyle navLabelActive = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w700,
    fontFeatures: _figures,
  );

  static const TextStyle navLabelInactive = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    fontFeatures: _figures,
  );
}
