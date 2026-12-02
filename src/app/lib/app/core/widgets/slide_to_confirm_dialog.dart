import 'package:material_ui/material_ui.dart';

import '../../ui_kit/components/dialog_frame.dart';
import '../../ui_kit/components/slide_to_confirm.dart';

Future<bool> showSlideToConfirmDialog(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String message,
  required String cancelLabel,
  required String slideLabel,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialogContext) => DialogFrame(
        icon: icon,
        tone: DialogTone.destructive,
        title: title,
        message: message,
        cancelLabel: cancelLabel,
        onCancel: () => Navigator.of(dialogContext).pop(false),
        primaryAction: SlideToConfirm(
          label: slideLabel,
          onConfirmed: () => Navigator.of(dialogContext).pop(true),
        ),
      ),
    ) ??
    false;
