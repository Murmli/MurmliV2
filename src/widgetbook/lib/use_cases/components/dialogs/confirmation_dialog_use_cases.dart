import 'package:app/app/ui_kit/components/dialogs/confirmation_dialog.dart';
import 'package:app/app/ui_kit/components/dialogs/dialog_frame.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Brand',
  type: ConfirmationDialog,
  path: '[Components]/Dialogs',
)
Widget brandConfirmationDialog(BuildContext context) {
  final dialog = context.t.settings.account.signOutOfflineDialog;
  return ConfirmationDialog(
    icon: Icons.logout,
    title: dialog.title,
    message: dialog.message,
    cancelLabel: dialog.cancel,
    confirmLabel: dialog.confirm,
    onConfirm: () {},
    onCancel: () {},
  );
}

@widgetbook.UseCase(
  name: 'Destructive',
  type: ConfirmationDialog,
  path: '[Components]/Dialogs',
)
Widget destructiveConfirmationDialog(BuildContext context) {
  final account = context.t.settings.account;
  final dialog = account.deleteDialog;
  return ConfirmationDialog(
    icon: Icons.delete_outline,
    tone: DialogTone.destructive,
    title: dialog.title,
    message: dialog.message,
    cancelLabel: dialog.cancel,
    confirmLabel: account.deleteAccount,
    onConfirm: () {},
    onCancel: () {},
  );
}
