import 'package:app/app/features/shopping_list/views/items/shopping_recipe_line.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_items.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: ShoppingRecipeLine,
  path: '[Features]/Shopping list/Items',
)
Widget defaultShoppingRecipeLine(BuildContext context) => Padding(
  padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
  child: ShoppingRecipeLine(
    recipeName: recipeSampleItem.recipeLink!.recipeName,
  ),
);
