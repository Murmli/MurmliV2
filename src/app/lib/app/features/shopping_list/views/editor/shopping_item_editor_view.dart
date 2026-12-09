import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/inputs/labeled_text_field.dart';
import '../../../../ui_kit/components/inputs/select_field.dart';
import '../../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../../../../ui_kit/components/tiles/category_tile.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../../../ui_kit/foundations/app_typography.dart';
import '../../models/categories/market_category.dart';
import '../../models/items/measurement_unit.dart';
import '../../models/items/quantity_format.dart';
import '../../models/items/quantity_input.dart';
import '../../models/items/shopping_item.dart';
import '../../models/items/shopping_item_edit.dart';
import '../../models/writing/shopping_limits.dart';
import '../categories/market_category_appearance.dart';
import '../categories/market_category_label.dart';
import 'shopping_category_choice_view.dart';
import 'shopping_unit_chips.dart';

const _quantityFieldWidth = 96.0;

final _quantityCharacters = FilteringTextInputFormatter.allow(
  RegExp(r'[0-9.,]'),
);

class ShoppingItemEditorView extends HookWidget {
  const ShoppingItemEditorView({
    required this.item,
    required this.categoryOrder,
    required this.onSave,
    required this.onCancel,
    super.key,
  });

  final ShoppingItem item;
  final List<MarketCategory> categoryOrder;
  final ValueChanged<ShoppingItemEdit> onSave;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final translations = context.t;
    final editor = translations.shoppingList.editor;
    final quantity = item.quantity;
    final nameController = useTextEditingController(text: item.name);
    final quantityController = useTextEditingController(
      text: quantity == null
          ? ''
          : formatQuantity(
              quantity,
              decimalSeparator: translations.shoppingList.decimalSeparator,
            ),
    );
    final unitKey = useState(item.unitKey);
    final category = useState(item.category);
    final isSaved = useState(false);
    final hasLeftQuantity = useState(false);
    useListenable(nameController);
    useListenable(quantityController);

    final trimmedName = nameController.text.trim();
    final isQuantityValid = isValidQuantityInput(quantityController.text);
    final showsQuantityError =
        !isQuantityValid &&
        (hasLeftQuantity.value ||
            !isQuantityInputIncomplete(quantityController.text));
    final canSave = trimmedName.isNotEmpty && isQuantityValid && !isSaved.value;

    void save() {
      if (!canSave || isSaved.value) {
        return;
      }
      isSaved.value = true;
      onSave(
        ShoppingItemEdit(
          name: trimmedName,
          quantity: parseQuantityInput(quantityController.text),
          unitKey: unitKey.value,
          category: category.value,
        ),
      );
    }

    Future<void> chooseCategory() async {
      final chosen = await showAppBottomSheet<MarketCategory>(
        context,
        builder: (_, close) => ShoppingCategoryChoiceView(
          order: categoryOrder,
          selected: category.value,
          onSelected: close,
        ),
      );
      if (chosen != null && context.mounted) {
        category.value = chosen;
      }
    }

    final currentUnitKey = unitKey.value;
    return BottomSheetFrame(
      title: editor.title,
      actions: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.space8,
        children: [
          FilledButton(
            onPressed: canSave ? save : null,
            child: Text(editor.save),
          ),
          OutlinedButton(onPressed: onCancel, child: Text(editor.cancel)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.space16,
        children: [
          LabeledTextField(
            label: editor.name,
            controller: nameController,
            maxLength: maxItemNameLength,
            textInputAction: TextInputAction.next,
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.space12,
            children: [
              SizedBox(
                width: _quantityFieldWidth,
                child: Focus(
                  canRequestFocus: false,
                  skipTraversal: true,
                  onFocusChange: (hasFocus) =>
                      hasLeftQuantity.value = !hasFocus,
                  child: LabeledTextField(
                    label: editor.quantity,
                    controller: quantityController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [_quantityCharacters],
                    textCapitalization: TextCapitalization.none,
                    hasError: showsQuantityError,
                  ),
                ),
              ),
              Expanded(
                child: ShoppingUnitChips(
                  selectedUnit: currentUnitKey == null
                      ? null
                      : MeasurementUnit.fromKey(currentUnitKey),
                  onChanged: (unit) => unitKey.value = unit?.key,
                ),
              ),
            ],
          ),
          _QuantityMessage(showsError: showsQuantityError),
          SelectField(
            label: editor.category,
            value: marketCategoryLabel(translations, category.value),
            leading: CategoryTile(
              family: category.value.tileFamily,
              iconAsset: category.value.iconAsset,
            ),
            onTap: () => unawaited(chooseCategory()),
          ),
        ],
      ),
    );
  }
}

class _QuantityMessage extends StatelessWidget {
  const _QuantityMessage({required this.showsError});

  final bool showsError;

  @override
  Widget build(BuildContext context) {
    final editor = context.t.shoppingList.editor;
    final colors = context.colors;
    if (!showsError) {
      return Text(
        editor.hint,
        style: AppTypography.smallLabel.copyWith(color: colors.inkSecondary),
      );
    }
    return Semantics(
      liveRegion: true,
      child: Text(
        editor.invalidQuantity(max: maxQuantity),
        style: AppTypography.smallLabel.copyWith(color: colors.categoryRed),
      ),
    );
  }
}
