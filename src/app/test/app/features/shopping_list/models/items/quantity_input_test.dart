import 'package:app/app/features/shopping_list/models/items/quantity_input.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('isValidQuantityInput', () {
    test('accepts empty and blank input as no quantity', () {
      expect(isValidQuantityInput(''), isTrue);
      expect(isValidQuantityInput('  '), isTrue);
    });

    test('accepts comma and point as decimal separator', () {
      expect(isValidQuantityInput('1,5'), isTrue);
      expect(isValidQuantityInput('1.5'), isTrue);
    });

    test('accepts the borders of the allowed range', () {
      expect(isValidQuantityInput('999999,999'), isTrue);
      expect(isValidQuantityInput('0,001'), isTrue);
    });

    test('rejects zero and values above the maximum', () {
      expect(isValidQuantityInput('0'), isFalse);
      expect(isValidQuantityInput('0,000'), isFalse);
      expect(isValidQuantityInput('1000000'), isFalse);
      expect(isValidQuantityInput('999999,9991'), isFalse);
    });

    test('rejects more than three decimals', () {
      expect(isValidQuantityInput('1,2345'), isFalse);
    });

    test('rejects text that is not a plain number', () {
      expect(isValidQuantityInput('abc'), isFalse);
      expect(isValidQuantityInput('1,000.5'), isFalse);
      expect(isValidQuantityInput('-1'), isFalse);
      expect(isValidQuantityInput('1e3'), isFalse);
      expect(isValidQuantityInput('NaN'), isFalse);
      expect(isValidQuantityInput(','), isFalse);
    });
  });

  group('isZeroQuantityInput', () {
    test('is true for a plain number that equals zero', () {
      for (final text in ['0', '0,', '0.', '0,000', ' 00 ']) {
        expect(isZeroQuantityInput(text), isTrue, reason: text);
      }
    });

    test('is false for empty, positive and unreadable input', () {
      for (final text in ['', '  ', ',', '0,0001', '1', '-0', 'abc', '0e1']) {
        expect(isZeroQuantityInput(text), isFalse, reason: text);
      }
    });
  });

  group('isQuantityInputIncomplete', () {
    test('is true for a beginning that can still become valid', () {
      for (final text in ['0', '0,', '0.', '0,0', '0,00', ',', '.', ' 0 ']) {
        expect(isQuantityInputIncomplete(text), isTrue, reason: text);
      }
    });

    test('is false for empty, valid and hopeless input', () {
      for (final text in [
        '',
        '  ',
        '0,000',
        '1',
        '0,5',
        '1000000',
        '1,2345',
        '0,0001',
        'abc',
        '1,000.5',
      ]) {
        expect(isQuantityInputIncomplete(text), isFalse, reason: text);
      }
    });
  });

  group('parseQuantityInput', () {
    test('gives null for empty and blank input', () {
      expect(parseQuantityInput(''), isNull);
      expect(parseQuantityInput('   '), isNull);
    });

    test('reads a comma as decimal separator', () {
      expect(parseQuantityInput('1,5'), 1.5);
    });

    test('ignores surrounding whitespace', () {
      expect(parseQuantityInput(' 2 '), 2.0);
    });
  });
  group('isQuantityStepped', () {
    test('steps no unit, pieces and packs', () {
      for (final unitKey in [null, 'piece', 'package']) {
        expect(isQuantityStepped(unitKey), isTrue, reason: unitKey);
      }
    });

    test('does not step measured or unknown units', () {
      for (final unitKey in ['gram', 'liter', 'can', 'bunch']) {
        expect(isQuantityStepped(unitKey), isFalse, reason: unitKey);
      }
    });
  });

  group('increasedQuantityInput', () {
    test('starts an empty quantity at one', () {
      expect(increasedQuantityInput(''), 1);
    });

    test('adds one to a quantity with decimals', () {
      expect(increasedQuantityInput('2,3'), 3.3);
    });

    test('gives null above the maximum and for invalid input', () {
      expect(increasedQuantityInput('999999'), isNull);
      expect(increasedQuantityInput('abc'), isNull);
    });
  });

  group('decreasedQuantityInput', () {
    test('subtracts one without floating point residue', () {
      expect(decreasedQuantityInput('2,3'), 1.3);
    });

    test('stops at one instead of going below it', () {
      expect(decreasedQuantityInput('1,5'), 1);
    });

    test('gives null at one, for empty and for invalid input', () {
      expect(decreasedQuantityInput('1'), isNull);
      expect(decreasedQuantityInput('0,5'), isNull);
      expect(decreasedQuantityInput(''), isNull);
      expect(decreasedQuantityInput('1,2345'), isNull);
    });
  });
}
