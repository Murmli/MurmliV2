import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/dialogs/confirmation_dialog.dart';
import '../../../../ui_kit/components/dialogs/dialog_frame.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../models/screen/cleanup_preview.dart';
import '../lists/shopping_list_name.dart';

typedef ShoppingConfirmationContent = ({
  IconData icon,
  DialogTone tone,
  String title,
  String message,
  String cancelLabel,
  String confirmLabel,
});

ShoppingConfirmationContent cleanupConfirmationContent(
  Translations translations,
  CleanupPreview preview,
) {
  final dialogTranslations = translations.shoppingList.menu.deleteAllDialog;
  return (
    icon: Symbols.delete_sweep_rounded,
    tone: DialogTone.destructive,
    title: dialogTranslations.title,
    message: _cleanupConfirmationMessage(translations, preview),
    cancelLabel: dialogTranslations.cancel,
    confirmLabel: dialogTranslations.confirm(n: preview.count),
  );
}

ShoppingConfirmationContent deleteListConfirmationContent(
  Translations translations, {
  required String listName,
  required int itemCount,
  required bool isShared,
}) {
  final dialogTranslations = translations.shoppingList.menu.deleteListDialog;
  return (
    icon: Symbols.delete_rounded,
    tone: DialogTone.destructive,
    title: dialogTranslations.title(
      name: shoppingListDisplayName(translations, listName),
    ),
    message: isShared
        ? dialogTranslations.sharedMessage(n: itemCount)
        : dialogTranslations.message(n: itemCount),
    cancelLabel: dialogTranslations.cancel,
    confirmLabel: dialogTranslations.confirm,
  );
}

String _cleanupConfirmationMessage(
  Translations translations,
  CleanupPreview preview,
) {
  final dialogTranslations = translations.shoppingList.menu.deleteAllDialog;
  final names = preview.names;
  return names.isEmpty
      ? dialogTranslations.countMessage(n: preview.count)
      : dialogTranslations.namedMessage(
          n: names.length,
          names: _joinNames(translations, names),
        );
}

String _joinNames(Translations translations, List<String> names) {
  if (names.length < 2) {
    return names.join();
  }
  final leading = names.take(names.length - 1).join(', ');
  return '$leading ${translations.shoppingList.menu.and} ${names.last}';
}

Future<bool> showCleanupConfirmation(
  BuildContext context,
  CleanupPreview preview, {
  RouteSettings? routeSettings,
}) => _showShoppingConfirmation(
  context,
  cleanupConfirmationContent(context.t, preview),
  routeSettings: routeSettings,
);

Future<bool> showDeleteListConfirmation(
  BuildContext context, {
  required String listName,
  required int itemCount,
  required bool isShared,
  RouteSettings? routeSettings,
}) => _showShoppingConfirmation(
  context,
  deleteListConfirmationContent(
    context.t,
    listName: listName,
    itemCount: itemCount,
    isShared: isShared,
  ),
  routeSettings: routeSettings,
);

Future<bool> _showShoppingConfirmation(
  BuildContext context,
  ShoppingConfirmationContent content, {
  RouteSettings? routeSettings,
}) => showConfirmationDialog(
  context,
  icon: content.icon,
  tone: content.tone,
  title: content.title,
  message: content.message,
  cancelLabel: content.cancelLabel,
  confirmLabel: content.confirmLabel,
  routeSettings: routeSettings,
);
