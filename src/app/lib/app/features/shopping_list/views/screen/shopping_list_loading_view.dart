import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/status_message.dart';

class ShoppingListLoadingView extends StatelessWidget {
  const ShoppingListLoadingView({required this.isOffline, super.key});

  final bool isOffline;

  @override
  Widget build(BuildContext context) {
    final translations = context.t.shoppingList.loading;
    return StatusMessage(
      icon: Icons.shopping_cart_outlined,
      title: translations.title,
      hint: isOffline ? translations.offline : null,
    );
  }
}
