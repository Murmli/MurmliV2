import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/dialogs/confirmation_dialog.dart';
import '../../../../ui_kit/components/dialogs/dialog_frame.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../models/screen/cleanup_preview.dart';
import '../lists/shopping_list_name.dart';

String cleanupConfirmationMessage(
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

String deleteListConfirmationTitle(
  Translations translations,
  String listName,
) => translations.shoppingList.menu.deleteListDialog.title(
  name: shoppingListDisplayName(translations, listName),
);

String deleteListConfirmationMessage(
  Translations translations,
  int itemCount,
) => translations.shoppingList.menu.deleteListDialog.message(n: itemCount);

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
}) {
  final translations = context.t;
  final dialogTranslations = translations.shoppingList.menu.deleteAllDialog;
  return showConfirmationDialog(
    context,
    icon: Symbols.delete_sweep_rounded,
    tone: DialogTone.destructive,
    title: dialogTranslations.title,
    message: cleanupConfirmationMessage(translations, preview),
    cancelLabel: dialogTranslations.cancel,
    confirmLabel: dialogTranslations.confirm(n: preview.count),
    routeSettings: routeSettings,
  );
}

Future<bool> showDeleteListConfirmation(
  BuildContext context, {
  required String listName,
  required int itemCount,
  RouteSettings? routeSettings,
}) {
  final translations = context.t;
  final dialogTranslations = translations.shoppingList.menu.deleteListDialog;
  return showConfirmationDialog(
    context,
    icon: Symbols.delete_rounded,
    tone: DialogTone.destructive,
    title: deleteListConfirmationTitle(translations, listName),
    message: deleteListConfirmationMessage(translations, itemCount),
    cancelLabel: dialogTranslations.cancel,
    confirmLabel: dialogTranslations.confirm,
    routeSettings: routeSettings,
  );
}
