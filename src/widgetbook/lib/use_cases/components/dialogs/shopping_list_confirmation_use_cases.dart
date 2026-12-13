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

@widgetbook.UseCase(
  name: 'Clear list',
  type: ConfirmationDialog,
  path: '[Components]/Dialogs',
)
Widget clearListConfirmation(BuildContext context) {
  final translations = context.t;
  final dialogTranslations = translations.shoppingList.menu.deleteAllDialog;
  final preview = sampleCleanupPreview(count: 12);
  return confirmationPreview(
    icon: Symbols.delete_sweep_rounded,
    tone: DialogTone.destructive,
    title: dialogTranslations.title,
    message: cleanupConfirmationMessage(translations, preview),
    cancelLabel: dialogTranslations.cancel,
    confirmLabel: dialogTranslations.confirm(n: preview.count),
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
  return confirmationPreview(
    icon: Symbols.delete_rounded,
    tone: DialogTone.destructive,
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
  return confirmationPreview(
    icon: Symbols.restart_alt_rounded,
    title: dialogTranslations.title,
    message: dialogTranslations.message,
    cancelLabel: dialogTranslations.cancel,
    confirmLabel: dialogTranslations.confirm,
    open: showResetOrderConfirmation,
  );
}
