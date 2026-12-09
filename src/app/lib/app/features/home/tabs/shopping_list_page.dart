import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import '../../shopping_list/widgets/screen/shopping_list_screen.dart';

@RoutePage()
class ShoppingListPage extends StatelessWidget {
  const ShoppingListPage({super.key});

  @override
  Widget build(BuildContext context) => const ShoppingListScreen();
}
