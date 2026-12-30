import 'package:app/app/features/shopping_list/views/sections/shopping_checked_section.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/demos/value_demo.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_items.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _checkedSection({required Key key, required bool startsExpanded}) =>
    ValueDemo<bool>(
      key: key,
      initialValue: startsExpanded,
      builder: (context, isExpanded, onChanged) => CustomScrollView(
        slivers: [
          ShoppingCheckedSection(
            items: checkedSectionSamples,
            isExpanded: isExpanded,
            onToggleCheckedSection: () => onChanged(!isExpanded),
            actions: (
              onToggleChecked: (_) {},
              onOpenMenu: (_) {},
              onEdit: (_) {},
              onDelete: (_) => Future.value(false),
            ),
          ),
        ],
      ),
    );

@widgetbook.UseCase(
  name: 'Expanded',
  type: ShoppingCheckedSection,
  path: '[Features]/Shopping list/Sections',
)
Widget expandedShoppingCheckedSection(BuildContext context) => _checkedSection(
  key: const ValueKey('expandedShoppingCheckedSection'),
  startsExpanded: true,
);

@widgetbook.UseCase(
  name: 'Collapsed',
  type: ShoppingCheckedSection,
  path: '[Features]/Shopping list/Sections',
)
Widget collapsedShoppingCheckedSection(BuildContext context) => _checkedSection(
  key: const ValueKey('collapsedShoppingCheckedSection'),
  startsExpanded: false,
);
