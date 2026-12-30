import 'dart:math' as math;

import 'package:app/app/ui_kit/components/inputs/utf16_length_limit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// One | is the cursor, two enclose the selection.
TextEditingValue _value(String marked) {
  final selectionStart = marked.indexOf('|');
  return TextEditingValue(
    text: marked.replaceAll('|', ''),
    selection: TextSelection(
      baseOffset: selectionStart,
      extentOffset: math.max(selectionStart, marked.lastIndexOf('|') - 1),
    ),
  );
}

void _expectEdit({
  required String from,
  required String to,
  required String expected,
}) => expect(
  const Utf16LengthLimitingFormatter(5)
      .formatEditUpdate(_value(from), _value(to)),
  _value(expected),
);

void main() {
  group('Utf16LengthLimitingFormatter', () {
    group('full field', () {
      for (final (position, full, typed) in [
        ('at the start', '|abcde', 'x|abcde'),
        ('in the middle', 'ab|cde', 'abx|cde'),
        ('at the end', 'abcde|', 'abcdex|'),
      ]) {
        test('typing $position changes neither text nor cursor', () {
          _expectEdit(from: full, to: typed, expected: full);
        });
      }

      test('a longer autocorrection changes nothing', () {
        _expectEdit(from: 'teh|ab', to: 'these|ab', expected: 'teh|ab');
      });

      test('replacing a selection cuts only the new text', () {
        _expectEdit(from: 'a|bc|de', to: 'awxyz|de', expected: 'awx|de');
      });
    });

    group('pasting beyond the limit', () {
      test('in the middle cuts only the pasted text and puts the cursor '
          'behind it', () {
        _expectEdit(from: 'a|bc', to: 'awxyz|bc', expected: 'awx|bc');
      });

      test('keeps the existing text when the pasted text starts like it', () {
        _expectEdit(from: '|abX', to: 'abY|abX', expected: 'ab|abX');
      });

      test('keeps the cursor behind the pasted text when that ends like the '
          'text before it', () {
        _expectEdit(from: 'ab|c', to: 'abxyzb|c', expected: 'abxy|c');
      });

      test('inserts no emoji of which only one unit fits', () {
        _expectEdit(from: 'ab|cd', to: 'ab😀|cd', expected: 'ab|cd');
      });

      test('splits no emoji when the existing one before it ends with the same '
          'unit', () {
        _expectEdit(from: '😀|bc', to: '😀|🨀bc', expected: '😀|bc');
      });

      test('keeps the existing text when the keyboard puts the cursor inside '
          'an inserted pair of brackets', () {
        _expectEdit(from: 'ab|cd', to: 'ab(|)cd', expected: 'ab(|cd');
      });
    });

    group('text that is already too long', () {
      test('can be shortened', () {
        _expectEdit(from: 'abcdefgh|', to: 'abcdefg|', expected: 'abcdefg|');
      });

      test('cannot be extended', () {
        _expectEdit(from: 'abcdefg|', to: 'abcdefgh|', expected: 'abcdefg|');
      });

      test('does not grow when a selection is replaced by a longer text', () {
        _expectEdit(from: 'a|bc|defg', to: 'awxyz|defg', expected: 'awx|defg');
      });
    });
  });
}
