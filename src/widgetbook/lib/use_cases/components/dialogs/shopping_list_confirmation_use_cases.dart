import 'package:app/app/features/shopping_list/models/screen/cleanup_scope.dart';
import 'package:app/app/features/shopping_list/views/menus/cleanup_confirmation.dart';
import 'package:app/app/features/shopping_list/views/order/reset_order_confirmation.dart';
import 'package:app/app/ui_kit/components/dialogs/confirmation_dialog.dart';
import 'package:app/app/ui_kit/components/dialogs/dialog_frame.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/previews/dialog_preview.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_cleanup_previews.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_list_names.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _sampleItemCount = 7;

Widget _confirmation({
  required IconData icon,
  required String title,
  required String message,
  required String cancelLabel,
  required String confirmLabel,
  required Future<void> Function(BuildContext context) open,
  DialogTone tone = DialogTone.destructive,
}) => DialogPreview(
  dialog: ConfirmationDialog(
    icon: icon,
    tone: tone,
    title: title,
    message: message,
    cancelLabel: cancelLabel,
    confirmLabel: confirmLabel,
    onConfirm: () {},
    onCancel: () {},
  ),
  open: open,
);

@widgetbook.UseCase(
  name: 'Remove checked',
  type: ConfirmationDialog,
  path: '[Components]/Dialogs',
)
Widget removeCheckedConfirmation(BuildContext context) {
  final translations = context.t;
  final preview = sampleCleanupPreview(
    CleanupScope.checkedOnly,
    names: sampleCheckedNames,
  );
  return _confirmation(
    icon: cleanupConfirmationIcon(preview.scope),
    title: cleanupConfirmationTitle(translations, preview),
    message: cleanupConfirmationMessage(translations, preview),
    cancelLabel: translations.shoppingList.menu.deleteCheckedDialog.cancel,
    confirmLabel: cleanupConfirmationAction(translations, preview),
    open: (context) => showCleanupConfirmation(context, preview),
  );
}

@widgetbook.UseCase(
  name: 'Remove checked (many)',
  type: ConfirmationDialog,
  path: '[Components]/Dialogs',
)
Widget removeCheckedManyConfirmation(BuildContext context) {
  final translations = context.t;
  final preview = sampleCleanupPreview(
    CleanupScope.checkedOnly,
    names: const [],
    count: 9,
  );
  return _confirmation(
    icon: cleanupConfirmationIcon(preview.scope),
    title: cleanupConfirmationTitle(translations, preview),
    message: cleanupConfirmationMessage(translations, preview),
    cancelLabel: translations.shoppingList.menu.deleteCheckedDialog.cancel,
    confirmLabel: cleanupConfirmationAction(translations, preview),
    open: (context) => showCleanupConfirmation(context, preview),
  );
}

@widgetbook.UseCase(
  name: 'Clear list',
  type: ConfirmationDialog,
  path: '[Components]/Dialogs',
)
Widget clearListConfirmation(BuildContext context) {
  final translations = context.t;
  final preview = sampleCleanupPreview(
    CleanupScope.all,
    names: const [],
    count: 12,
  );
  return _confirmation(
    icon: cleanupConfirmationIcon(preview.scope),
    title: cleanupConfirmationTitle(translations, preview),
    message: cleanupConfirmationMessage(translations, preview),
    cancelLabel: translations.shoppingList.menu.deleteAllDialog.cancel,
    confirmLabel: cleanupConfirmationAction(translations, preview),
    open: (context) => showCleanupConfirmation(context, preview),
  );
}

@widgetbook.UseCase(
  name: 'Delete list',
  type: ConfirmationDialog,
  path: '[Components]/Dialogs',
)
Widget deleteListConfirmation(BuildContext context) {
  final translations = context.t;
  final dialogTranslations = translations.shoppingList.menu.deleteListDialog;
  return _confirmation(
    icon: Symbols.delete_rounded,
    title: deleteListConfirmationTitle(translations, sampleListName),
    message: deleteListConfirmationMessage(translations, _sampleItemCount),
    cancelLabel: dialogTranslations.cancel,
    confirmLabel: dialogTranslations.confirm,
    open: (context) => showDeleteListConfirmation(
      context,
      listName: sampleListName,
      itemCount: _sampleItemCount,
    ),
  );
}

@widgetbook.UseCase(
  name: 'Reset order',
  type: ConfirmationDialog,
  path: '[Components]/Dialogs',
)
Widget resetOrderConfirmation(BuildContext context) {
  final dialogTranslations = context.t.shoppingList.categoryOrder.resetDialog;
  return _confirmation(
    icon: Symbols.restart_alt_rounded,
    tone: DialogTone.brand,
    title: dialogTranslations.title,
    message: dialogTranslations.message,
    cancelLabel: dialogTranslations.cancel,
    confirmLabel: dialogTranslations.confirm,
    open: showResetOrderConfirmation,
  );
}
