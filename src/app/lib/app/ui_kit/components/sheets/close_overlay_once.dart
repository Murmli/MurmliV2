import 'package:flutter/widgets.dart';

/// Belongs outside the builder of the dialog or sheet: a rebuild would otherwise
/// forget that it is already closed.
void Function(BuildContext overlayContext, T? value) closeOverlayOnce<T>() {
  var isClosed = false;
  return (overlayContext, value) {
    // Submit and cancel in one frame, or a tap during the closing
    // animation, must never pop the route below the dialog or sheet.
    if (isClosed ||
        !overlayContext.mounted ||
        !(ModalRoute.of(overlayContext)?.isCurrent ?? false)) {
      return;
    }
    isClosed = true;
    Navigator.of(overlayContext).pop(value);
  };
}
