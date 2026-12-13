import 'dart:async';

import 'package:app/app/ui_kit/components/dialogs/confirmation_dialog.dart';
import 'package:app/app/ui_kit/components/dialogs/dialog_frame.dart';
import 'package:material_ui/material_ui.dart';

class DialogPreview extends StatelessWidget {
  const DialogPreview({required this.dialog, required this.open, super.key});

  final Widget dialog;
  final Future<void> Function(BuildContext context) open;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        dialog,
        TextButton(
          onPressed: () => unawaited(open(context)),
          child: const Text('Open as dialog'),
        ),
      ],
    ),
  );
}

Widget confirmationPreview({
  required IconData icon,
  required String title,
  required String message,
  required String cancelLabel,
  required String confirmLabel,
  DialogTone tone = DialogTone.brand,
  Future<void> Function(BuildContext context)? open,
}) => DialogPreview(
  dialog: ConfirmationDialog(
    icon: icon,
    tone: tone,
    title: title,
    message: message,
    cancelLabel: cancelLabel,
    confirmLabel: confirmLabel,
    onConfirm: () {},
    onCancel: () {},
  ),
  open:
      open ??
      (context) => showConfirmationDialog(
        context,
        icon: icon,
        tone: tone,
        title: title,
        message: message,
        cancelLabel: cancelLabel,
        confirmLabel: confirmLabel,
      ),
);
