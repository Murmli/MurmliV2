import 'package:material_ui/material_ui.dart';

import '../sheets/close_overlay_once.dart';
import 'dialog_frame.dart';
import 'slide_to_confirm.dart';

class SlideToConfirmDialog extends StatelessWidget {
  const SlideToConfirmDialog({
    required this.icon,
    required this.title,
    required this.message,
    required this.cancelLabel,
    required this.slideLabel,
    required this.onConfirmed,
    required this.onCancel,
    super.key,
  });

  final IconData icon;
  final String title;
  final String message;
  final String cancelLabel;
  final String slideLabel;
  final VoidCallback onConfirmed;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => DialogFrame(
    icon: icon,
    tone: DialogTone.destructive,
    title: title,
    message: message,
    cancelLabel: cancelLabel,
    onCancel: onCancel,
    primaryAction: SlideToConfirm(label: slideLabel, onConfirmed: onConfirmed),
  );
}

Future<bool> showSlideToConfirmDialog(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String message,
  required String cancelLabel,
  required String slideLabel,
}) async {
  final close = closeOverlayOnce<bool>();
  return await showDialog<bool>(
        context: context,
        builder: (dialogContext) => SlideToConfirmDialog(
          icon: icon,
          title: title,
          message: message,
          cancelLabel: cancelLabel,
          slideLabel: slideLabel,
          onConfirmed: () => close(dialogContext, true),
          onCancel: () => close(dialogContext, false),
        ),
      ) ??
      false;
}
