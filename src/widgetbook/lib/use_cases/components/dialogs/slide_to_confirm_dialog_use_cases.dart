import 'package:app/app/ui_kit/components/dialogs/slide_to_confirm_dialog.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: SlideToConfirmDialog,
  path: '[Components]/Dialogs',
)
Widget defaultSlideToConfirmDialog(BuildContext context) {
  final dialog = context.t.settings.account.deleteDialog;
  return SlideToConfirmDialog(
    icon: Icons.delete_outline,
    title: dialog.title,
    message: dialog.message,
    cancelLabel: dialog.cancel,
    slideLabel: dialog.slideToDelete,
    onConfirmed: () {},
    onCancel: () {},
  );
}
