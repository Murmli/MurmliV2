import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/router/app_router_provider.dart';
import '../../../../ui_kit/components/navigation/subpage_header.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../models/writing/shopping_write_result.dart';
import '../../providers/categories/shopping_category_order_actions_provider.dart';
import '../../providers/categories/shopping_category_order_provider.dart';
import '../../providers/lists/opened_shopping_list_provider.dart';
import '../../views/order/shopping_category_order_view.dart';
import '../feedback/show_shopping_write_result.dart';

class ShoppingCategoryOrderScreen extends ConsumerWidget {
  const ShoppingCategoryOrderScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(openedShoppingListProvider.select((state) => state.notice), (
      previousNotice,
      notice,
    ) {
      if (notice != null && notice != previousNotice) {
        ref.read(appRouterProvider).popUntilRouteWithName(HomeRoute.name);
      }
    });
    void leave() => unawaited(context.router.maybePop());
    final orderState = ref.watch(shoppingCategoryOrderProvider);
    final order = orderState.value;
    if (order == null) {
      return Scaffold(
        backgroundColor: context.colors.background,
        body: Column(
          children: [
            SubpageHeader(
              title: context.t.shoppingList.menu.sortCategories,
              backTooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onBack: leave,
            ),
            Expanded(
              child: orderState.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      );
    }
    final messenger = ScaffoldMessenger.of(context);
    final translations = context.t;
    final actions = ref.read(shoppingCategoryOrderActionsProvider);

    void report(Future<ShoppingWriteResult> pending) => unawaited(
      pending.then(
        (result) => showShoppingWriteResult(messenger, translations, result),
      ),
    );

    return ShoppingCategoryOrderView(
      order: order,
      onOrderChanged: (categories) => report(actions.change(categories)),
      onResetOrder: () => report(actions.reset()),
      onBack: leave,
    );
  }
}
