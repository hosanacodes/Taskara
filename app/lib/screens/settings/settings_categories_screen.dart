import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/category.dart';
import '../../providers/category_providers.dart';
import '../../router/app_router.dart' show AppRoutes;
import '../../theme/taskara_metrics.dart';
import '../../theme/taskara_text.dart';
import '../../theme/taskara_tokens.dart';
import '../../widgets/taskara/calendar/category_art.dart';
import '../../widgets/taskara/frosted_card.dart';
import '../../widgets/taskara/settings/settings_pieces.dart';
import '../../widgets/taskara/status_bar_strip.dart';
import '../../widgets/taskara/taskara_background.dart';
import '../dashboard/dashboard_screen.dart' show headerTopSpace;
import '../task/new_category_sheet.dart';

/// The Categories screen, at `/settings/categories`: one card with a row for
/// each category, in the order the categories provider gives, and a last row
/// that adds one. A category's row opens its edit sheet.
class SettingsCategoriesScreen extends ConsumerWidget {
  const SettingsCategoriesScreen({super.key});

  /// Back to Settings: one step back when there is one, else to the tab.
  static void _back(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.settings);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loaded = ref.watch(categoriesProvider);
    // Until the list is known nothing is drawn, so that "Add a category" does
    // not show alone for a moment. A list that cannot be read shows as empty.
    final categories = loaded.hasError ? const <Category>[] : loaded.value;

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: TaskaraMetrics.minTextScale,
      maxScaleFactor: TaskaraMetrics.maxTextScale,
      child: TaskaraBackground(
        child: Material(
          type: MaterialType.transparency,
          child: StatusBarStrip(
            child: ListView(
              // The header spans the screen; the card brings its own margin.
              padding: EdgeInsets.fromLTRB(
                0,
                headerTopSpace(context),
                0,
                // The shell reports the nav bar as bottom padding.
                MediaQuery.paddingOf(context).bottom +
                    SettingsMetrics.bottomClear,
              ),
              children: [
                SettingsScreenHeader(
                  title: 'Categories',
                  onBack: () => _back(context),
                ),
                if (categories != null)
                  Padding(
                    padding: const EdgeInsets.only(
                      top: SettingsMetrics.headerToCard,
                      left: TaskaraMetrics.screenMarginCard,
                      right: TaskaraMetrics.screenMarginCard,
                    ),
                    child: _CategoriesCard(categories: categories),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The card: a row for each of [categories], then "Add a category".
class _CategoriesCard extends StatelessWidget {
  const _CategoriesCard({required this.categories});

  final List<Category> categories;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    return FrostedCard(
      radius: SettingsMetrics.cardRadius,
      padding: const EdgeInsets.symmetric(vertical: SettingsMetrics.cardPaddingY),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, category) in categories.indexed)
            _ListRow(
              topLine: index > 0,
              leading: _CategoryPicture(category: category, tokens: tokens),
              label: category.name,
              labelStyle: _nameStyle.copyWith(color: tokens.ink),
              chevron: true,
              onTap: () => showEditCategorySheet(context, category),
            ),
          _ListRow(
            topLine: categories.isNotEmpty,
            leading: SettingsIcon(SettingsIconKind.plus, color: tokens.indt),
            label: 'Add a category',
            labelStyle: _addStyle.copyWith(color: tokens.indt),
            chevron: false,
            // What the sheet gives back is not needed: the list follows the
            // categories provider.
            onTap: () => showNewCategorySheet(context),
          ),
        ],
      ),
    );
  }

  /// 15 / 600, as a Settings row's label.
  static final TextStyle _nameStyle =
      TaskaraText.body.copyWith(fontWeight: FontWeight.w600);

  /// 15 / 700.
  static final TextStyle _addStyle =
      TaskaraText.body.copyWith(fontWeight: FontWeight.w700);
}

/// A category's art, scaled to the mockup's 26 x 23 in the colour the category
/// saved.
class _CategoryPicture extends StatelessWidget {
  const _CategoryPicture({required this.category, required this.tokens});

  final Category category;
  final TaskaraTokens tokens;

  @override
  Widget build(BuildContext context) {
    final art = categoryArtFor(category, fallback: tokens.indt);

    return SizedBox(
      width: SettingsMetrics.listArtWidth,
      height: SettingsMetrics.listArtHeight,
      child: FittedBox(child: CategoryArt(kind: art.kind, color: art.color)),
    );
  }
}

/// One row of the card: a picture, a [label] and a chevron, with a hairline
/// above it when [topLine]. Laid out like a Settings row, a little taller.
class _ListRow extends StatelessWidget {
  const _ListRow({
    required this.topLine,
    required this.leading,
    required this.label,
    required this.labelStyle,
    required this.chevron,
    required this.onTap,
  });

  final bool topLine;
  final Widget leading;
  final String label;
  final TextStyle labelStyle;
  final bool chevron;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<TaskaraTokens>()!;

    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: SettingsMetrics.listRowHeight),
      child: Stack(
        // The row's own constraints reach the content, so it can centre in
        // the row's height.
        fit: StackFit.passthrough,
        children: [
          Padding(
            padding: const EdgeInsets.only(
              left: SettingsMetrics.listPaddingLeft,
              right: SettingsMetrics.rowPaddingRight,
            ),
            child: Row(
              children: [
                SizedBox(
                  width: SettingsMetrics.listIconBox,
                  child: Center(child: leading),
                ),
                const SizedBox(width: SettingsMetrics.iconToText),
                Expanded(
                  // CSS draws the hairline as the text part's top border, which
                  // moves what is inside it down by its width.
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: topLine ? SettingsMetrics.hairlineHeight : 0,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: labelStyle,
                          ),
                        ),
                        if (chevron) ...[
                          const SizedBox(width: SettingsMetrics.textToValue),
                          SettingsIcon(
                            SettingsIconKind.chevron,
                            color: tokens.mut2.withValues(
                              alpha: SettingsMetrics.chevronOpacity,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (topLine)
            Positioned(
              left: SettingsMetrics.listHairlineInset,
              right: SettingsMetrics.rowPaddingRight,
              top: 0,
              height: SettingsMetrics.hairlineHeight,
              child: ColoredBox(color: tokens.btnline),
            ),
        ],
      ),
    );

    // Its own Material, so that the ripple is drawn over the card's frost.
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        splashColor: tokens.chipind,
        highlightColor: tokens.btnline,
        child: row,
      ),
    );
  }
}
