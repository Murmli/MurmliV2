import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/router/app_router_provider.dart';
import '../../../../ui_kit/components/navigation/subpage_scaffold.dart';
import '../../../credits/models/restriction/restricted_action.dart';
import '../../../credits/widgets/restriction/show_account_restriction.dart';
import '../../models/writing/shopping_write_result.dart';
import '../../providers/categories/shopping_category_order_actions_provider.dart';
import '../../providers/categories/shopping_category_order_provider.dart';
import '../../views/order/shopping_category_order_view.dart';
import '../feedback/show_shopping_write_result.dart';
import '../screen/listen_to_opened_list_removal.dart';

class ShoppingCategoryOrderScreen extends ConsumerWidget {
  const ShoppingCategoryOrderScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    listenToOpenedListRemoval(
      ref,
      () => ref.read(appRouterProvider).popUntilRouteWithName(HomeRoute.name),
    );
    void leave() => unawaited(context.router.maybePop());
    final orderState = ref.watch(shoppingCategoryOrderProvider);
    final order = orderState.value;
    if (order == null) {
      return SubpageScaffold(
        title: context.t.shoppingList.menu.sortCategories,
        onBack: leave,
        body: orderState.isLoading
            ? const Center(child: CircularProgressIndicator())
            : const SizedBox.shrink(),
      );
    }
    final showResult = shoppingWriteReporter(context);
    final actions = ref.read(shoppingCategoryOrderActionsProvider);

    void report(Future<ShoppingWriteResult> pending) =>
        unawaited(pending.then(showResult));

    return ShoppingCategoryOrderView(
      order: order,
      onOrderChanged: (categories) => report(actions.change(categories)),
      onResetOrder: () => report(actions.reset()),
      onBack: leave,
      ensureMayChange: () => ensureAccountMay(ref, RestrictedAction.write),
    );
  }
}
