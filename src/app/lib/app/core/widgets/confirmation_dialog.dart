import 'package:material_ui/material_ui.dart';

import '../../ui_kit/components/dialog_frame.dart';

Future<bool> showConfirmationDialog(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String message,
  required String cancelLabel,
  required String confirmLabel,
  bool isDestructive = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialogContext) => DialogFrame(
        icon: icon,
        tone: isDestructive ? DialogTone.destructive : DialogTone.brand,
        title: title,
        message: message,
        cancelLabel: cancelLabel,
        onCancel: () => Navigator.of(dialogContext).pop(false),
        primaryAction: FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(confirmLabel),
        ),
      ),
    ) ??
    false;
