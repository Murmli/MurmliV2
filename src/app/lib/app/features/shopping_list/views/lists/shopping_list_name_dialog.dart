import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/dialogs/text_input_dialog.dart';
import '../../models/writing/shopping_limits.dart';

enum ShoppingListNameDialogKind { create, rename }

Future<String?> showShoppingListNameDialog(
  BuildContext context, {
  required ShoppingListNameDialogKind kind,
  String initialName = '',
  RouteSettings? routeSettings,
}) {
  final listTranslations = context.t.shoppingList.lists;
  return switch (kind) {
    ShoppingListNameDialogKind.create => showTextInputDialog(
      context,
      title: listTranslations.createDialog.title,
      label: listTranslations.nameLabel,
      hint: listTranslations.createDialog.hint,
      confirmLabel: listTranslations.createDialog.confirm,
      cancelLabel: listTranslations.createDialog.cancel,
      maxLength: maxListNameLength,
      routeSettings: routeSettings,
    ),
    ShoppingListNameDialogKind.rename => showTextInputDialog(
      context,
      title: listTranslations.renameDialog.title,
      label: listTranslations.nameLabel,
      confirmLabel: listTranslations.renameDialog.confirm,
      cancelLabel: listTranslations.renameDialog.cancel,
      initialText: initialName,
      maxLength: maxListNameLength,
      routeSettings: routeSettings,
    ),
  };
}
