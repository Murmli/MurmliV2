import 'package:app/app/ui_kit/components/navigation/floating_navigation_bar.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

List<FloatingNavigationItem> _items(
  BuildContext context, {
  bool offersBackToTop = false,
}) {
  final tabs = context.t.home.tabs;
  return [
    FloatingNavigationItem(
      icon: Symbols.restaurant_menu_rounded,
      label: tabs.recipes.label,
    ),
    FloatingNavigationItem(
      icon: Symbols.calendar_today_rounded,
      label: tabs.planner.label,
    ),
    FloatingNavigationItem(
      icon: Symbols.auto_awesome_rounded,
      label: tabs.chat.label,
      variant: FloatingNavigationItemVariant.prominent,
    ),
    FloatingNavigationItem(
      icon: Symbols.shopping_cart_rounded,
      label: tabs.shoppingList.label,
      backToTopHint: offersBackToTop ? tabs.shoppingList.backToTop : null,
    ),
    FloatingNavigationItem(
      icon: Symbols.local_fire_department_rounded,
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

@widgetbook.UseCase(
  name: 'Back to top',
  type: FloatingNavigationBar,
  path: '[Components]/Navigation',
)
Widget backToTopFloatingNavigationBar(BuildContext context) => Align(
  alignment: AlignmentDirectional.bottomCenter,
  child: FloatingNavigationBar(
    items: _items(context, offersBackToTop: true),
    selectedIndex: 3,
    onSelected: (_) {},
    onReselected: (_) {},
  ),
);
