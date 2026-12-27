import 'package:app/app/features/shopping_list/models/screen/cleanup_preview.dart';
import 'package:app/app/features/shopping_list/views/menus/cleanup_confirmation.dart';
import 'package:app/app/features/shopping_list/views/order/reset_order_confirmation.dart';
import 'package:app/app/ui_kit/components/dialogs/confirmation_dialog.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/previews/dialog_preview.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_cleanup_previews.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_items.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_list_names.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _sampleItemCount = 7;

@widgetbook.UseCase(
  name: 'Clear list',
  type: ConfirmationDialog,
  path: '[Components]/Dialogs',
)
Widget clearListConfirmation(BuildContext context) =>
    _clearListPreview(context, sampleCleanupPreview(count: 12));

@widgetbook.UseCase(
  name: 'Clear list (few items)',
  type: ConfirmationDialog,
  path: '[Components]/Dialogs',
)
Widget clearListFewItemsConfirmation(BuildContext context) {
  final names = [for (final item in quantityFormatSamples.take(3)) item.name];
  return _clearListPreview(
    context,
    sampleCleanupPreview(count: names.length, names: names),
  );
}

Widget _clearListPreview(BuildContext context, CleanupPreview preview) =>
    _shoppingConfirmationPreview(
      cleanupConfirmationContent(context.t, preview),
      open: (context) => showCleanupConfirmation(context, preview),
    );

@widgetbook.UseCase(
  name: 'Delete list',
  type: ConfirmationDialog,
  path: '[Components]/Dialogs',
)
Widget deleteListConfirmation(BuildContext context) =>
    _deleteListPreview(context, isShared: false);

@widgetbook.UseCase(
  name: 'Delete shared list',
  type: ConfirmationDialog,
  path: '[Components]/Dialogs',
)
Widget deleteSharedListConfirmation(BuildContext context) =>
    _deleteListPreview(context, isShared: true);

Widget _deleteListPreview(BuildContext context, {required bool isShared}) =>
    _shoppingConfirmationPreview(
      deleteListConfirmationContent(
        context.t,
        listName: sampleListName,
        itemCount: _sampleItemCount,
        isShared: isShared,
      ),
      open: (context) => showDeleteListConfirmation(
        context,
        listName: sampleListName,
        itemCount: _sampleItemCount,
        isShared: isShared,
      ),
    );

Widget _shoppingConfirmationPreview(
  ShoppingConfirmationContent content, {
  required Future<void> Function(BuildContext context) open,
}) => confirmationPreview(
  icon: content.icon,
  tone: content.tone,
  title: content.title,
  message: content.message,
  cancelLabel: content.cancelLabel,
  confirmLabel: content.confirmLabel,
  open: open,
);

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
