import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';

import '../../../providers/calendar_providers.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/taskara_metrics.dart';
import '../../../theme/taskara_text.dart';
import '../../../theme/taskara_tokens.dart';
import '../frosted_card.dart';
import '../taskara_shadow.dart';

/// The three calendar views, in the order the switch lists them.
enum CalendarView {
  day('Day'),
  week('Week'),
  month('Month');

  const CalendarView(this.label);

  final String label;
}

/// The Calendar's header: the selected day's month and year, which open the
/// date picker, and the Day / Week / Month switch.
class CalendarHeader extends ConsumerWidget {
  const CalendarHeader({
    super.key,
    required this.view,
    required this.onViewSelected,
  });

  /// The view on screen: its segment is the active one.
  final CalendarView view;

  final ValueChanged<CalendarView> onViewSelected;

  Future<void> _pickDay(BuildContext context, WidgetRef ref) async {
    // Taken now: the header may be gone by the time a day is picked.
    final selected = ref.read(calendarSelectedDayProvider.notifier);
    final picked = await showDatePicker(
      context: context,
      initialDate: ref.read(calendarSelectedDayProvider),
      firstDate: calendarFirstDay,
      lastDate: calendarLastDay,
      builder: (context, child) => Localizations.override(
        context: context,
        delegates: const [_MondayFirstDelegate()],
        child: Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.fromSeed(
              seedColor: AppColors.accent,
              brightness: Theme.of(context).brightness,
            ),
          ),
          child: child!,
        ),
      ),
    );
    if (picked != null) selected.select(picked);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(calendarSelectedDayProvider);

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: TaskaraMetrics.minTextScale,
      maxScaleFactor: TaskaraMetrics.maxTextScale,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: TaskaraMetrics.screenMarginHeader,
        ),
        child: SizedBox(
          height: TaskaraMetrics.calendarHeaderHeight,
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _MonthTitle(
                    day: day,
                    onTap: () => _pickDay(context, ref),
                  ),
                ),
              ),
              const SizedBox(width: TaskaraMetrics.calendarTitleSwitchGap),
              _ViewSwitch(view: view, onViewSelected: onViewSelected),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Month title ─────────────────────────────────────────────────────────────

/// "December 2026" and a chevron: the month in ink, the year muted.
class _MonthTitle extends StatelessWidget {
  const _MonthTitle({required this.day, required this.onTap});

  final DateTime day;
  final VoidCallback onTap;

  static const String _chevron = '<svg viewBox="0 0 24 24" fill="none" '
      'stroke="currentColor" '
      'stroke-width="${TaskaraMetrics.calendarChevronStroke}" '
      'stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M6 9l6 6 6-6"/></svg>';

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final month = DateFormat('MMMM').format(day);

