import 'package:app/app/ui_kit/components/dialogs/async_text_input_dialog.dart';
import 'package:app/app/ui_kit/components/dialogs/text_input_dialog_frame.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/account/sample_display_name.dart';
import 'package:murmli_widgetbook/support/previews/dialog_preview.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _preview(
  BuildContext context, {
  required Future<String?> Function(String text) onSubmit,
}) {
  final dialog = context.t.settings.account.changeNameDialog;
  final label = context.t.displayName.label;
  return DialogPreview(
    dialog: AsyncTextInputDialog(
      title: dialog.title,
      label: label,
      confirmLabel: dialog.confirm,
      cancelLabel: dialog.cancel,
      initialText: sampleDisplayName,
      maxLength: sampleMaxDisplayNameLength,
      onSubmit: onSubmit,
      onCancel: () {},
    ),
    open: (context) => showAsyncTextInputDialog(
      context,
      title: dialog.title,
      label: label,
      confirmLabel: dialog.confirm,
      cancelLabel: dialog.cancel,
      initialText: sampleDisplayName,
      maxLength: sampleMaxDisplayNameLength,
      onSubmit: onSubmit,
    ),
  );
}

@widgetbook.UseCase(
  name: 'Accepts',
  type: AsyncTextInputDialog,
  path: '[Components]/Dialogs',
)
Widget acceptingAsyncTextInputDialog(BuildContext context) =>
    _preview(context, onSubmit: (_) async => null);

@widgetbook.UseCase(
  name: 'Rejects',
  type: AsyncTextInputDialog,
  path: '[Components]/Dialogs',
)
Widget rejectingAsyncTextInputDialog(BuildContext context) {
  final error = context.t.displayName.errors.offensive;
  return _preview(context, onSubmit: (_) async => error);
}

Widget _frame(
  BuildContext context, {
  String? errorText,
  bool isSubmitted = false,
}) {
  final dialog = context.t.settings.account.changeNameDialog;
  return TextInputDialogFrame(
    title: dialog.title,
    label: context.t.displayName.label,
    confirmLabel: dialog.confirm,
    cancelLabel: dialog.cancel,
    initialText: sampleDisplayName,
    maxLength: sampleMaxDisplayNameLength,
    errorText: errorText,
    isSubmitted: isSubmitted,
    showsProgress: isSubmitted,
    onSubmit: (_) {},
    onCancel: () {},
  );
}

@widgetbook.UseCase(
  name: 'Error',
  type: TextInputDialogFrame,
  path: '[Components]/Dialogs',
)
Widget errorTextInputDialogFrame(BuildContext context) =>
    _frame(context, errorText: context.t.displayName.errors.unreachable);

@widgetbook.UseCase(
  name: 'Submitting',
  type: TextInputDialogFrame,
  path: '[Components]/Dialogs',
)
Widget submittingTextInputDialogFrame(BuildContext context) =>
    _frame(context, isSubmitted: true);
