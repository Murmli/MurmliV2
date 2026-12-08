import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/dialogs/confirmation_dialog.dart';

Future<bool> showResetOrderConfirmation(BuildContext context) {
  final dialogTranslations = context.t.shoppingList.categoryOrder.resetDialog;
  return showConfirmationDialog(
    context,
    icon: Icons.restart_alt,
    title: dialogTranslations.title,
    message: dialogTranslations.message,
    cancelLabel: dialogTranslations.cancel,
    confirmLabel: dialogTranslations.confirm,
  );
}
