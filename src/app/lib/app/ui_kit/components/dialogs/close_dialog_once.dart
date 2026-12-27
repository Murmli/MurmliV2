import 'package:flutter/widgets.dart';

/// Belongs outside the builder of the dialog: a rebuild would otherwise forget
/// that the dialog is already closed.
void Function(BuildContext dialogContext, T? value) closeDialogOnce<T>() {
  var isClosed = false;
  return (dialogContext, value) {
    // Submit and cancel in one frame, or a tap during the closing
    // animation, must never pop the route below the dialog.
    if (isClosed ||
        !dialogContext.mounted ||
        !(ModalRoute.of(dialogContext)?.isCurrent ?? false)) {
      return;
    }
    isClosed = true;
    Navigator.of(dialogContext).pop(value);
  };
}
