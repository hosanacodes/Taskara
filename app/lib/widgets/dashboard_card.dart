import 'package:flutter/material.dart';
import '../theme/glass_theme.dart';

/// A glass section card used on the Dashboard.
///
/// Renders a header row (icon + title + optional trailing widget) above a
/// list of children. Collapses gracefully when [children] is empty and
/// [emptyState] is provided.
///
/// Shows at most [maxVisible] children before a "Show more / Show less"
/// toggle appears. Pass [maxVisible] = null to show all items always.
///
/// Usage:
/// ```dart
/// DashboardCard(
///   icon: Icons.warning_amber_rounded,
///   iconColor: AppColors.statusOverdue,
///   title: 'Overdue',
///   count: 3,
///   children: overdueTasks.map((t) => TaskCard(...)).toList(),
///   emptyState: DashboardEmptyState(message: "You're all caught up! 🎉"),
/// )
/// ```
class DashboardCard extends StatefulWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final int? count;
  final Widget? trailing;
  final List<Widget> children;
  final Widget? emptyState;
  final int maxVisible;

  const DashboardCard({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    this.count,
    this.trailing,
    required this.children,
    this.emptyState,
    this.maxVisible = 3,
  });

  @override
  State<DashboardCard> createState() => _DashboardCardState();
}

class _DashboardCardState extends State<DashboardCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final hasChildren  = widget.children.isNotEmpty;
    final hasMore      = hasChildren && widget.children.length > widget.maxVisible;
    final visibleItems = hasMore && !_expanded
        ? widget.children.sublist(0, widget.maxVisible)
        : widget.children;

    return GlassContainer(
      padding: const EdgeInsets.all(AppSpacing.spaceMD),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header row ────────────────────────────────────────────────────
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: widget.iconColor.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSM),
                ),
                child: Icon(widget.icon, color: widget.iconColor, size: 18),
              ),
              const SizedBox(width: AppSpacing.spaceSM),
              Expanded(
                child: Text(
                  widget.count != null
                      ? '${widget.title} (${widget.count})'
                      : widget.title,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? const Color(0xFFF5F5F5)
                        : const Color(0xFF1A1A2E),
                  ),
                ),
              ),
              if (widget.trailing != null) widget.trailing!,
            ],
          ),

          // ── Content ───────────────────────────────────────────────────────
          if (!hasChildren && widget.emptyState != null) ...[
            const SizedBox(height: AppSpacing.spaceMD),
            widget.emptyState!,
          ] else if (hasChildren) ...[
            const SizedBox(height: 12),
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: visibleItems.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(height: AppSpacing.spaceSM),
              itemBuilder: (_, i) => visibleItems[i],
            ),
            if (hasMore) ...[
              const SizedBox(height: AppSpacing.spaceSM),
              _ShowMoreButton(
                expanded: _expanded,
                remaining: widget.children.length - widget.maxVisible,
                onTap: () => setState(() => _expanded = !_expanded),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

// ── "Show more / Show less" toggle ────────────────────────────────────────────

class _ShowMoreButton extends StatelessWidget {
  final bool expanded;
  final int remaining;
  final VoidCallback onTap;

  const _ShowMoreButton({
    required this.expanded,
    required this.remaining,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color  = const Color(0xFF7C4DFF);

    return GestureDetector(
      onTap: onTap,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            expanded ? 'Show less' : 'Show $remaining more',
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(width: 4),
          Icon(
            expanded ? Icons.expand_less : Icons.expand_more,
            color: color,
            size: 18,
          ),
        ],
      ),
    );
  }
}

// ── Empty state widget ────────────────────────────────────────────────────────

/// A simple centred empty state for dashboard section cards.
///
/// Usage:
/// ```dart
/// DashboardEmptyState(
///   message: "You're all caught up! 🎉",
///   icon: Icons.celebration_outlined,
/// )
/// ```
class DashboardEmptyState extends StatelessWidget {
  final String message;
  final IconData? icon;

  const DashboardEmptyState({
    super.key,
    required this.message,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color  = isDark
        ? const Color(0xFF9CA3AF)
        : const Color(0xFF6B7280);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, color: color, size: 18),
            const SizedBox(width: 8),
          ],
          Text(
            message,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Day divider used inside the Upcoming card ─────────────────────────────────

/// A slim divider row with a day label — used inside the Upcoming section
/// to group tasks by date.
///
/// Usage:
/// ```dart
/// DayDivider(label: 'Tomorrow')
/// DayDivider(label: 'Wed, 12 Mar')
/// ```
class DayDivider extends StatelessWidget {
  final String label;

  const DayDivider({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color  = isDark
        ? const Color(0xFF9CA3AF)
        : const Color(0xFF6B7280);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              height: 1,
              color: color.withOpacity(0.25),
            ),
          ),
        ],
      ),
    );
  }
}