    return Semantics(
      button: true,
      label: '$month ${day.year}, choose a date',
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: TaskaraMetrics.calendarHeaderHeight,
          // A long month at a large font size shrinks rather than push the
          // switch off a narrow screen.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text.rich(
                  TextSpan(
                    text: '$month ',
                    children: [
                      TextSpan(
                        text: '${day.year}',
                        style: TaskaraText.calendarTitleYear.copyWith(
                          color: tokens.mut2,
                        ),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  style: TaskaraText.calendarTitle.copyWith(color: tokens.ink),
                ),
                const SizedBox(width: TaskaraMetrics.calendarTitleChevronGap),
                SvgPicture.string(
                  _chevron,
                  width: TaskaraMetrics.calendarChevronSize,
                  height: TaskaraMetrics.calendarChevronSize,
                  theme: SvgTheme(currentColor: tokens.mut),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── View switch ─────────────────────────────────────────────────────────────

/// The frosted Day / Week / Month switch. Its white pill slides to the segment
/// of the view on screen.
class _ViewSwitch extends StatefulWidget {
  const _ViewSwitch({required this.view, required this.onViewSelected});

  final CalendarView view;
  final ValueChanged<CalendarView> onViewSelected;

  @override
  State<_ViewSwitch> createState() => _ViewSwitchState();
}

class _ViewSwitchState extends State<_ViewSwitch>
    with SingleTickerProviderStateMixin {
  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: TaskaraMetrics.calendarMorphDuration,
    value: 1,
    // Whether it slides at all is decided here.
    animationBehavior: AnimationBehavior.preserve,
  );

  /// On the box the pill is painted in, and on each segment's pill-sized box.
  final GlobalKey _track = GlobalKey();
  final Map<CalendarView, GlobalKey> _segments = {
    for (final view in CalendarView.values) view: GlobalKey(),
  };

  /// Where the pill was when it last set off.
  Rect? _from;

  /// The pill-sized box of [view]'s segment, in the track.
  Rect? _segment(CalendarView view) {
    final box = _segments[view]!.currentContext?.findRenderObject();
    final track = _track.currentContext?.findRenderObject();
    if (box is! RenderBox || track is! RenderBox) return null;
    if (!box.attached || !box.hasSize || !track.attached) return null;
    return box.localToGlobal(Offset.zero, ancestor: track) & box.size;
  }

  /// The pill now, on its way to [view]'s segment or on it.
  Rect? _pill(CalendarView view) {
    final to = _segment(view);
    final from = _from;
    if (to == null || from == null || _slide.value >= 1) return to;
    return Rect.lerp(
      from,
      to,
      TaskaraMetrics.calendarMorphCurve.transform(_slide.value),
    );
  }

  @override
  void didUpdateWidget(_ViewSwitch old) {
    super.didUpdateWidget(old);
    if (old.view == widget.view) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _from = null;
      _slide.value = 1;
    } else {
      // From wherever it is, so a tap in mid-slide does not make it jump.
      _from = _pill(old.view);
      _slide.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return Stack(
      children: [
        // Behind the segments rather than round them: the card clips what is
        // in it, and the pill's shadow reaches past its edge.
        const Positioned.fill(
          child: FrostedCard(
            radius: TaskaraMetrics.calendarSwitchRadius,
            blurSigma: TaskaraMetrics.calendarSwitchBlurSigma,
            child: SizedBox.expand(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal:
                TaskaraFrost.borderWidth + TaskaraMetrics.calendarSwitchPadding,
          ),
          child: CustomPaint(
            key: _track,
            painter: _PillPainter(
              repaint: _slide,
              rect: () => _pill(widget.view),
              decoration: BoxDecoration(
                color: tokens.thumbSolid,
                borderRadius: BorderRadius.circular(
                  TaskaraMetrics.calendarSegmentRadius,
                ),
                boxShadow: [
                  for (final shadow in tokens.tileShadow)
                    taskaraShadow(
                      x: shadow.offset.dx,
                      y: shadow.offset.dy,
                      blur: shadow.blurRadius, // tokens hold the CSS value
                      color: shadow.color,
                    ),
                ],
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final segment in CalendarView.values)
                  _Segment(
                    pillKey: _segments[segment]!,
                    label: segment.label,
                    active: segment == widget.view,
                    onTap: () => widget.onViewSelected(segment),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The white pill under the active segment's label.
class _PillPainter extends CustomPainter {
  const _PillPainter({
    required super.repaint,
    required this.rect,
    required this.decoration,
  });

  /// Where the pill is, read as it is painted: the segments have been laid out
  /// by then.
  final Rect? Function() rect;
  final BoxDecoration decoration;

  @override
  void paint(Canvas canvas, Size size) {
    final pill = rect();
    if (pill == null) return;
    final painter = decoration.createBoxPainter();
    painter.paint(canvas, pill.topLeft, ImageConfiguration(size: pill.size));
    painter.dispose();
  }

  // A segment can change size without the pill's own values changing.
  @override
  bool shouldRepaint(_PillPainter old) => true;
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.pillKey,
    required this.label,
    required this.active,
    required this.onTap,
  });

  /// On the box the pill fills when this segment is the active one.
  final GlobalKey pillKey;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;
    final style = active
        ? TaskaraText.calendarSegmentActive.copyWith(color: tokens.indt)
        : TaskaraText.calendarSegmentInactive.copyWith(color: tokens.mut);

    return Semantics(
      button: true,
      selected: active,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        // The padding above and below the pill takes the tap too.
        child: Padding(
          padding: const EdgeInsets.symmetric(
            vertical:
                TaskaraFrost.borderWidth + TaskaraMetrics.calendarSwitchPadding,
          ),
          child: Container(
            key: pillKey,
            height: TaskaraMetrics.calendarSegmentHeight,
            padding: const EdgeInsets.symmetric(
              horizontal: TaskaraMetrics.calendarSegmentSidePadding,
            ),
            alignment: Alignment.center,
            child: Text(label, style: style),
          ),
        ),
      ),
    );
  }
}

// ── Date picker ─────────────────────────────────────────────────────────────

/// Material's English strings with the week starting on Monday, for the
/// Calendar's date picker. The app has no localisations package to do it.
class _MondayFirstLocalizations extends DefaultMaterialLocalizations {
  const _MondayFirstLocalizations();

  /// Counted from Sunday, as the picker's weekday letters are.
  @override
  int get firstDayOfWeekIndex => 1;
}

class _MondayFirstDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const _MondayFirstDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      SynchronousFuture<MaterialLocalizations>(
        const _MondayFirstLocalizations(),
      );

  @override
  bool shouldReload(_MondayFirstDelegate old) => false;
}
