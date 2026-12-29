import 'package:material_ui/material_ui.dart';

import '../sheets/close_overlay_once.dart';
import 'dialog_frame.dart';

class MessageDialog extends StatelessWidget {
  const MessageDialog({
    required this.icon,
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.onConfirm,
    this.content,
    super.key,
  });

  final IconData icon;
  final String title;
  final String message;
  final String confirmLabel;
  final VoidCallback onConfirm;
  final Widget? content;

  @override
  Widget build(BuildContext context) => DialogFrame(
    icon: icon,
    title: title,
    message: message,
    content: content,
    primaryAction: FilledButton(
      onPressed: onConfirm,
      child: Text(confirmLabel),
    ),
  );
}

Future<void> showMessageDialog(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String message,
  required String confirmLabel,
  Widget? content,
}) {
  final close = closeOverlayOnce<void>();
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => MessageDialog(
      icon: icon,
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      content: content,
      onConfirm: () => close(dialogContext, null),
    ),
  );
}
