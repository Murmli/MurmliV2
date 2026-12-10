import 'package:app/app/ui_kit/components/navigation/floating_navigation_bar.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

List<FloatingNavigationItem> _items(BuildContext context) {
  final tabs = context.t.home.tabs;
  return [
    FloatingNavigationItem(
      icon: Icons.restaurant_menu,
      label: tabs.recipes.label,
    ),
    FloatingNavigationItem(
      icon: Icons.calendar_today_outlined,
      label: tabs.planner.label,
    ),
    FloatingNavigationItem(
      icon: Icons.auto_awesome,
      label: tabs.chat.label,
      variant: FloatingNavigationItemVariant.prominent,
    ),
    FloatingNavigationItem(
      icon: Icons.shopping_cart_outlined,
      label: tabs.shoppingList.label,
    ),
    FloatingNavigationItem(
      icon: Icons.local_fire_department_outlined,
      label: tabs.calories.label,
    ),
  ];
}

@widgetbook.UseCase(
  name: 'Default',
  type: FloatingNavigationBar,
  path: '[Components]/Navigation',
)
Widget defaultFloatingNavigationBar(BuildContext context) {
  final items = _items(context);
  return Align(
    alignment: AlignmentDirectional.bottomCenter,
    child: FloatingNavigationBar(
      items: items,
      selectedIndex: context.knobs.object.dropdown<int>(
        label: 'Selected',
        options: const [0, 1, 2, 3, 4],
        initialOption: 0,
        labelBuilder: (index) => items[index].label,
      ),
      onSelected: (_) {},
    ),
  );
}

@widgetbook.UseCase(
  name: 'Prominent selected',
  type: FloatingNavigationBar,
  path: '[Components]/Navigation',
)
Widget prominentSelectedFloatingNavigationBar(BuildContext context) => Align(
  alignment: AlignmentDirectional.bottomCenter,
  child: FloatingNavigationBar(
    items: _items(context),
    selectedIndex: 2,
    onSelected: (_) {},
  ),
);
