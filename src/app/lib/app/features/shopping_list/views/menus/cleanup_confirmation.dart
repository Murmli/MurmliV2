import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/dialogs/confirmation_dialog.dart';
import '../../../../ui_kit/components/dialogs/dialog_frame.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../models/screen/cleanup_preview.dart';
import '../../models/screen/cleanup_scope.dart';
import '../lists/shopping_list_name.dart';

String cleanupConfirmationTitle(
  Translations translations,
  CleanupPreview preview,
) {
  final menuTranslations = translations.shoppingList.menu;
  return switch (preview.scope) {
    CleanupScope.checkedOnly => menuTranslations.deleteCheckedDialog.title(
      n: preview.count,
    ),
    CleanupScope.all => menuTranslations.deleteAllDialog.title,
  };
}

String cleanupConfirmationMessage(
  Translations translations,
  CleanupPreview preview,
) {
  final menuTranslations = translations.shoppingList.menu;
  final names = preview.names;
  final joinedNames = _joinNames(translations, names);
  return switch (preview.scope) {
    CleanupScope.checkedOnly =>
      names.isEmpty
          ? menuTranslations.deleteCheckedDialog.countMessage(n: preview.count)
          : menuTranslations.deleteCheckedDialog.namedMessage(
              n: names.length,
              names: joinedNames,
            ),
    CleanupScope.all =>
      names.isEmpty
          ? menuTranslations.deleteAllDialog.countMessage(n: preview.count)
          : menuTranslations.deleteAllDialog.namedMessage(
              n: names.length,
              names: joinedNames,
            ),
  };
}

String cleanupConfirmationAction(
  Translations translations,
  CleanupPreview preview,
) {
  final menuTranslations = translations.shoppingList.menu;
  return switch (preview.scope) {
    CleanupScope.checkedOnly => menuTranslations.deleteCheckedDialog.confirm(
      n: preview.count,
    ),
    CleanupScope.all => menuTranslations.deleteAllDialog.confirm(
      n: preview.count,
    ),
  };
}

IconData cleanupConfirmationIcon(CleanupScope scope) => switch (scope) {
  CleanupScope.checkedOnly => Symbols.checklist_rtl_rounded,
  CleanupScope.all => Symbols.delete_sweep_rounded,
};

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
  final menuTranslations = translations.shoppingList.menu;
  return showConfirmationDialog(
    context,
    icon: cleanupConfirmationIcon(preview.scope),
    tone: DialogTone.destructive,
    title: cleanupConfirmationTitle(translations, preview),
    message: cleanupConfirmationMessage(translations, preview),
    cancelLabel: switch (preview.scope) {
      CleanupScope.checkedOnly => menuTranslations.deleteCheckedDialog.cancel,
      CleanupScope.all => menuTranslations.deleteAllDialog.cancel,
    },
    confirmLabel: cleanupConfirmationAction(translations, preview),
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
