import 'dart:math' as math;

import 'package:flutter/painting.dart' show TextPainter;
import 'package:flutter/services.dart';

/// Cuts only what is being entered, never the text that was already there.
class Utf16LengthLimitingFormatter extends TextInputFormatter {
  const Utf16LengthLimitingFormatter(this.maxLength);

  final int maxLength;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    final limit = math.max(maxLength, oldValue.text.length);
    if (text.length <= limit) {
      return newValue;
    }
    if (oldValue.text.length == limit && oldValue.selection.isCollapsed) {
      return oldValue;
    }
    final tailStart = _existingTailStart(oldValue.text, newValue);
    var end = limit - (text.length - tailStart);
    if (_splitsSurrogatePair(text, end)) {
      end--;
    }
    final selection = newValue.selection;
    return TextEditingValue(
      text: text.replaceRange(end, tailStart, ''),
      selection: selection.isValid
          ? TextSelection(
              baseOffset: math.min(selection.baseOffset, end),
              extentOffset: math.min(selection.extentOffset, end),
            )
          : selection,
    );
  }

  int _existingTailStart(String oldText, TextEditingValue newValue) {
    final text = newValue.text;
    final lengthDifference = text.length - oldText.length;
    final earliestStart = math.max(lengthDifference, newValue.selection.end);
    var start = text.length;
    while (start > earliestStart &&
        text.codeUnitAt(start - 1) ==
            oldText.codeUnitAt(start - 1 - lengthDifference)) {
      start--;
    }
    return _splitsSurrogatePair(text, start) ? start + 1 : start;
  }

  bool _splitsSurrogatePair(String text, int index) =>
      index > 0 &&
      index < text.length &&
      TextPainter.isHighSurrogate(text.codeUnitAt(index - 1)) &&
      TextPainter.isLowSurrogate(text.codeUnitAt(index));
}
