import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/round_icon_button.dart';
import '../../../home/widgets/home_header.dart';
import '../../models/screen/shopping_list_screen_state.dart';
import '../../providers/screen/shopping_list_screen_state_provider.dart';
import '../../views/lists/open_item_count_label.dart';
import '../../views/lists/shopping_list_name.dart';
import '../sheets/open_shopping_list_menu.dart';

class ShoppingListHeader extends ConsumerWidget {
  const ShoppingListHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final translations = context.t;
    final (title, subtitle) = switch (ref.watch(
      shoppingListScreenStateProvider,
    )) {
      ShoppingListScreenOpened(:final name, :final openItemCount) => (
        shoppingListDisplayName(translations, name),
        openItemCountLabel(translations, openItemCount),
      ),
      _ => (translations.home.tabs.shoppingList.title, null),
    };
    return HomeHeader(
      title: title,
      subtitle: subtitle,
      trailing: RoundIconButton(
        icon: Icons.more_horiz,
        tooltip: translations.shoppingList.menu.tooltip,
        onPressed: () => unawaited(openShoppingListMenu(context, ref)),
      ),
    );
  }
}
