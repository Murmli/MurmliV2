import 'package:app/app/features/shopping_list/views/sections/shopping_checked_section.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_items.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

class _CheckedSectionDemo extends StatefulWidget {
  const _CheckedSectionDemo({required this.startsExpanded});

  final bool startsExpanded;

  @override
  State<_CheckedSectionDemo> createState() => _CheckedSectionDemoState();
}

class _CheckedSectionDemoState extends State<_CheckedSectionDemo> {
  late var _isExpanded = widget.startsExpanded;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      ShoppingCheckedSection(
        items: checkedSectionSamples,
        isExpanded: _isExpanded,
        onToggleCheckedSection: () =>
            setState(() => _isExpanded = !_isExpanded),
        onClearChecked: () {},
        onToggleChecked: (_) {},
        onOpenMenu: (_) {},
        onEdit: (_) {},
        onDelete: (_) => Future.value(false),
      ),
    ],
  );
}

@widgetbook.UseCase(
  name: 'Expanded',
  type: ShoppingCheckedSection,
  path: '[Features]/Shopping list/Sections',
)
Widget expandedShoppingCheckedSection(BuildContext context) =>
    const _CheckedSectionDemo(startsExpanded: true);

@widgetbook.UseCase(
  name: 'Collapsed',
  type: ShoppingCheckedSection,
  path: '[Features]/Shopping list/Sections',
)
Widget collapsedShoppingCheckedSection(BuildContext context) =>
    const _CheckedSectionDemo(startsExpanded: false);
