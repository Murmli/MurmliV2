import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/round_icon_button.dart';
import '../../../../ui_kit/components/sections/card_sliver.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../models/categories/market_category.dart';
import 'reset_order_confirmation.dart';
import 'shopping_category_order_row.dart';

typedef _LocalOrder = ({List<MarketCategory> base, List<MarketCategory> shown});

class ShoppingCategoryOrderView extends HookWidget {
  const ShoppingCategoryOrderView({
    required this.order,
    required this.onOrderChanged,
    required this.onResetOrder,
    required this.onBack,
    super.key,
  });

  /// Always all categories. The view shows its own order until a different
  /// one arrives here.
  final List<MarketCategory> order;
  final ValueChanged<List<MarketCategory>> onOrderChanged;
  final VoidCallback onResetOrder;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final translations = context.t;
    final colors = context.colors;
    final textTheme = TextTheme.of(context);
    final localOrder = useState<_LocalOrder?>(null);

    useEffect(() {
      final local = localOrder.value;
      if (local != null && !listEquals(local.base, order)) {
        localOrder.value = null;
      }
      return null;
    }, [order]);

    List<MarketCategory> currentOrder() {
      final local = localOrder.value;
      return local != null && listEquals(local.base, order)
          ? local.shown
          : order;
    }

    void move(int oldIndex, int newIndex) {
      final reordered = [...currentOrder()];
      reordered.insert(newIndex, reordered.removeAt(oldIndex));
      localOrder.value = (base: order, shown: reordered);
      onOrderChanged(List.unmodifiable(reordered));
    }

    Future<void> restoreDefault() async {
      final confirmed = await showResetOrderConfirmation(context);
      if (!confirmed || !context.mounted) {
        return;
      }
      localOrder.value = (base: order, shown: MarketCategory.values);
      onResetOrder();
    }

    final shown = currentOrder();
    final isDefault = listEquals(shown, MarketCategory.values);
    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(
                top: AppSpacing.space24,
                start: AppSpacing.space16,
                end: AppSpacing.space16,
              ),
              child: Row(
                spacing: AppSpacing.space12,
                children: [
                  RoundIconButton(
                    icon: Icons.arrow_back,
                    tooltip: MaterialLocalizations.of(context)
                        .backButtonTooltip,
                    onPressed: onBack,
                  ),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        translations.shoppingList.menu.sortCategories,
                        style: textTheme.titleLarge,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: AppSpacing.screenMargin,
                      vertical: AppSpacing.space12,
                    ),
                    child: Text(
                      translations.shoppingList.categoryOrder.intro,
                      style: textTheme.bodyMedium?.copyWith(
                        color: colors.inkSecondary,
                      ),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsetsDirectional.only(
                    start: AppSpacing.screenMargin,
                    end: AppSpacing.screenMargin,
                    bottom: AppSpacing.space24,
                  ),
                  sliver: CardSliver(
                    variant: CardSliverVariant.elevated,
                    sliver: SliverReorderableList(
                      itemCount: shown.length,
                      onReorderItem: move,
                      proxyDecorator: (child, index, animation) => DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(AppRadius.medium),
                          boxShadow: colors.navigationShadow,
                        ),
                        child: Material(
                          type: MaterialType.transparency,
                          child: child,
                        ),
                      ),
                      itemBuilder: (context, index) => Column(
                        key: ValueKey(shown[index]),
                        children: [
                          if (index > 0) const Divider(),
                          ShoppingCategoryOrderRow(
                            category: shown[index],
                            index: index,
                            count: shown.length,
                            onMoveUp: index == 0
                                ? null
                                : () => move(index, index - 1),
                            onMoveDown: index == shown.length - 1
                                ? null
                                : () => move(index, index + 1),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.background,
              border: Border(top: BorderSide(color: colors.line)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: AppSpacing.screenMargin,
                  vertical: AppSpacing.space12,
                ),
                child: Center(
                  child: TextButton.icon(
                    icon: const Icon(Icons.restart_alt),
                    label: Text(
                      translations.shoppingList.categoryOrder.restoreDefault,
                    ),
                    onPressed: isDefault
                        ? null
                        : () => unawaited(restoreDefault()),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
