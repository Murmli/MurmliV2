import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import 'widgets/order/shopping_category_order_screen.dart';

@RoutePage()
class ShoppingCategoryOrderPage extends StatelessWidget {
  const ShoppingCategoryOrderPage({super.key});

  @override
  Widget build(BuildContext context) => const ShoppingCategoryOrderScreen();
}
