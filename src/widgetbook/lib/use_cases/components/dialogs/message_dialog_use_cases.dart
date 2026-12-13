import 'package:app/app/ui_kit/components/dialogs/copyable_code.dart';
import 'package:app/app/ui_kit/components/dialogs/message_dialog.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/sample_trace_id.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: MessageDialog,
  path: '[Components]/Dialogs',
)
Widget defaultMessageDialog(BuildContext context) {
  final dialog = context.t.settings.account.signOutFailedDialog;
  return MessageDialog(
    icon: Symbols.error_rounded,
    title: dialog.title,
    message: dialog.message,
    confirmLabel: dialog.confirm,
    onConfirm: () {},
  );
}

@widgetbook.UseCase(
  name: 'Long text',
  type: MessageDialog,
  path: '[Components]/Dialogs',
)
Widget longTextMessageDialog(BuildContext context) {
  final dialog = context.t.settings.account.appleDisconnectDialog;
  return MessageDialog(
    icon: Symbols.link_off_rounded,
    title: dialog.title,
    message: context.knobs.string(
      label: 'Message',
      initialValue: dialog.message,
    ),
    confirmLabel: dialog.confirm,
    onConfirm: () {},
  );
}

@widgetbook.UseCase(
  name: 'With content',
  type: MessageDialog,
  path: '[Components]/Dialogs',
)
Widget withContentMessageDialog(BuildContext context) {
  final dialog = context.t.apiError;
  return MessageDialog(
    icon: Symbols.error_rounded,
    title: dialog.title,
    message: dialog.message,
    confirmLabel: dialog.close,
    content: CopyableCode(
      code: sampleTraceId,
      copyLabel: dialog.copy,
      copiedLabel: dialog.copied,
    ),
    onConfirm: () {},
  );
}
