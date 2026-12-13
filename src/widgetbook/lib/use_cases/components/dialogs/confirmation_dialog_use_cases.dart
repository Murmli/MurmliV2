import 'package:app/app/ui_kit/components/dialogs/confirmation_dialog.dart';
import 'package:app/app/ui_kit/components/dialogs/dialog_frame.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/previews/dialog_preview.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Brand',
  type: ConfirmationDialog,
  path: '[Components]/Dialogs',
)
Widget brandConfirmationDialog(BuildContext context) {
  final dialog = context.t.settings.account.signOutOfflineDialog;
  return confirmationPreview(
    icon: Symbols.logout_rounded,
    title: dialog.title,
    message: dialog.message,
    cancelLabel: dialog.cancel,
    confirmLabel: dialog.confirm,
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
  return confirmationPreview(
    icon: Symbols.delete_rounded,
    tone: DialogTone.destructive,
    title: dialog.title,
    message: dialog.message,
    cancelLabel: dialog.cancel,
    confirmLabel: account.deleteAccount,
  );
}
