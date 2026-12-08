import 'dart:math' as math;

import 'package:flutter/services.dart';

class Utf16LengthLimitingFormatter extends TextInputFormatter {
  const Utf16LengthLimitingFormatter(this.maxLength);

  final int maxLength;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (text.length <= maxLength) {
      return newValue;
    }
    var end = maxLength;
    final lastKept = end > 0 ? text.codeUnitAt(end - 1) : 0;
    if (lastKept >= 0xD800 && lastKept <= 0xDBFF) {
      end--;
    }
    final selection = newValue.selection;
    return TextEditingValue(
      text: text.substring(0, end),
      selection: selection.isValid
          ? TextSelection(
              baseOffset: math.min(selection.baseOffset, end),
              extentOffset: math.min(selection.extentOffset, end),
            )
          : selection,
    );
  }
}
