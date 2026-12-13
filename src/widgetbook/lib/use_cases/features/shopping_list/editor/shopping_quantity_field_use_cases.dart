import 'package:app/app/features/shopping_list/views/editor/shopping_quantity_field.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: ShoppingQuantityField,
  path: '[Features]/Shopping list/Editor',
)
Widget defaultShoppingQuantityField(BuildContext context) => _QuantityFieldDemo(
  initialText: '2',
  showsStepper: context.knobs.boolean(
    label: 'Shows stepper',
    initialValue: true,
  ),
);

@widgetbook.UseCase(
  name: 'Empty',
  type: ShoppingQuantityField,
  path: '[Features]/Shopping list/Editor',
)
Widget emptyShoppingQuantityField(BuildContext context) =>
    const _QuantityFieldDemo(initialText: '', showsStepper: true);

class _QuantityFieldDemo extends StatefulWidget {
  const _QuantityFieldDemo({
    required this.initialText,
    required this.showsStepper,
  });

  final String initialText;
  final bool showsStepper;

  @override
  State<_QuantityFieldDemo> createState() => _QuantityFieldDemoState();
}

class _QuantityFieldDemoState extends State<_QuantityFieldDemo> {
  late final _controller = TextEditingController(text: widget.initialText);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Material(
    child: Center(
      child: Padding(
        padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
        child: ShoppingQuantityField(
          controller: _controller,
          hasError: false,
          showsStepper: widget.showsStepper,
          onFocusChange: (_) {},
        ),
      ),
    ),
  );
}
