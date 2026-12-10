import 'package:app/app/ui_kit/components/dialogs/dialog_frame.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _exampleTraceId = '4bf92f3577b34da6a3ce929d0e0e4736';

@widgetbook.UseCase(
  name: 'Brand',
  type: DialogFrame,
  path: '[Components]/Dialogs',
)
Widget brandDialogFrame(BuildContext context) {
  final dialog = context.t.settings.account.signOutOfflineDialog;
  return DialogFrame(
    icon: Icons.logout,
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
    icon: Icons.delete_outline,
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
  name: 'Long text',
  type: DialogFrame,
  path: '[Components]/Dialogs',
)
Widget longTextDialogFrame(BuildContext context) {
  final dialog = context.t.settings.account.appleDisconnectDialog;
  return DialogFrame(
    icon: Icons.link_off,
    title: context.knobs.string(label: 'Title', initialValue: dialog.title),
    message: context.knobs.string(
      label: 'Message',
      initialValue: dialog.message,
    ),
    primaryAction: FilledButton(onPressed: () {}, child: Text(dialog.confirm)),
  );
}

@widgetbook.UseCase(
  name: 'With content',
  type: DialogFrame,
  path: '[Components]/Dialogs',
)
Widget withContentDialogFrame(BuildContext context) {
  final dialog = context.t.apiError;
  return DialogFrame(
    icon: Icons.error_outline,
    title: dialog.title,
    message: dialog.message,
    content: SelectableText(
      _exampleTraceId,
      style: TextTheme.of(context).titleSmall,
    ),
    primaryAction: FilledButton(onPressed: () {}, child: Text(dialog.close)),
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
    title: context.t.settings.crashReporting.section,
    content: Text(context.t.settings.crashReporting.description),
    primaryAction: FilledButton(
      onPressed: () {},
      child: Text(account.signOutFailedDialog.confirm),
    ),
    cancelLabel: account.deleteDialog.cancel,
    onCancel: () {},
  );
}
