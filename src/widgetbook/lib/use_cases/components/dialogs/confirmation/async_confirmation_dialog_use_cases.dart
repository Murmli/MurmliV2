import 'package:app/app/ui_kit/components/dialogs/confirmation/async_confirmation_dialog.dart';
import 'package:app/app/ui_kit/components/notices/inline_notice.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/previews/dialog_preview.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _preview(
  BuildContext context, {
  bool canCancel = true,
  String? progressText,
  InlineNotice? notice,
}) {
  final translations = context.t.shoppingList.sharing.members;
  AsyncConfirmationDialog dialog(VoidCallback? onCancel) =>
      AsyncConfirmationDialog(
        icon: Symbols.logout_rounded,
        title: translations.leaveDialog.title,
        message: translations.leaveDialog.message,
        cancelLabel: translations.cancel,
        confirmLabel: translations.leaveDialog.confirm,
        onConfirm: () {},
        onCancel: onCancel,
        progressText: progressText,
        notice: notice,
      );
  return DialogPreview(
    dialog: dialog(canCancel ? () {} : null),
    // Always closable there, or nobody could leave the catalog entry.
    open: (context) => showAsyncConfirmationDialog(
      context,
      builder: (_, close) => dialog(close),
    ),
  );
}

@widgetbook.UseCase(
  name: 'Asking',
  type: AsyncConfirmationDialog,
  path: '[Components]/Dialogs/Confirmation',
)
Widget askingAsyncConfirmationDialog(BuildContext context) => _preview(context);

@widgetbook.UseCase(
  name: 'Running',
  type: AsyncConfirmationDialog,
  path: '[Components]/Dialogs/Confirmation',
)
Widget runningAsyncConfirmationDialog(BuildContext context) => _preview(
  context,
  progressText: context.t.shoppingList.sharing.members.syncing,
);

@widgetbook.UseCase(
  name: 'Running, not cancellable',
  type: AsyncConfirmationDialog,
  path: '[Components]/Dialogs/Confirmation',
)
Widget blockedAsyncConfirmationDialog(BuildContext context) => _preview(
  context,
  canCancel: false,
  progressText: context.t.shoppingList.sharing.members.requesting,
);

@widgetbook.UseCase(
  name: 'Failed',
  type: AsyncConfirmationDialog,
  path: '[Components]/Dialogs/Confirmation',
)
Widget failedAsyncConfirmationDialog(BuildContext context) {
  final error = context.t.shoppingList.sharing.members.errors.unanswered;
  return _preview(
    context,
    notice: InlineNotice(
      tone: InlineNoticeTone.info,
      icon: Symbols.cloud_off_rounded,
      title: error.title,
      message: error.hint,
    ),
  );
}
