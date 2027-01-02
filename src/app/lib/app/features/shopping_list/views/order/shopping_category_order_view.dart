import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/motion/reveal.dart';
import '../../../../ui_kit/components/navigation/subpage_scaffold.dart';
import '../../../../ui_kit/components/sections/card_sliver.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_haptics.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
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
    this.ensureMayChange,
    super.key,
  });

  /// Always all categories. The view shows its own order until a different
  /// one arrives here.
  final List<MarketCategory> order;
  final ValueChanged<List<MarketCategory>> onOrderChanged;
  final VoidCallback onResetOrder;
  final VoidCallback onBack;

  /// Asked before every change and before the reset confirmation; false leaves
  /// the order as it is.
  final bool Function()? ensureMayChange;

  @override
  Widget build(BuildContext context) {
    final translations = context.t;
    final colors = context.colors;
    final textTheme = TextTheme.of(context);
    final localOrder = useState<_LocalOrder?>(null);
    final moveFocusNodes = useMemoized(
      () => {
        for (final category in MarketCategory.values)
          category: (up: FocusNode(), down: FocusNode()),
      },
    );
    useEffect(
      () => () {
        for (final nodes in moveFocusNodes.values) {
          nodes.up.dispose();
          nodes.down.dispose();
        }
      },
      const [],
    );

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

    bool mayChange() => ensureMayChange?.call() ?? true;

    void move(int oldIndex, int newIndex) {
      final reordered = [...currentOrder()];
      reordered.insert(newIndex, reordered.removeAt(oldIndex));
      localOrder.value = (base: order, shown: reordered);
      onOrderChanged(List.unmodifiable(reordered));
    }

    // The moved row is a new element, so its button would lose the focus that
    // repeated taps rely on; at an end the other button takes it.
    void moveByButton(int index, {required bool up}) {
      if (!mayChange()) {
        return;
      }
      final newIndex = up ? index - 1 : index + 1;
      final nodes = moveFocusNodes[currentOrder()[index]]!;
      move(index, newIndex);
      unawaited(AppHaptics.selection());
      final isAtEnd = up ? newIndex == 0 : newIndex == order.length - 1;
      final target = up == isAtEnd ? nodes.down : nodes.up;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          target.requestFocus();
        }
      });
    }

    Future<void> restoreDefault() async {
      if (!mayChange()) {
        return;
      }
      final confirmed = await showResetOrderConfirmation(context);
      if (!confirmed || !context.mounted) {
        return;
      }
      localOrder.value = (base: order, shown: MarketCategory.values);
      onResetOrder();
    }

    final shown = currentOrder();
    final isDefault = listEquals(shown, MarketCategory.values);
    return SubpageScaffold(
      title: translations.shoppingList.menu.sortCategories,
      onBack: onBack,
      body: Column(
        children: [
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      AppSpacing.screenMargin,
                      AppSpacing.space4,
                      AppSpacing.screenMargin,
                      AppSpacing.space12,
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
                      onReorderItem: (oldIndex, newIndex) {
                        if (mayChange()) {
                          move(oldIndex, newIndex);
                        }
                      },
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
                                : () => moveByButton(index, up: true),
                            onMoveDown: index == shown.length - 1
                                ? null
                                : () => moveByButton(index, up: false),
                            moveUpFocusNode: moveFocusNodes[shown[index]]!.up,
                            moveDownFocusNode:
                                moveFocusNodes[shown[index]]!.down,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Reveal(
              isVisible: !isDefault,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.background,
                  border: Border(top: BorderSide(color: colors.line)),
                ),
                child: Padding(
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: AppSpacing.screenMargin,
                    vertical: AppSpacing.space12,
                  ),
                  child: Center(
                    child: TextButton.icon(
                      icon: const Icon(Symbols.restart_alt_rounded),
                      label: Text(
                        translations.shoppingList.categoryOrder.restoreDefault,
                      ),
                      onPressed: () => unawaited(restoreDefault()),
                    ),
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
