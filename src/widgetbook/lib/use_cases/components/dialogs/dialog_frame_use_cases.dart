import 'package:app/app/ui_kit/components/dialogs/dialog_frame.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Brand',
  type: DialogFrame,
  path: '[Components]/Dialogs',
)
Widget brandDialogFrame(BuildContext context) {
  final dialog = context.t.settings.account.signOutOfflineDialog;
  return DialogFrame(
    icon: Symbols.logout_rounded,
    title: dialog.title,
    message: dialog.message,
    primaryAction: FilledButton(onPressed: () {}, child: Text(dialog.confirm)),
    cancelLabel: dialog.cancel,
    onCancel: () {},
  );
}

@widgetbook.UseCase(
  name: 'Destructive',
  type: DialogFrame,
  path: '[Components]/Dialogs',
)
Widget destructiveDialogFrame(BuildContext context) {
  final dialog = context.t.settings.account.deleteDialog;
  return DialogFrame(
    icon: Symbols.delete_rounded,
    tone: DialogTone.destructive,
    title: dialog.title,
    message: dialog.message,
    primaryAction: FilledButton(
      onPressed: () {},
      child: Text(context.t.settings.account.deleteAccount),
    ),
    cancelLabel: dialog.cancel,
    onCancel: () {},
  );
}

@widgetbook.UseCase(
  name: 'With secondary action',
  type: DialogFrame,
  path: '[Components]/Dialogs',
)
Widget secondaryActionDialogFrame(BuildContext context) {
  final notice = context.t.settings.account.subscriptionNotice;
  return DialogFrame(
    icon: Symbols.autorenew_rounded,
    title: notice.title,
    message: notice.appStoreOnThisDevice,
    primaryAction: FilledButton(onPressed: () {}, child: Text(notice.manage)),
    secondaryAction: OutlinedButton(
      onPressed: () {},
      child: Text(notice.continueToDeletion),
    ),
    cancelLabel: notice.cancel,
    onCancel: () {},
  );
}

@widgetbook.UseCase(
  name: 'Without icon',
  type: DialogFrame,
  path: '[Components]/Dialogs',
)
Widget withoutIconDialogFrame(BuildContext context) {
  final account = context.t.settings.account;
  return DialogFrame(
    title: context.t.settings.crashReporting.send,
    content: Text(context.t.settings.crashReporting.description),
    primaryAction: FilledButton(
      onPressed: () {},
      child: Text(account.signOutFailedDialog.confirm),
    ),
    cancelLabel: account.deleteDialog.cancel,
    onCancel: () {},
  );
}
