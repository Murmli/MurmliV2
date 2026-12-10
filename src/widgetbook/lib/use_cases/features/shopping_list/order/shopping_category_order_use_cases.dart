import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/views/order/shopping_category_order_header.dart';
import 'package:app/app/features/shopping_list/views/order/shopping_category_order_row.dart';
import 'package:app/app/features/shopping_list/views/order/shopping_category_order_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _middleRowIndex = 10;

final _changedOrder = [
  ...MarketCategory.values.take(6).toList().reversed,
  ...MarketCategory.values.skip(6),
];

@widgetbook.UseCase(
  name: 'Default order',
  type: ShoppingCategoryOrderView,
  path: '[Features]/Shopping list/Order',
)
Widget defaultOrderShoppingCategoryOrderView(BuildContext context) =>
    const _OrderDemo(initialOrder: MarketCategory.values);

@widgetbook.UseCase(
  name: 'Changed order',
  type: ShoppingCategoryOrderView,
  path: '[Features]/Shopping list/Order',
)
Widget changedOrderShoppingCategoryOrderView(BuildContext context) =>
    _OrderDemo(initialOrder: _changedOrder);

@widgetbook.UseCase(
  name: 'Header',
  type: ShoppingCategoryOrderHeader,
  path: '[Features]/Shopping list/Order',
)
Widget headerShoppingCategoryOrderHeader(BuildContext context) =>
    Material(child: ShoppingCategoryOrderHeader(onBack: () {}));

@widgetbook.UseCase(
  name: 'Default',
  type: ShoppingCategoryOrderRow,
  path: '[Features]/Shopping list/Order',
)
Widget defaultShoppingCategoryOrderRow(BuildContext context) => Material(
  child: ShoppingCategoryOrderRow(
    category: MarketCategory.values[_middleRowIndex],
    index: _middleRowIndex,
    count: MarketCategory.values.length,
    onMoveUp: () {},
    onMoveDown: () {},
  ),
);

@widgetbook.UseCase(
  name: 'First row',
  type: ShoppingCategoryOrderRow,
  path: '[Features]/Shopping list/Order',
)
Widget firstRowShoppingCategoryOrderRow(BuildContext context) => Material(
  child: ShoppingCategoryOrderRow(
    category: MarketCategory.values.first,
    index: 0,
    count: MarketCategory.values.length,
    onMoveUp: null,
    onMoveDown: () {},
  ),
);

class _OrderDemo extends StatefulWidget {
  const _OrderDemo({required this.initialOrder});

  final List<MarketCategory> initialOrder;

  @override
  State<_OrderDemo> createState() => _OrderDemoState();
}

class _OrderDemoState extends State<_OrderDemo> {
  late List<MarketCategory> _order = widget.initialOrder;

  @override
  Widget build(BuildContext context) => ShoppingCategoryOrderView(
    order: _order,
    onOrderChanged: (order) => setState(() => _order = order),
    onResetOrder: () => setState(() => _order = MarketCategory.values),
    onBack: () {},
  );
}
