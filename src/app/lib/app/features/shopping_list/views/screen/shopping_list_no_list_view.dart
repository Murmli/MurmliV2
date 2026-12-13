import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/status_message.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';

class ShoppingListNoListView extends StatelessWidget {
  const ShoppingListNoListView({required this.onCreateList, super.key});

  final VoidCallback onCreateList;

  @override
  Widget build(BuildContext context) {
    final translations = context.t.shoppingList.lists.noList;
    return StatusMessage(
      icon: Symbols.shopping_cart_rounded,
      title: translations.title,
      hint: translations.hint,
      actionLabel: translations.create,
      onAction: onCreateList,
    );
  }
}
