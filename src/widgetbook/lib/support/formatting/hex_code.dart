import 'package:material_ui/material_ui.dart';

String hexCode(Color color) {
  final argb = color.toARGB32();
  final digits = argb.toRadixString(16).padLeft(8, '0').toUpperCase();
  return argb >> 24 == 0xFF ? '#${digits.substring(2)}' : '#$digits';
}
