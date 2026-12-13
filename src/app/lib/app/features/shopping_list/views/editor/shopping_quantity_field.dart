import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/inputs/labeled_text_field.dart';
import '../../../../ui_kit/components/round_icon_button.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../models/items/quantity_format.dart';
import '../../models/items/quantity_input.dart';

const _quantityFieldWidth = 96.0;

final _quantityCharacters = FilteringTextInputFormatter.allow(
  RegExp(r'[0-9.,]'),
);

class ShoppingQuantityField extends HookWidget {
  const ShoppingQuantityField({
    required this.controller,
    required this.hasError,
    required this.showsStepper,
    required this.onFocusChange,
    super.key,
  });

  final TextEditingController controller;
  final bool hasError;

  /// Shows a minus and a plus button around the field that change the
  /// quantity by one.
  final bool showsStepper;
  final ValueChanged<bool> onFocusChange;

  @override
  Widget build(BuildContext context) {
    useListenable(controller);
    final translations = context.t.shoppingList;
    final editor = translations.editor;
    final field = SizedBox(
      width: _quantityFieldWidth,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: onFocusChange,
        child: LabeledTextField(
          label: editor.quantity,
          controller: controller,
          placeholder: editor.quantityPlaceholder,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [_quantityCharacters],
          textCapitalization: TextCapitalization.none,
          hasError: hasError,
        ),
      ),
    );
    if (!showsStepper) {
      return field;
    }

    // Reads the text at the tap, so taps within one frame each take a step.
    VoidCallback? stepBy(double? Function(String text) step) =>
        step(controller.text) == null
        ? null
        : () {
            final quantity = step(controller.text);
            if (quantity == null) {
              return;
            }
            final text = formatQuantity(
              quantity,
              decimalSeparator: translations.decimalSeparator,
            );
            controller.value = TextEditingValue(
              text: text,
              selection: TextSelection.collapsed(offset: text.length),
            );
          };

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: AppSpacing.space4,
      children: [
        _StepButton(
          icon: Symbols.remove_rounded,
          tooltip: editor.decreaseQuantity,
          onPressed: stepBy(decreasedQuantityInput),
        ),
        field,
        _StepButton(
          icon: Symbols.add_rounded,
          tooltip: editor.increaseQuantity,
          onPressed: stepBy(increasedQuantityInput),
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: LabeledTextField.fieldHeight,
    child: Center(
      child: RoundIconButton(
        variant: RoundIconButtonVariant.tonal,
        icon: icon,
        tooltip: tooltip,
        onPressed: onPressed,
      ),
    ),
  );
}
