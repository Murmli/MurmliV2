import 'package:flutter/foundation.dart';

/// The modules of a QR code without its quiet zone.
///
/// Not a dart_mappable class: its mapper would print the modules, which hold
/// the encoded content, in the text of every state around it.
@immutable
class QrCodeMatrix {
  const QrCodeMatrix({required this.moduleCount, required this.isDark});

  /// The modules per side.
  final int moduleCount;
  final bool Function(int row, int column) isDark;
}
