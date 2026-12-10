import 'package:app/app/ui_kit/components/dialogs/text_input_dialog.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/previews/dialog_preview.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_list_names.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _maxLength = 100;

Widget _preview(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  required String cancelLabel,
  String? hint,
  String initialText = '',
}) => DialogPreview(
  dialog: TextInputDialog(
    title: title,
    label: context.t.shoppingList.lists.nameLabel,
    hint: hint,
    confirmLabel: confirmLabel,
    cancelLabel: cancelLabel,
    initialText: initialText,
    maxLength: _maxLength,
    onSubmit: (_) {},
    onCancel: () {},
  ),
  open: (context) => showTextInputDialog(
    context,
    title: title,
    label: context.t.shoppingList.lists.nameLabel,
    hint: hint,
    confirmLabel: confirmLabel,
    cancelLabel: cancelLabel,
    initialText: initialText,
    maxLength: _maxLength,
  ),
);

@widgetbook.UseCase(
  name: 'Empty',
  type: TextInputDialog,
  path: '[Components]/Dialogs',
)
Widget emptyTextInputDialog(BuildContext context) {
  final dialog = context.t.shoppingList.lists.createDialog;
  return _preview(
    context,
    title: dialog.title,
    hint: dialog.hint,
    confirmLabel: dialog.confirm,
    cancelLabel: dialog.cancel,
  );
}

@widgetbook.UseCase(
  name: 'Prefilled',
  type: TextInputDialog,
  path: '[Components]/Dialogs',
)
Widget prefilledTextInputDialog(BuildContext context) {
  final dialog = context.t.shoppingList.lists.renameDialog;
  return _preview(
    context,
    title: dialog.title,
    confirmLabel: dialog.confirm,
    cancelLabel: dialog.cancel,
    initialText: sampleListName,
  );
}

@widgetbook.UseCase(
  name: 'Max length',
  type: TextInputDialog,
  path: '[Components]/Dialogs',
)
Widget maxLengthTextInputDialog(BuildContext context) {
  final dialog = context.t.shoppingList.lists.renameDialog;
  return _preview(
    context,
    title: dialog.title,
    confirmLabel: dialog.confirm,
    cancelLabel: dialog.cancel,
    initialText: nearLimitSampleListName,
  );
}
